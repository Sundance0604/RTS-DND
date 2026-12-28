# 第 16 章　结课实战：完成一次能验证、能回退的改动

[课程目录](README.md)　/　上一章 [15 · 像开发者一样查错：日志、实验与自动化测试](15-testing.md)

最后一课，你接到一个很小的需求。「自动连战时，打完一局等 8 秒有点久，试试 5 秒。」从游戏策划的角度，你要判断玩家能否看完战报。从程序员的角度，你要知道改哪个数字。从测试的角度，你要能让旧版本失败，新版本通过。

本章把主工程的六份真实规则脚本复制进 DuelLab。整个实验无需角色、材质、C# 或 PAK。**全部修改只做在练习副本里。正式项目仍然等待 8 秒。**

## 1. 先把一句话写成五条可以检查的承诺

1. 蓝方获胜只加一分。显示胜负的这一步开始记录等待时间。
2. 关闭自动连战时，过了 9 秒也保留当前结果。
3. 打开自动连战但仍在暂停时，等待时间冻结。
4. 恢复后，以每秒 60 个模拟步计算，第 299 步仍是第一局，第 300 步进入第二局。
5. 新一局从暂停开始，保留比分。手动重开、技能冷却和职业数值的规则都不在本次调整范围内。

为什么要写第 299 步？只检查第 300 步时是否已换局，提前 1 秒换局的版本也能过。两个相邻观察点把边界夹住了。这里的「秒」是战斗时钟走过的时间。想象玩家把结算画面暂停去倒一杯水，回来后仍要有阅读时间。

## 2. 沿着一个数字找到相关代码

打开这些链接，用 Ctrl+F 搜索表中的词。先试着自己解释每处用途。

| 文件 | 搜索什么 | 它回答的问题 |
|---|---|---|
| [数值定义](../../godot_warcraft3/apps/game/encounter/balance.gd) | `RESTART_TIME` | 等待的初始值在哪里 |
| [战斗模拟](../../godot_warcraft3/apps/game/encounter/battle.gd) | `restart=RESTART_TIME` | 哪一刻开始计时 |
| [同一文件](../../godot_warcraft3/apps/game/encounter/battle.gd) | `restart -= dt` 和 `new_round` | 每一步减多少，何时换局 |
| [玩家界面](../../godot_warcraft3/apps/game/encounter/hud.gd) | `ceili(game.restart)` | 剩余 4.8 秒会显示几秒 |
| [现有集成测试](../../godot_warcraft3/apps/game/encounter/tests/check.gd) | `eight second restart` | 哪个旧测试的含义会受影响 |

暂停的检查在 `tick` 开头。比赛结束后，`winner != NONE` 这条分支只在 `auto_next` 开启时扣减剩余时间。触发换局后 `new_round` 设置 `paused = true`，于是剩下的测试步会停在新局开头。界面使用向上取整，剩余 4.8 秒显示 5，剩余 0.1 秒显示 1。

**先猜错一次**　如果只把 HUD 的数字减去 3 会怎样？玩家可能看到零或负数，模拟仍在等满原来的 8 秒。如果全局替换所有 `8.0`，还可能改到完全无关的能力。沿着名称追踪规则，就能把修改控制在正确的位置。

## 3. 建一个能独立实验的副本

在自己的 DuelLab 里新建空文件夹 `logic`。从仓库 `godot_warcraft3/apps/game/encounter/` 复制下列六个 `.gd` 文件。保留文件名，六个放在同一级。可以在资源管理器里完成。目录最后应如下所示。

```text
DuelLab/
├── project.godot
├── duel.gd                 第 4 章留下的文件，本实验用不到
├── trial.gd                第 15 章的测试，本实验用不到
├── deadline.gd             下一节新建
└── logic/
    ├── battle.gd
    ├── teams.gd
    ├── career_rules.gd
    ├── ability_rules.gd
    ├── balance.gd
    └── damage.gd
```

为什么恰好是这六个？第一行 `extends "teams.gd"` 表示战斗对象继承了组队脚本的能力。沿着每个脚本的第一行继续读，依次能追到职业规则、技能规则、数值定义。职业规则又用 `preload("damage.gd")` 直接引入了伤害工具。这些路径相对于脚本自身，所以放在一起就能继续工作。

```text
battle → teams → career_rules → ability_rules → balance
                       └──────→ damage
```

这也解释了前面为什么一再区分数据、规则和画面。我们现在能在完全没有场景、相机和精灵的情况下，真的让一队人获胜、等候、重开。

## 4. 让当前版本先通过一次

在练习工程根目录创建 `deadline.gd`，与 `logic` 文件夹平级。

```gdscript
extends SceneTree

const Battle = preload("res://logic/battle.gd")
const DT := 1.0 / 60.0
const WAIT_STEPS := 480

func _initialize() -> void:
    var sim = Battle.new()
    if not sim.configure(Battle.defaults(1, true)):
        print("FAIL configure")
        quit(1)
        return
    sim.paused = false
    sim.auto_next = false
    sim.units[1].hp = 0
    sim.tick(DT)
    var won := bool(sim.winner == 0 and sim.scores == [1, 0])
    for i in 540:
        sim.tick(DT)
    var held := bool(sim.bout == 1 and sim.winner == 0)
    sim.auto_next = true
    sim.paused = true
    for i in 60:
        sim.tick(DT)
    sim.paused = false
    for i in WAIT_STEPS - 1:
        sim.tick(DT)
    var early := bool(sim.bout == 1 and sim.winner == 0)
    print("Step ", WAIT_STEPS - 1, "  bout ", sim.bout)
    sim.tick(DT)
    print("Step ", WAIT_STEPS, "  bout ", sim.bout)
    var changed := bool(sim.bout == 2 and sim.paused and sim.scores == [1, 0])
    var ok := won and held and early and changed
    print("won / held / stayed / changed = ", [won, held, early, changed])
    quit(0 if ok else 1)
```

回到 DuelLab 目录里的 PowerShell，运行下面三行。路径按本机安装位置调整。每次改代码后先保存文件，再执行后两行。

```powershell
$engine = 'D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
& $engine --headless --path . --script res://deadline.gd
$LASTEXITCODE
```

预期读到以下结果。最后四个布尔值依次表示正确获胜、关闭连战时保留结果、边界前仍未跳局、边界后带着比分进入暂停的新局。

```text
Step 479  bout 1
Step 480  bout 2
won / held / stayed / changed = [true, true, true, true]
0
```

**逐段理解**　`Battle.new()` 建立一个战斗对象。`configure` 把它设成每队一人。编号 0 为蓝方，1 为红方。直接将红方生命置零，给一次 `tick` 让模拟自行判断胜负。这里跳过了谁命中谁，因为测试只关心比赛结束以后发生的事。

接着故意关掉连战推进 540 步，再开连战、暂停 60 步。最后才真正开始倒计时。假如前面两种等待有任何一种偷偷消耗了时间，检查「边界前仍在第一局」时就有机会发现。`early` 在这里存储提前一个检查点时应成立的条件，输出中把它叫 `stayed`。

## 5. 先制造失败，再改一行规则

**第一步，改变要求。** 只在 `deadline.gd` 把 `const WAIT_STEPS := 480` 改成 `const WAIT_STEPS := 300`。现在测试要求 5 秒，游戏仍要 8 秒。保存重跑，应该看到下面这次失败。

```text
Step 299  bout 1
Step 300  bout 1
won / held / stayed / changed = [true, true, true, false]
1
```

最后一项才失败，说明问题被限制在「该换局时还没换」。如果连 `won` 都失败，先检查是否配成了 1v1、击倒的是哪一边、战斗有没有解开暂停。

**第二步，实现需求。** 打开练习副本 `DuelLab/logic/balance.gd`，只改这一行。

```diff
-const RESTART_TIME := 8.0
+const RESTART_TIME := 5.0
```

保存、重跑。下面是完成修改时应得到的结果。

```text
Step 299  bout 1
Step 300  bout 2
won / held / stayed / changed = [true, true, true, true]
0
```

**第三步，检查这个测试有没有用。** 暂时把 5.0 改成 4.0。第 299 步已经在第二局，`stayed` 会失败，最后的 `changed` 却仍可能通过。做完恢复 5.0。想回到原课程起点，就把规则值和测试值分别恢复成 8.0 与 480，再跑第一组。

为什么没有把 `WAIT_STEPS` 写成 `Battle.RESTART_TIME * 60`？如果需求明确要求 5 秒，测试需要独立保存这项承诺。假如实现误改成 50 秒，自动跟随实现的测试也会改成等待 50 秒。那能验证计时器与配置一致，却无法验证策划要求。

## 6. 从实验副本走向项目交付

主工程中 `tests/check.gd` 的场景已经手动重开过一次，所以它检查的是第二局进入第三局。别把副本里的局号直接粘进去。若团队决定正式采用 5 秒，可以将该处原来 480 步的检查改成以下思路，保留前面的关闭连战和重新开启命令。这里只演示局部片段。

```gdscript
    for i in 299: sim.tick(DT)
    check(sim.bout == 2 and sim.winner == 0, "still showing result")
    sim.tick(DT)
    check(sim.bout == 3 and sim.paused and sim.scores[0] == 1, "five second restart")
```

正式收尾还有三个动作。

- **回归**　按第 15 章运行主工程测试。保留原项目的缩进风格，避免一个小改动顺手重排整个文件。
- **实机**　赢一局看倒计时，从 5 到 1。暂停十秒，再看数字。分别试 `-auto` 与 `-r`，核对新一局的分数、指令、飞行物和角色状态。副本里的测试没有经过 HUD。
- **试玩**　给一位没读过代码的玩家看战报。问他能否说出谁倒下、自己为何赢、下一局何时开始。若来不及读，记录他希望停在哪一步，再决定是否接受 5 秒方案。

### 第一次接触 Git 时怎么保护成果

Git 保存的是项目在若干时刻的快照。工作区是你手上正在编辑的内容，暂存区是挑出来准备放进下一份快照的改动，一次 commit 是一份可追踪的快照。push 会把本地提交发送到远端。做上面的练习时，DuelLab 可以完全独立于仓库。

进入真实仓库后，先练习三条只读命令。

```powershell
git status -sb
git diff -- godot_warcraft3/apps/game/encounter/balance.gd
git diff --cached --stat
```

第一条看当前分支和工作区，第二条只看这个文件尚未暂存的差异，第三条看已经选入下次提交的文件统计。新建但尚未跟踪的文件会出现在 status 里，普通 diff 里可能看不到。按本章做完，正式的 `balance.gd` 应该没有因练习发生变化。

正式协作时可以在独立分支上完成需求，按具体文件挑选自己的变化，再读一遍暂存差异。发现意外修改，先看清原来的内容和归属。像本章这样只有一个常量和一项测试的练习，手工恢复那两处最直观。别为了恢复自己的两行代码清空整个多人工作区。

## 7. 学会分配下一个任务

参考[项目分工](../../AGENTS.md)。交办前先回答四个问题。哪一份文件是输入？允许写哪里？什么算完成？遇到不确定的情况怎样保留证据？

| 任务 | 适合怎么安排 | 最有用的交付 |
|---|---|---|
| 统计缺失贴图、核对已有清单 | DeepSeek Harness 按 [PAK 交付说明](../../pak-get/TOOLS.md) 做 | 名称、相对路径、来源、缺项及数量 |
| 复现一个按键问题、跑已有回归 | 基础 agent 按固定步骤重复操作 | 能复现和不能复现的条件，原始日志 |
| 将新材质接入运行时、确认性能变化 | 熟悉渲染的开发者或高级 agent 处理 | 绑定逻辑、固定机位对照、性能和回退方案 |
| 加职业分支、修改旧存档解释 | 熟悉核心规则的开发者或高级 agent 处理 | 兼容策略、失败用例、界面与实战验证 |
| 5 秒够不够读战报 | 你和试玩者决定 | 观察记录、选择理由和保留的疑问 |

**毕业作业，三选一**

1. **设计方向**　用第 8 章的期望伤害计算，给一名角色设计两个互斥选择。写出选择 A 更合适的敌人，再写一个需要 B 的局面。
2. **程序方向**　给第 4 章加入一次性药水。先约定满血时能否使用、会不会消耗本轮行动、被击倒后还能不能喝。写五个边界测试，再实现。
3. **画面方向**　用第 13、14 章的试验场做两种材质和两种灯光，交四张同机位图。隐藏文件名，让朋友指出哪颗球更像金属、哪张图读得清远处轮廓。

写下你改了什么、为什么、第一次失败看到了什么、如何证明改好了、还有什么没有验证。将来接手更大的功能时，你依然可以从这五个问题开始。

---

[回到目录](README.md)　·　[回到项目首页](../../README.md)

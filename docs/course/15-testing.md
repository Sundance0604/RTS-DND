# 第 15 章　像开发者一样查错：日志、实验与自动化测试

[课程目录](README.md)　/　上一章 [14 · 搭建修道院：场景、灯光、特效和帧率预算](14-stage.md)

玩家说「我明明按了防守，怎么还是死了？」你可能想到三个原因。键盘没收到，命令被覆盖，或者防守的时机已经过去。先别急着改伤害。我们要找的是**第一次偏离预期的时刻**。这一章拿第 4 章的小游戏做一次完整诊断，再读真实项目的测试。

## 1. 先把抱怨翻译成可重复的步骤

| 需要的信息 | 模糊描述 | 可以交给另一个人复现的描述 |
|---|---|---|
| 起点 | 玩了一会儿 | 第 4 章原版，按 R 后开战，前两轮均攻击 |
| 触发 | 我按过防守 | 第 3 轮剩余约 1 秒时暂停，按 G，再按 A，再继续 |
| 预期 | 我应该挡住 | 我以为按过 G 以后，本轮就会保持防守 |
| 实际 | 扣了很多 | 面板最后显示攻击，结算后蓝方 2、红方 6 |
| 对照 | 有时没事 | 去掉 A，蓝方和红方都剩 10 |

读回第 4 章的六条规则。后下的命令覆盖前一个，这次表现与规则相符。但玩家可能没有注意到「计划」被替换。可以在覆盖时改变图标或短暂高亮。一次有效排查有时会得到一项界面改进，而战斗规则可以保持原状。

## 2. 跟踪按键、状态和结算

在自己的 `duel.gd` 中找到 `_input`。在 `match` 的各分支结束后、最后的 `refresh()` 之前，添加第一段。再到 `resolve_round` 函数开头插入第二段。注意缩进，各自与所在函数的其他顶层语句对齐。

```gdscript
    print("input ", event.keycode, " turn ", turn, " guard ", guard)
```

```gdscript
    print("resolve ", turn, " guard ", guard, " next ", incoming())
```

按上表的步骤重玩。若第三轮先见 `guard true`，随后 `guard false`，结算时也是 `false`，调查范围已经缩到命令覆盖。若从头到尾没有那条 G 输入，检查游戏窗口焦点、输入法和按键条件。若结算前明明是 `true` 仍扣血，就去读两个扣血分支。

更想看程序停在原地时的情况，可以用**断点**。在脚本编辑器里点击 `resolve_round` 第一条可执行语句旁的行号区域，确认出现断点标记。运行到该行时查看变量，逐行执行，观察哪一行改变了生命值。结束后取消断点。

- 玩家按空格，游戏自己的 `paused` 会改变，面板仍能接收命令。
- 调试器停在断点，程序的执行被截住，游戏窗口可能暂时无响应。用编辑器的继续执行按钮恢复。
- 在每个物理步给所有人打印一行，会淹没关键事件，还可能拖慢程序。找到问题后去掉临时输出。

## 3. 看懂报错，先处理第一条相关错误

假设你在第 2 章把按钮从 Order 改名成 Start，脚本的 `$Order` 仍没动。输出里可能先出现节点找不到，随后某个操作又说对象为空。先修场景树里的路径，再运行。第二条常常会随之消失。

| 看到什么 | 第一眼看哪里 | 一个小动作 |
|---|---|---|
| Parse Error | 报错的文件、行号、上一行 | 看引号括号、冒号、缩进有没有成对 |
| Node not found | 脚本挂在哪个节点、相对路径 | 展开实际运行的场景树，逐层对名字 |
| Invalid index | 数组长度、当前下标 | 长度 3 最后一个下标为 2，打印两者 |
| Local art pack missing | 主工程的本地资源索引 | 回到第 5 章，确认入口与缓存 |
| 没报错，结算不对 | 结算前的状态 | 固定操作次序，记录前后数值 |
| 日志正确，画面不对 | 信号、绑定对象、相机和材质 | 先核对受伤单位编号，再核对它的显示对象 |

**读调用栈**　想象 `_physics_process → resolve_round → incoming`。假设最后一个函数里出错，调试器会告诉你它从哪里被调用。先看出错函数和传入的值，沿着调用者往上找谁准备了这些值。堆栈里出现五个函数，可能只有一处数据出错。

## 4. 让电脑反复玩同一局

每次改动都手打六轮，很容易漏掉「第一轮提前结束」这种问题。把某个时刻必须成立的条件写下来，就是**断言**。下面自己写一个 `check` 函数，失败时记录并继续，最后汇总。

使用第 4 章的**原始版** `duel.gd`，每轮 2 秒、没有反击。若你已经做了扩展，先留一份副本。新建文本文件 `trial.gd`，与 `project.godot`、`duel.gd` 放在同一目录。脚本继承 `SceneTree`，由命令行直接启动，无需挂到场景。

```gdscript
extends SceneTree

var errors := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    else:
        errors += 1
        print("FAIL ", label)

func run() -> void:
    var g = preload("res://duel.gd").new()
    root.add_child(g)
    g._physics_process(1.0)
    check(g.paused and g.left == 2.0, "pause")
    g.paused = false
    for i in 119:
        g._physics_process(1.0 / 60.0)
    check(g.turn == 1 and g.blue == 16, "before boundary")
    g._physics_process(1.0 / 60.0)
    check(g.turn == 2 and g.blue == 13 and g.red == 14, "round one")
    g.resolve_round()
    g.guard = true
    g.resolve_round()
    check(g.blue == 10 and g.red == 10, "guard heavy")
    for i in 3:
        g.resolve_round()
    check(g.finished() and g.red == 0 and g.blue == 4, "win")
    g.reset_match()
    check(g.paused and g.turn == 1 and g.red == 18 and g.blue == 16, "reset")
    g.free()
    print("Failures = ", errors)
    quit(0 if errors == 0 else 1)
```

**运行方法**　在文件资源管理器中进入 DuelLab 文件夹，点击地址栏，输入 `pwsh` 回车。下面示例用本机 Godot 控制台路径。其他电脑只需把第一行引号内的内容换成实际路径。

```powershell
$engine = 'D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
& $engine --headless --path . --script res://trial.gd
$LASTEXITCODE
```

`&` 让 PowerShell 运行变量指向的程序。`--headless` 无需打开游戏窗口，`--path .` 把当前目录作为项目根，`--script` 指定入口。最后查看进程退出码。正常结果如下。

```text
PASS pause
PASS before boundary
PASS round one
PASS guard heavy
PASS win
PASS reset
Failures = 0
0
```

**逐行拆解这个测试**　`call_deferred` 将运行安排到稍后，让场景树先准备好。`preload(...).new()` 创建一个带小游戏脚本的对象，加入根节点后就能初始化文字面板。测试函数连续执行，没有等待现实里的 12 秒。它主动调用 119 次物理步，模拟 1.9833 秒，再调用一次，刚好越过 2 秒。随后直接调用结算函数，专门验证胜负和重置。最后释放对象并返回结果。

**故意让它失败一次**　只把测试里的 `g.red == 14` 改成 `g.red == 15`。预期出现 `FAIL round one`、`Failures = 1` 和退出码 1。再改回 14。如果改错预期也能通过，检查运行的是哪个目录中的 `trial.gd`。这一步验证你真的在运行手上的那份检查。

**它遗漏了什么？**　脚本直接设置 `g.guard = true`。就算把 G 键绑定删了，这项测试也可能全绿。补一层输入检查时，可以把这一行换成以下四行，让同一条输入分支处理模拟按键。真实窗口焦点、字体、按钮遮挡仍需人工验证。

```gdscript
    var key := InputEventKey.new()
    key.pressed = true
    key.keycode = KEY_G
    g._input(key)
```

## 5. 主工程怎样做同样的事

回到仓库根目录。具备第 5 章所需的基础资源和工具后，可以运行[构建脚本](../../godot_warcraft3/Build-Encounter.ps1)。若需要指定 Godot 路径，在同一 PowerShell 会话中使用上面的 `$engine`。

```powershell
pwsh -File ./godot_warcraft3/Build-Encounter.ps1 -SkipArt -Godot $engine
$LASTEXITCODE
Get-ChildItem ./godot_warcraft3/.local/*tests.log |
    Select-Object Name, LastWriteTime
Get-Content ./godot_warcraft3/.local/nvn-tests.log -Tail 8
```

`-SkipArt` 跳过素材包生成。仍会构建 C#、导入工程、运行一系列测试。某一步失败，后续日志可能仍是旧的，先核对时间。下面为写作时本机保留的一组历史日志，帮助你认识输出格式。增加新测试后数字会变化。

| 测试入口 | 对应日志 | 这份历史记录 | 适合排查 |
|---|---|---:|---|
| [check.gd](../../godot_warcraft3/apps/game/encounter/tests/check.gd) | tests.log | 111 项 | 暂停、朝向、弹道、重开和界面 |
| [nvn.gd](../../godot_warcraft3/apps/game/encounter/tests/nvn.gd) | nvn-tests.log | 727 项 | 阵容、职业、技能与战斗模拟 |
| [tactics.gd](../../godot_warcraft3/apps/game/encounter/tests/tactics.gd) | tactics-tests.log | 97 项 | 命令解析和队列 |
| [motion.gd](../../godot_warcraft3/apps/game/encounter/tests/motion.gd) | motion-tests.log | 98 项 | 已具备相应资源时的动作检查 |

动作一组有本地资源条件。展示相关的 [showcase.gd](../../godot_warcraft3/apps/game/encounter/tests/showcase.gd) 和 [source_stage.gd](../../godot_warcraft3/apps/game/encounter/tests/source_stage.gd) 需要另外运行。在仓库根目录、已有展示资源且设置好 `$engine` 时，可分别执行以下命令，逐次核对输出。

```powershell
$game = './godot_warcraft3/apps/game'
$env:RTSDND_STAGE_SHELL = (Get-Command pwsh.exe).Source
& $engine --headless --path $game --script res://encounter/tests/showcase.gd
$LASTEXITCODE
& $engine --headless --path $game --script res://encounter/tests/source_stage.gd
$LASTEXITCODE
```

## 6. 48 局都能打完，能说明职业平衡吗

在 `tests/nvn.gd` 搜索 `7200`。你会找到两组循环。每组从 1v1 走到 8v8，每个规模有三种变体，共 `2 × 8 × 3 = 48` 个用例。职业树一组使用 `777*n+variant` 设随机种子。每局最多 7200 步，按每秒 60 步算，相当于最多 120 秒模拟时间。

这能发现一类重要问题，比如两边永远不出手、某个状态永久锁住行动、出现无法结束的阵容。胜者即使全部是同一方，「是否结束」这项也可能一直通过。要研究平衡，需要记录胜方、职业组合、起始位置、随机种子、持续时间，还要交换双方阵营复测。

**结课前自测**　如果新版本把自动连战等待从 8 秒缩成 5 秒，原来的「等满 8 秒，检查已经进入下一局」还能抓到变化吗？想一想，新开局会自动暂停。等到第 8 秒时，两个版本可能都停在第二局。下一章要抓住变化发生前后的相邻两步。

---

[回到目录](README.md)　·　下一章 [16 · 结课实战：完成一次能验证、能回退的改动](16-workshop.md)

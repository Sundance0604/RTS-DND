# 第 4 章　动手做一款能暂停、能防守、能重开的小游戏

[课程目录](README.md)　/　上一章 [03 · 读懂 GDScript：让程序替你算一次攻击](03-gdscript.md)

这一章完成一款只靠键盘和文字就能玩的小游戏。红方即将挥出重击，你要判断现在是抢攻还是举盾。没有模型、音乐、贴图和存档，先让每一条规则都能亲眼验证。

## 1. 给自己定六条需求

- 蓝方 16 点生命，红方 18 点。任一方生命归零即结束。
- 开局暂停，空格开始或暂停。玩家能在暂停中安排下一次动作。
- 按 A 攻击，按 G 防守。在本轮结算前可以改主意，后下的命令覆盖先前命令。
- 每隔 2 秒结算一轮。蓝方先动，固定打 4。红方活着才能反击。
- 红方按「轻、轻、重」循环，分别造成 3、3、8 点伤害。界面提前告诉玩家是哪一种。防守挡掉该轮全部伤害。
- 一轮结束后下一轮默认攻击。按 R 随时重开。

先算一下，无脑攻击能赢吗？四次攻击后敌人剩 2 HP，自己已经承受 3+3+8+3=17 点伤害。玩家会在第四轮倒下。防住第三轮能改变结果吗？把这个问题留到运行后。

## 2. 搭一个最小舞台

沿用第 2 章的 DuelLab。新建场景，根节点用 **Control**，命名为 `Duel`，布局设为全矩形，保存为 `duel.tscn`。不需要添加任何子节点。给根节点附加 `duel.gd`，完整替换模板。脚本会自己创建一块文字面板。

如果你从这一章直接开始，在 Godot 4 新建空项目后照上段操作即可。用 F6 运行当前场景，点一下游戏窗口让键盘输入落在这里。输入法切换到英文。

```gdscript
extends Control

const ROUND_TIME := 2.0
const ATTACK := 4
var blue := 16
var red := 18
var turn := 1
var left := ROUND_TIME
var paused := true
var guard := false
var last := "观察对方的下一击。"
var board := Label.new()

func _ready() -> void:
    add_child(board)
    board.position = Vector2(32, 32)
    board.add_theme_font_size_override("font_size", 22)
    refresh()

func incoming() -> int:
    return 8 if turn % 3 == 0 else 3

func finished() -> bool:
    return blue <= 0 or red <= 0

func reset_match() -> void:
    blue = 16
    red = 18
    turn = 1
    left = ROUND_TIME
    paused = true
    guard = false
    last = "新的一局。"
    refresh()

func _input(event: InputEvent) -> void:
    if not (event is InputEventKey):
        return
    if not event.pressed or event.echo:
        return
    if event.keycode == KEY_R:
        reset_match()
        return
    if finished():
        return
    match event.keycode:
        KEY_SPACE:
            paused = not paused
        KEY_A:
            guard = false
        KEY_G:
            guard = true
    refresh()

func _physics_process(delta: float) -> void:
    if paused or finished():
        return
    left -= delta
    if left <= 0.00001:
        resolve_round()
        left += ROUND_TIME
    refresh()

func resolve_round() -> void:
    var dealt := 0
    var taken := 0
    if not guard:
        dealt = mini(ATTACK, red)
        red -= dealt
    if red > 0 and not guard:
        taken = mini(incoming(), blue)
        blue -= taken
    last = "第 %d 轮，打出 %d，受到 %d。" % [turn, dealt, taken]
    if not finished():
        turn += 1
        guard = false

func refresh() -> void:
    var info := "蓝方 %d / 16     红方 %d / 18\n\n" % [blue, red]
    if finished():
        info += "你赢了！" if red == 0 else "你倒下了。"
    else:
        info += "第 %d 轮   剩 %.1f 秒   " % [turn, left]
        info += "暂停中" if paused else "进行中"
        info += "\n红方即将造成 %d 点伤害" % incoming()
        info += "\n你的计划  " + ("防守" if guard else "攻击")
    info += "\n\n" + last
    info += "\n\n空格 开始或暂停    A 攻击    G 防守    R 重开"
    board.text = info
```

如果中文显示成方框，先把几句文字改成英文验证逻辑。也可以在 `_ready` 的 `add_child(board)` 之后加入下列三行，让 Godot 选择本机已有的中文字体。

```gdscript
    var font := SystemFont.new()
    font.font_names = PackedStringArray(["Microsoft YaHei UI", "SimHei"])
    board.add_theme_font_override("font", font)
```

## 3. 第一遍玩，第二遍当测试员

第一遍什么也不做，按空格后等到失败。第二遍按 R，再开战。看到「红方即将造成 8 点伤害」就按空格停住，按 G，确认计划变为防守，再按空格放行。其他轮保持攻击。

| 刚结束的轮次 | 选择 | 蓝方剩余 | 红方剩余 | 原因 |
|---|---|---:|---:|---|
| 1 | 攻击 | 13 | 14 | 双方各打一次 |
| 2 | 攻击 | 10 | 10 | 下次对手将重击 |
| 3 | 防守 | 10 | 10 | 两边都没有扣血 |
| 4 | 攻击 | 7 | 6 | 红方回到轻击 |
| 5 | 攻击 | 4 | 2 | 下一击又是重击 |
| 6 | 攻击 | 4 | 0 | 先击倒敌人，它失去反击机会 |

最后一轮最有意思。对方亮出了重击，你仍应该攻击。如果写成「每见重击必防守」，会白白多打一轮。游戏第一次产生了一个值得判断的局面。

## 4. 把七十多行拆开读

**引擎什么时候找你？** `_ready` 在这个节点准备好时调用。`_input` 在收到事件时调用。`_physics_process` 按物理步推进。三个入口各管一类事情。想象玩家长按空格，如果不检查 `event.echo`，键盘重复事件可能让暂停开关来回跳。

**谁负责时间？** `delta` 表示这一步过去了多少秒。`left -= delta` 逐步逼近零。小数有舍入误差，所以容许极小偏差。到点后把周期加回去，可以保留本步越过零点的微小余量。这里每轮远长于一个物理步，一步最多处理一轮。

**谁负责规则？** `resolve_round` 完成扣血，`refresh` 负责把结果写成文字。把标题颜色和字体全部改掉，表格里的数字仍应该一样。

**为什么取余数？** `turn % 3` 表示用轮次除以 3 的余数。3、6、9 的余数都是 0。程序把它用作循环规律。同一个符号在字符串后面还用于填入数据，`"%d" % blue` 会把 blue 转成十进制整数文本。

**为什么第六轮只打出 2 点？** 屏幕报告实际损失的生命。`mini(4, 2)` 取 2。要显示理论伤害、实际扣血还是溢出伤害，是日志设计要做的决定。

## 5. 加一个功能，先写测试再改代码

想让玩家通过一次精准防守反击 1 点。先决定轻击是否也可反击。课堂版本只奖励挡住 8 点重击。在 `resolve_round` 里找到 `if not guard:`，用下面的代码替换这一段扣红方血的逻辑。

```gdscript
    if guard and incoming() == 8:
        dealt = mini(1, red)
    elif not guard:
        dealt = mini(ATTACK, red)
    red -= dealt
```

保留下面的 `if red > 0 and not guard:`。第 3 轮结束时预期蓝方 10、红方 9。第 1 轮就防守，双方仍应是 16 和 18。若轻击也反伤，检查条件是否误用了 `or`。

**再做一个实验**　将 `ROUND_TIME` 从 2.0 改为 4.0。按相同顺序行动，胜负和每轮生命值应该相同。留给玩家思考的现实时间变多了。把这个变化与降低敌人伤害区分开来，你已经在分别调整操作压力和数值难度。

## 6. 带着这张对照表进入正式项目

| 课堂小游戏 | 正式 NvN |
|---|---|
| 两个整数记录生命 | 每个 `Fighter` 拥有自己的生命、位置、状态 |
| 一个 `guard` 记录计划 | 每个单位有当前命令和后续队列 |
| `incoming` 告诉你下一击 | 技能前摇、读条、攻击动作和战斗记录 |
| `resolve_round` 一次结算一轮 | `tick` 一步步推进，弹道抵达时再判定 |
| `refresh` 改一块文字 | 角色、HUD、声音、特效分别响应结果 |

两款游戏的时间规则不同。课堂版用离散轮次降低学习难度，NvN 中所有人共享连续推进的战斗时间。下一章把刚才一个脚本里的几项职责，逐一放回真实工程。

---

[回到目录](README.md)　·　下一章 [05 · 读懂主工程：从双击启动到六个人上场](05-project.md)

# 第 2 章　认识 Godot：从空白场景到第一个按钮

[课程目录](README.md)　/　上一章 [01 · 第一局就能学设计：玩家到底在决定什么？](01-first-match.md)

想象把选人页上的「进入战场」按钮拿出来，单独放在空白窗口里。你能让它在第一次点击时显示「已下令」，第二次显示「已暂停」吗？这一章从安装、打开窗口一直做到这一步。

## 1. 先认清手里的工具

**引擎**是负责打开窗口、接收按键、绘制画面、播放声音、调用游戏代码的一套程序。**编辑器**是你组装游戏时使用的工作界面。运行时玩家看到的是游戏窗口。两者可以同时打开，改错了窗口是新手常见的困惑。

本项目使用 Windows 和 Godot 4.7.2 .NET。用文件资源管理器打开 `D:\software\godot`，本机已有 `Godot_v4.7.2-stable_mono_win64` 文件夹时先用现成版本。名字带 `_console` 的程序还会显示终端输出，便于查错。普通可执行文件适合日常打开编辑器。换电脑时可从 [Godot 下载页](https://godotengine.org/download/windows/) 选择 Windows 的 .NET 版，尽量与项目版本一致。

| 你现在的目的 | 需要准备什么 |
|---|---|
| 只阅读和做纸上实验 | Markdown 阅读器或编辑器 |
| 做第 2～4 章的小工程 | Godot 4，用 GDScript，不需要外部模型 |
| 看项目最早的 Godot 原型 | 直接导入 [GodotD20 的 project.godot](../../archive/prototypes/GodotD20/project.godot) |
| 修改当前主工程 | Godot .NET、.NET SDK、项目的本地资源包。第 5 章讲构建 |

选小工程时千万别把项目建进 `godot_warcraft3/apps/game/`。让两个工程各有自己的资源目录，练习可以放在文档文件夹里的 `DuelLab`。

## 2. 从空目录创建一个场景

1. 启动 Godot。在项目管理器里选「新建」，名字填 `DuelLab`，指定一个空目录。练习只画文字和按钮，渲染方式保持默认即可。
2. 创建并编辑。左侧场景面板选择「用户界面」根节点，得到一个 `Control`。如果看不到这个选项，选「其他节点」搜索 `Control`。
3. 在场景树里把根节点改名为 `Main`。选中它，使用布局预设「全矩形 / Full Rect」，让它覆盖窗口。按 Ctrl+S，保存为 `main.tscn`。
4. 选中 Main，按添加子节点的加号，搜索 `Button`。把新节点改名为 `Order`。右侧检查器里找到 `Text`，填「开始」。
5. 在中央 2D 视图拖动按钮到窗口中间附近，把尺寸拉到能看清文字。可以先用固定位置，等动起来再研究自适应布局。
6. 按 F6 运行当前场景。能看见按钮，按下有视觉反馈，但文字不会自动变化。按 F8 停止。

如果看到空白，请检查你保存的场景树是否像下面这样。两行之间的缩进表示父子关系。

```text
Main          Control，负责这个界面的整体状态
└── Order     Button，负责接收点击
```

**节点**是带着特定能力的对象。按钮知道怎样接收点击，标签知道怎样显示文字。**场景**是一棵可以保存并重复使用的节点树。比如可以先做一张队员卡片，再重复创建六张。每张卡片都来自同一个场景，却可以显示不同人的生命值。

## 3. 让按钮发出第一道命令

选中 **Main**，点击「附加脚本」，选择 GDScript，保存为 `main.gd`。把自动生成的模板整个替换为以下内容。代码缩进要完整保留。这里直接用代码连接信号，无需再用编辑器连接一次。

```gdscript
extends Control

@onready var order: Button = $Order
var paused := true

func _ready() -> void:
    order.pressed.connect(toggle_pause)
    refresh()

func toggle_pause() -> void:
    paused = not paused
    refresh()

func refresh() -> void:
    order.text = "当前暂停，点击开战" if paused else "正在战斗，点击暂停"
```

保存，按 F6。点三次。预期状态按「暂停 → 战斗 → 暂停 → 战斗」变化。若按钮文本变长，请把按钮拉宽，或把文案缩短。

现在逐句拆开。

- `extends Control` 说明这份脚本在普通界面节点的能力之上增加行为。
- `$Order` 是从脚本所在节点找到名叫 Order 的孩子。`@onready` 让程序等节点准备好再取它。
- `var paused := true` 创建一个能记住真假的值，初始为真。
- `_ready` 是引擎在节点准备好后会调用的函数。我们在这里接上线，再画一次正确的初始文字。
- `pressed` 是按钮发出的**信号**。`connect(toggle_pause)` 把点击交给指定函数。此处写函数名，未加调用括号。加了括号就会在连接时先调用它。
- `not` 把真变假、把假变真。`refresh()` 根据新状态更新文字。最后一行中的 `if ... else ...` 是选择一个值的简写。

此时「正在战斗」只是屏幕上的一句话。我们还没有角色、时间和伤害。第 4 章会让暂停真正阻止敌人行动。

## 4. 分清 F5、F6 和文件路径

**F6** 运行你正在编辑的场景，适合测试按钮或一张卡片。**F5** 运行整个项目。第一次按 F5 时若提示选择主场景，选择 `main.tscn`。进入主工程后优先按 F5，直接运行某个战场子场景可能跳过选人和阵容传递。

| 写法 | 该去哪里找 |
|---|---|
| `res://main.tscn` | 当前工程的 `project.godot` 所在目录下的文件 |
| `res://encounter/nvn.tscn` | 在主工程里对应 [选人入口](../../godot_warcraft3/apps/game/encounter/nvn.tscn) |
| `user://encounter_teams_v3.cfg` | 当前游戏的用户数据目录。可从项目菜单打开 |
| `$Order` | 运行中的节点树里 Main 的子节点，和硬盘文件名是两回事 |

选中左侧文件系统里的 `main.tscn`，用文本编辑器只读打开，找一找 `[node`。再对照主工程的 [nvn.tscn](../../godot_warcraft3/apps/game/encounter/nvn.tscn)。它只有少量文字，游戏运行时却出现复杂界面，因为节点也可以由脚本临时创建。

## 5. 故意让它坏一次

把场景树中的 Order 改名为 Start，保留脚本里的 `$Order`。运行时你可能看到 `Node not found`，后面还可能出现对空对象的操作报错。先修第一处。把名称改回 Order，或让代码使用 `$Start`。再次运行。

这个实验教会你三个动作。读第一条报错，找到它指向的脚本行，再看那一行依赖的东西是否真实存在。以后即使一个错误触发十几行红字，也有地方下手。

**加练**　在 Main 下增加一个 `Label`，命名为 `Counter`，放到按钮下方。声明 `var clicks := 0`，每次进入 `toggle_pause` 先执行 `clicks += 1`，在 `refresh` 的最后写 `$Counter.text = "已点击 %d 次" % clicks`。初始应该显示 0，三次点击后显示 3。为什么不在 `refresh` 里增加次数？因为启动时也会刷新，窗口重绘不代表玩家点击过。

---

[回到目录](README.md)　·　下一章 [03 · 读懂 GDScript：让程序替你算一次攻击](03-gdscript.md)

# 第 5 章　读懂主工程：从双击启动到六个人上场

[课程目录](README.md)　/　上一章 [04 · 动手做一款能暂停、能防守、能重开的小游戏](04-duel.md)

你已经做过一个只有一份脚本的游戏。现在打开主工程，会看到成百上千个文件。先把浏览器式的「从上往下看完」习惯放一边。我们只回答一个问题。**双击 Play-NvN 以后，六个人是怎么出现在战场上的？**

## 1. 先画三层目录

```text
myowngame/                         Git 仓库，放文档、工程和工具
├── Play-NvN.cmd                   启动入口
├── docs/                          设计、玩法、研究、本讲义
├── pak-get/                       提取工具和本地交付物
├── archive/prototypes/            开发历史
└── godot_warcraft3/               工程及构建工具
    ├── Build-Encounter.ps1        构建与回归
    ├── .local/                    本机生成物和输入素材
    ├── tools/                     装备、场景和资源工具
    └── apps/game/                 Godot 的资源根目录 res://
        ├── project.godot
        ├── encounter/             这门课的主要阅读范围
        ├── motion/                动作与装备
        └── studio/                角色工作室
```

在编辑器导入工程时，选择 [apps/game/project.godot](../../godot_warcraft3/apps/game/project.godot)。初次阅读可以暂时跳过 `addons`、`external`、大部分 `packages`。项目从一个已有 RTS 工程发展而来，有些文件服务于回音岛、建筑、经济或上游工具。当前 NvN 的战斗规则主要集中在 `encounter`。

## 2. 双击之后的前两秒

右键 [Play-NvN.cmd](../../Play-NvN.cmd)，用文本编辑器打开。`.cmd` 是 Windows 批处理文件，把平时要手输的启动步骤存起来。找四个名字。

| 名字 | 它回答的问题 |
|---|---|
| `ROOT` | 从启动器所在文件夹到主工程，应该往哪走？ |
| `APP` | 引擎要打开哪个项目？ |
| `ENGINE` | 用哪个 Godot 可执行文件？若设置了 `GODOT_EXE` 就使用它 |
| `RTSDND_ART_INDEX` | 基础资源的索引放在哪里？默认在 `.local/encounter/index.json` |

索引像图书目录。知道「战士头像」对应哪个文件，不代表书架上一定有那本书。启动器会检查索引是否存在，[skin.gd](../../godot_warcraft3/apps/game/encounter/skin.gd) 的 `setup` 还要读取它，准备模型和图标。因此有时启动器正常放行，选人页仍提示缺少资源。

主场景在 `project.godot` 中写作 `run/main_scene="res://encounter/nvn.tscn"`。打开 [nvn.tscn](../../godot_warcraft3/apps/game/encounter/nvn.tscn) 就能看到一个名叫 Encounter 的 Node，挂着 [nvn.gd](../../godot_warcraft3/apps/game/encounter/nvn.gd)。`_ready()` 调用 `show_draft()`，从这里进入选人页。

## 3. 选人完成的那一刻

请在四个文件里依次搜索下表中的关键词。每找到一个，就在自己画的流程图上补一个箭头。

| 去哪里找 | 搜什么 | 新发生的事情 |
|---|---|---|
| [draft.gd](../../godot_warcraft3/apps/game/encounter/draft.gd) | `enter.emit` | 阵容通过检查并保存，选人页发出信号 |
| [nvn.gd](../../godot_warcraft3/apps/game/encounter/nvn.gd) | `view.enter.connect` | 外层节点把信号交给 `request_match` |
| [nvn.gd](../../godot_warcraft3/apps/game/encounter/nvn.gd) | `start_match` | 清走旧界面，创建战场，复制阵容，连接返回按钮 |
| [battle.gd](../../godot_warcraft3/apps/game/encounter/battle.gd) | `configure`、`new_round` | 根据每个成员的数据创建参战单位 |
| [arena.gd](../../godot_warcraft3/apps/game/encounter/arena.gd) | `_ready` | 准备光照、场地、相机、角色和界面 |

这里的 `call_deferred` 很值得读。玩家正在点击按钮时，按钮所在的场景正在处理输入。如果当场拆掉这棵节点树，后面的处理还可能碰到它。程序先记下切换请求，稍后统一切换。`switching` 也能挡住同一阶段的重复请求。

`Arena.instantiate()` 根据 [main.tscn](../../godot_warcraft3/apps/game/encounter/main.tscn) 创建一个具体的战场实例。`arena.game.configure(lineup)` 在它被加到树上前完成。这意味着战场开始搭建角色模型时，已经知道该放两个人、六个人还是十六个人。

## 4. 同一名战士有三种形态

一张选人卡中有 `face`、`level`、`scores`、`equipment` 等数据。准备开战时，[teams.gd](../../godot_warcraft3/apps/game/encounter/teams.gd) 算出角色的能力。战斗脚本再创建 `Fighter`，装入生命、冷却、位置和当前动作。最后 [actor.gd](../../godot_warcraft3/apps/game/encounter/actor.gd) 才让玩家看见一个朝向敌人的三维角色。

```text
战前卡片                 战斗单位                     屏幕角色
等级 5                   当前 HP 43                  盔甲与武器
选了健壮     ──────▶     正在追赶红方 2 号   ──────▶  播放跑步动画
装备外观                 剩余冷却 1.4 秒              脚下蓝圈
  保留到下一局               本局持续变化                 随表现需要刷新
```

如果角色血量为 0，却仍在原地跑步，你会先查哪一层？先按 L 确认战斗记录，再看 HUD 血量，最后检查 Actor 和动画是否接收了死亡状态。单独看模型可能让你误以为伤害根本没发生。

## 5. 为什么需要构建？我明明已经有代码了

`.gd` 文件里是 GDScript。`.cs` 是 C#，例如 [UnitQuery.cs](../../godot_warcraft3/apps/game/encounter/UnitQuery.cs) 负责战术查询的一部分。C# 源码要先编译成引擎能加载的程序集。Godot 还要导入它识别的资源。基础美术包则由另一条流程生成。

[Build-Encounter.ps1](../../godot_warcraft3/Build-Encounter.ps1) 把几件事情排好了顺序。先 `dotnet build`，再无窗口导入项目，视参数决定是否生成美术，最后运行几组测试。**`-SkipArt` 的含义是复用已有美术包。空硬盘上加这个开关不会生成素材。**

在 Windows 文件资源管理器中打开仓库根目录，在地址栏输入 `pwsh` 并回车。若找不到命令，可以从 PowerShell 7 终端进入该目录。先执行这些只读检查，每行单独执行。

```powershell
Get-Location
Test-Path ./godot_warcraft3/apps/game/project.godot
Test-Path ./godot_warcraft3/.local/encounter/index.json
dotnet --list-sdks
```

第一条显示当前位置。第二条应返回 True。第三条检查默认资源索引，使用自定义资源位置时另行检查。第四条列出软件开发工具包。主项目和缓存都已备好时，可以用下面的命令启动构建。

```powershell
pwsh -File ./godot_warcraft3/Build-Encounter.ps1 -SkipArt
```

这一步会写入本机构建结果和测试日志。自定义引擎路径使用构建脚本的 `-Godot` 参数，指向 .NET 控制台程序。启动器的 `GODOT_EXE` 和构建脚本参数是两个入口。需要重新准备美术时，先看[主工程构建说明](../../godot_warcraft3/README.md#构建与测试)，确认自己具备相应输入与工具。

## 6. 读代码时怎样做减法

打开 [battle.gd](../../godot_warcraft3/apps/game/encounter/battle.gd) 后只搜 `func tick(`。在纸上写它调用的五个函数名。先不点进任何函数体。你已经从上千行代码里找到了「时间往前走一步」的路线。

**课后题**　点击 B 返回配队后，为什么再次进场时角色不会继承上一场的残血？试着借助 `return_to_draft`、`show_draft`、`configure`、`new_round` 说清楚。参考答案是，外层保留阵容副本，切换时创建新战场，并重新根据角色卡计算开局生命。角色当前 HP 属于上一场的 Fighter。

---

[回到目录](README.md)　·　下一章 [06 · 点中一个人有多难？鼠标、相机与三套坐标](06-input.md)

# Warsmash 的 RTS 框架能否接入 GodotD20

**建议保留 GodotD20 的战斗模拟，先在现有工程中独立实现并对照测试转身与起手时机。** Warsmash 确实有可读的 Java RTS 行为代码。当前仓库没有提供可以直接放进 Godot 的战斗插件。若要原样复用大量 Java 代码，最有价值的验证是让两个单位在没有地图查看器的条件下完成一次攻击，再决定是否引入 JVM。

本次检查了上游固定版本的源码、构建依赖和许可证，核对本地 GDScript 工程。没有编译或运行 Warsmash，没有安装插件、搬入上游代码或改变游戏行为。现有魔兽对照依据见[前次静态分析与九组朝向实验](魔兽争霸3-1.30.4-RTS结构与Godot对照.md)。

## 1. 哪些项目值得复用

| 项目 | 对这个 3V3 最有用的部分 | 直接接入的障碍 |
|---|---|---|
| [Warsmash](https://github.com/Retera/WarsmashModEngine/tree/f9e0aeed4be372d6016519d0e97b384aa873f374) | 最接近本次目标。命令、追击、转向、攻击生效点、后摇、碰撞、自动索敌都能查到源码 | Java、LibGDX、魔兽物编与模拟运行环境相互依赖。当前为 AGPLv3 |
| [OpenRA 移动活动](https://github.com/OpenRA/OpenRA/blob/858393b16c9510b799ed183bdbea8d15aadd420f/OpenRA.Mods.Common/Activities/Move/Move.cs) | 适合研究移动任务拆分、堵塞处理和取消。可与 [Mobile 组件](https://github.com/OpenRA/OpenRA/blob/858393b16c9510b799ed183bdbea8d15aadd420f/OpenRA.Mods.Common/Traits/Mobile.cs) 对读 | C# 有语言层优势，但依赖 Actor、Activity、Trait、格子及专用坐标类型。当前 Godot 工程使用 GDScript。[GPLv3](https://github.com/OpenRA/OpenRA/blob/858393b16c9510b799ed183bdbea8d15aadd420f/COPYING) |
| [0 A.D.](https://github.com/0ad/0ad) | [Formation.js](https://github.com/0ad/0ad/blob/61a3b9507d974084e6badb88a0826bd89a6d5b8b/binaries/data/mods/public/simulation/components/Formation.js) 适合研究队形位置分配，[CCmpPathfinder](https://github.com/0ad/0ad/blob/61a3b9507d974084e6badb88a0826bd89a6d5b8b/source/simulation2/components/CCmpPathfinder.cpp) 适合研究路径与阻挡 | 依赖 Pyrogenesis 的实体、计时与障碍接口。检查的是已归档的 GitHub 快照，[当前上游在 Gitea](https://gitea.wildfiregames.com/0ad/0ad)。[代码与资源按目录采用不同许可](https://github.com/0ad/0ad/blob/61a3b9507d974084e6badb88a0826bd89a6d5b8b/LICENSE.txt) |
| [War3Net](https://github.com/Drake53/War3Net/blob/3ec29805d16214170563c60c09eb02e5654baef7/README.md) | 可考虑用独立 .NET 工具读取自制地图数据、解析 JASS、比较配置 | 转译地图脚本后依然缺少执行魔兽原生命令的引擎。上游 README 将若干运行时组件列为尚待推出。[MIT](https://github.com/Drake53/War3Net/blob/3ec29805d16214170563c60c09eb02e5654baef7/LICENSE) |
| [WurstScript](https://wurstlang.org/features/backends.html) | 适合在魔兽端制作行为测量地图 | 编译目标为 JASS 或 Lua，运行时仍由游戏提供。不能直接接管 Godot 的移动与攻击。[编译器仓库许可证](https://github.com/wurstscript/WurstScript/blob/9afd5e2a186608b84fdb03d371ff1bad0e6c238e/LICENSE)为 Apache 2.0 |

这五项里，没有一项经本次核查能作为现成的 Godot RTS 插件直接替换 [battle.gd](../../../archive/prototypes/GodotD20/battle.gd)。如果目标是少调手感，优先读 Warsmash 的行为实现，遇到多人挤位再研究 0 A.D.。

## 2. Warsmash 里一条命令如何执行

以下链接均固定到 Retera/WarsmashModEngine 的 `f9e0aeed4be372d6016519d0e97b384aa873f374`。它是社区重实现，具体时序不能直接当作暴雪 1.30.4 的实测结果。

| 阶段 | 源码定位 | 对 GodotD20 的意义 |
|---|---|---|
| 选中队伍，下达地点指令 | [MeleeUI](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/ui/MeleeUI.java#L4136-L4163)、[CPlayerUnitOrderExecutor](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/players/CPlayerUnitOrderExecutor.java#L42-L114) | 可学习将单位、能力、命令、目标和排队意图分开。鼠标只提交请求，后续也能供数字键、战术脚本复用 |
| 进入队列、替换或取消 | [CUnit.order](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CUnit.java#L2436-L2508)、[beginOrder](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CUnit.java#L2581-L2591) | 追加命令、替换旧命令和暂时不可打断是三种不同情况。我们的部署仍可以只保留最后一条 |
| 执行前验证 | [COrderTargetPoint](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/orders/COrderTargetPoint.java#L45-L67)、[CAbilityMove](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/abilities/CAbilityMove.java#L82-L143) | 指令恢复时重新检查角色、目标和能力有效性，避免暂停期间的旧状态泄漏 |
| 转身并接近 | [CBehaviorMove](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorMove.java#L183-L245)、[CPathfindingProcessor](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/pathing/CPathfindingProcessor.java#L66-L90) | 转速、允许移动的角度和路径准备状态均参与移动。现有平地 3V3 可以先保留本地避让 |
| 进入射程并瞄准 | [CAbstractRangedBehavior](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CAbstractRangedBehavior.java#L56-L116)、[CGameplayConstants](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CGameplayConstants.java#L128-L140) | 攻击使用单独的角度窗口，转向之后能否起手需要一项逻辑判断。不要把模型插值当成逻辑朝向 |
| 出手、后摇、冷却 | [CBehaviorAttack](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorAttack.java#L46-L125)、[CUnitData](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/data/CUnitData.java#L568-L613) | 出手点、后摇结束、下次可攻击时间各自计时，还有射程余量。当前原型通用前摇 0.27 秒，射程余量 50 |
| 停止、坚守和进攻移动 | [停止](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorStop.java#L20-L31)、[坚守](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorHoldPosition.java#L20-L31)、[进攻移动](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorAttackMove.java#L24-L58) | Warsmash 的停止状态仍会尝试索敌，坚守限制移动。目前 Godot 的停止分支直接返回，属于可以单测的行为差异 |

### 影响最大的两处冲突

**结算权。** [近战攻击](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/combat/attacks/CUnitAttackNormal.java#L35-L46) 会直接写入伤害，[远程攻击](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/combat/attacks/CUnitAttackMissile.java#L88-L106) 会创建弹道并在命中路径写入伤害。若沿用现有 D20，适配层要在伤害写入前截断上游默认结算。近战只提交一次出手事件，远程只把弹道交给一个系统推进，抵达后由 `strike()` 投一次骰。还要避免上游预先掷伤害骰改变我们的随机数序列。

**时钟。** [WarsmashConstants](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/util/WarsmashConstants.java#L17-L22) 为每秒 20 步，[War3MapViewer](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/War3MapViewer.java#L1182-L1191) 累积时间推进模拟。[本地测试](../../../archive/prototypes/GodotD20/tests/check.gd) 每秒 60 步。假设同样使用 0.27 秒，按上游整步截断就是 5 个 50 毫秒步长，本地现行计时从第 1 步起手到第 18 步出手。两个引擎还可能存在起手帧计数差异。建议先对比毫秒与事件次序。若保留 Java 后端，暂停时必须停止模拟且不积累补帧债务。

## 3. 为什么不能只拿走几个 Java 文件

[Gradle 模块清单](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/settings.gradle) 将工程分成 desktop、core、server、shared、fdfparser 和 jassparser。[core 的构建依赖](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/build.gradle#L65-L84) 包含 LibGDX、共享模块、两套解析器及其他库，[core/build.gradle](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/build.gradle) 设置 Java 17。模拟位于 core 内。当前快照全仓只查到 [War3MapViewer 初始化 CSimulation](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/War3MapViewer.java#L2432-L2443) 这一处直接构造调用。

| 对固定快照的只读统计 | 结果 |
|---|---:|
| simulation 目录及其子目录的 Java 文件 | 1,153 |
| 以上文件总行数，含注释、空行 | 79,742 |
| 其中直接导入 LibGDX 的文件 | 47 |
| 直接导入解释器包 com.etheller.interpreter 的文件 | 89 |
| 分别从移动、攻击、寻路和模拟入口出发，递归追踪仓库内显式 import 可达的 Java 文件 | 四个入口均为同一组 865 个 |
| 其中 core / jassparser / fdfparser / shared | 707 / 118 / 37 / 3 |

统计方法为按 Java 包名和文件名建立索引，从 `CBehaviorMove`、`CBehaviorAttack`、`CPathfindingProcessor`、`CSimulation` 分别递归追踪能够精确匹配文件的 import 并去重，包含入口自身。没有解析隐式同包引用、通配符、反射或外部库，未使用的导入也可能在内。**865 是静态可达数量，不是最少移植文件数，也不是编译结果。**

两条短路径说明了实际难点。

- [CBehaviorMove](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/behaviors/CBehaviorMove.java#L15-L18) → [CUnit](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CUnit.java#L637-L650) → [RenderUnit](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/rendersim/RenderUnit.java#L72-L88) → War3MapViewer。这里有一条依赖只是为读取颜色常量。仅在依赖图中移除 CUnit 到 RenderUnit 的边，攻击入口仍可达 865 个文件，说明还有别的路径。
- [CSimulation 构造器](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CSimulation.java#L139-L171) 要求地图配置、单位与技能等对象表、路径网格、碰撞边界、随机源、渲染和错误接口。[模拟与显示之间的接口](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/util/SimulationRenderController.java) 有 59 个方法声明，含重载。它还负责[创建单位和弹道](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/core/src/com/etheller/warsmash/viewer5/handlers/w3x/simulation/CSimulation.java#L320-L405)，无法用一个全空的显示适配器解决。最小实验只需实现经过的调用，其余应明确报错。

另有一个本机限制。[上游 README 的 1.30 说明](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/README.md#L30-L34) 要求预先整理好的文件夹与 Warsmash 自带的 resources。它说明直接读取 CASC 的支持从 1.32.10 起。当前本机 1.30.4 安装目录不能作为已经验证可直接挂载的数据源。优先用我们自己的小队配置做试验。

## 4. 三种接入方案

| 路线 | 能保留的东西 | 主要代价 | 本项目判断 |
|---|---|---|---|
| Java 模拟后端 + Godot-JVM | 尽量保留 Java 单位、命令和行为代码，Godot 负责输入和画面 | JVM 工具链、模拟初始化、数据适配、结算改造、导出测试 | 唯一值得先验证的同进程大规模源码复用路线 |
| 独立 Java 进程 + 本地消息 | Java 侧开独立模拟，Godot 交换命令和快照 | 仍需脱离原查看器运行。另有进程启动、时序、断连和部署成本 | 对 3V3 开销较大，适合用作对照工具 |
| 保留 GDScript，按行为逐项实现 | 保留现有界面、场景、D20、技能、弹道、暂停和测试 | 仍要校准行为参数，需要对照样本 | **推荐作为主线** |

[Godot 官方脚本支持](https://docs.godotengine.org/en/stable/getting_started/step_by_step/scripting_languages.html) 不包括直接导入 Java 源文件。[Godot-JVM 社区扩展](https://github.com/utopia-rise/godot-jvm/blob/6801481b4bb891e3e4acebc9002f3e7cc70c1491/README.md) 说明支持 Java、Kotlin 和 Scala，要求 Godot 4.7+ 和 JDK 17+，桌面发行可以嵌入 JRE。你已有的 4.7.2 满足插件文档所列的引擎最低版本，仍需验证具体发行包与 .NET 编辑器组合。当前项目没有安装该插件，PATH 未找到 java 或 javac，JAVA_HOME 未设置。4.5.1 不满足这版插件的最低要求。

### 不改变现有操作的最小验证

1. **先做 Java 侧双单位试验。** 只放两个无美术单位、一块平地、一条目标命令。用自有的最小数据，检查能否在不打开 LibGDX 窗口、不启动 War3MapViewer 的情况下完成创建、转身、接近、出手。若必须加载完整前端或整套原版对象数据才能前进，停止扩大这条路线。
2. **验证 D20 结算边界。** Java 侧只报告近战出手或远程发射。检查上游默认伤害没有先扣血，Godot 只结算一次。暂停两秒，双方状态与待发弹道都不推进，恢复后没有额外攻击。
3. **再做 Godot 桥接。** 保持 [hud.gd](../../../archive/prototypes/GodotD20/hud.gd) 的鼠标和 Q/W 入口，通过 [arena.gd](../../../archive/prototypes/GodotD20/arena.gd) 每个逻辑步批量提交命令、读取快照和事件，避免每帧为每个字段跨语言调用。让 [actor.gd](../../../archive/prototypes/GodotD20/actor.gd) 保持显示层角色。
4. **用行为决定是否值得继续。** 对同一目标做 0°、90°、180° 三种朝向，另测起手中改令、刚出射程、三人围攻。对比魔兽自制地图、当前 Godot 以及候选实现。记录第一次移动、出手、弹道抵达、命令取消和卡位时长。只有可复现的差异缩小才值得进一步接入。

若选择 GDScript 主线，第一轮只改 [battle.gd](../../../archive/prototypes/GodotD20/battle.gd) 中的逻辑朝向、攻击生效点、后摇与取消时机。原有九组测试中三个职业均在第 18 步出手，与初始角度无关。先保留这组基线，再验证转向的影响。暂缓更换寻路、UI 和角色资源。

## 5. 开源许可与发布边界

- [Warsmash 当前许可证](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/LICENSE#L540-L562) 为 AGPLv3，[README](https://github.com/Retera/WarsmashModEngine/blob/f9e0aeed4be372d6016519d0e97b384aa873f374/README.md#L128-L130) 还特意解释了旧 MIT 资料的由来。项目不附带魔兽资源。
- 我们仓库的 [LICENSE](../../../LICENSE) 是 GPLv3 文本。[GPLv3 第 13 条](https://opensource.org/license/gpl-3.0) 和 [AGPLv3 第 13 条](https://opensource.org/license/agpl-3.0) 允许在规定条件下组合，原有部分各自保留适用条款。若修改后的程序支持远程网络交互，要特别检查向远程用户显著提供对应源码的义务。后续房主联机设计应把这项检查计入发布流程。
- 若直接复制或翻译上游源码，记录源文件、固定提交、版权与许可声明、修改记录、构建方法和第三方依赖。改写成 GDScript 或拆成两个进程，都不能单凭技术形式判断许可范围。公开发行前按实际组合复核。以上是工程筛查，不构成法律意见。

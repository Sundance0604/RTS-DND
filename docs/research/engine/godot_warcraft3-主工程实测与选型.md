# godot_warcraft3 能否承接 RTS-DND 3V3

**结论：先保留 GodotD20 主工程。值得引入的是这份项目的 RTS 模块，整仓替换目前会失去已经能玩的版本。** 现阶段最值得做的一次集成是让现有输入和战斗规则驱动六个使用新导航的单位。需要更完整的 HUD、经济和地图编辑能力时，再决定是否转到上游的游戏场景。

## 1. 实际下载与验证环境

[本地仓库](../../../.research/godot_warcraft3/README.md) · [GitHub 固定版本](https://github.com/LiGameAcademy/godot_warcraft3/tree/18b7a7013b78dfc96ab52b231edb6ab8646f3d21) · [游戏入口](../../../.research/godot_warcraft3/apps/game/project.godot) · [现有可玩版](../../../archive/prototypes/GodotD20/README.md)

| 组件 | 锁定提交 | 本机核对 |
|---|---|---|
| godot_warcraft3 | `18b7a701` | 浅克隆。游戏、地图编辑器、资产查看器已同步并无窗口导入 |
| [rts_kernel_cs](../../../.research/godot_warcraft3/external/rts_kernel/README.md) | `db4c2ce2` | 对齐主仓库锁定版本，C# 内核编译和测试通过 |
| [技能插件](../../../.research/godot_warcraft3/addons/godot_ability_system/LICENSE) | `a360f405` | 已同步游戏工程 |
| [PankuConsole](../../../.research/godot_warcraft3/addons/panku_console/README.md) | `863324df` | 镜像仓库未提供该 Git 对象。核对镜像 COMMIT_SHA 后从 [原始仓库](https://github.com/Ark2000/PankuConsole/commit/863324dfb752cc19a0520d759ee2007259b8417f) 补齐同一提交，已见初始化日志 |

本机用 Godot 4.7.2 .NET、.NET SDK 10.0.401 和 Godot 自带离线 NuGet 包。游戏 C# 项目编译为 net8.0，0 警告、0 错误。Godot 导入返回成功，但游戏端打印过编辑器设置初始化及退出时资源未释放提示。所有验证均为无窗口测试，未检查实际帧率、显卡渲染或手动手感。下载内容、临时依赖和测试放在本机 `.research/`，已从外层 Git 忽略。未改上游受版本管理的源码，未替换 GodotD20。

## 2. 它实际上有两套运行路径

| 路径 | 负责什么 | 对项目的影响 |
|---|---|---|
| [游戏主场景](../../../.research/godot_warcraft3/apps/game/scenes/game_main.tscn) → [GameDirector](../../../.research/godot_warcraft3/apps/game/app/game_director.gd) → [gameplay](../../../.research/godot_warcraft3/packages/gameplay/README.md) | GDScript 组合玩家输入、UI、单位、寻路、攻击、技能、生产和电脑对手 | 想保留现成画面与操作，需要沿这条路径适配场景和数据 |
| [C# 桥](../../../.research/godot_warcraft3/apps/game/adapters/godot/RtsKernelBridge.cs) → [内核](../../../.research/godot_warcraft3/external/rts_kernel/src/Rts.Kernel/Rts.Kernel.csproj) | 固定步、指令、实体、导航、动态障碍、快照和事件。仓库中由独立的[移动](../../../.research/godot_warcraft3/apps/game/scenes/rts_kernel_bridge_probe.gd)和[导航](../../../.research/godot_warcraft3/apps/game/scenes/rts_kernel_navigation_probe.gd)场景验证 | 桥上没有完整攻击、技能和 HUD 接口。单独接入 C# 不会自动获得主场景的战斗功能 |

主仓库受 Git 管理的文件含 685 个 GDScript 和 5 个 C# 源文件，不含子模块和生成副本。游戏应用内两个 C# 源文件分别是资源进程探测及 RTS 桥。主场景没有挂载该桥。**不能把内核测试的结果直接算成主场景的验证结果。**

## 3. 模块核对

| 模块 | 已有实现与证据 | 迁入 3V3 的实际缺口 |
|---|---|---|
| 操作 | [选择器](../../../.research/godot_warcraft3/apps/game/client/selection/unit_selector.gd)有点选、框选和主单位切换。[输入控制器](../../../.research/godot_warcraft3/apps/game/client/interaction/input/match_input_controller.gd)与[命令模块](../../../.research/godot_warcraft3/apps/game/client/interaction/command_input_module.gd)处理右键、停止、移动、进攻、巡逻及目标选择。命令请求、输入模块和智能命令测试通过 | 需保留 F1–F3、Q/W、暂停期间操作、取消瞄准和每人最后一令。测试主要验证接口，未验证完整操作手感 |
| 移动 | [导航器](../../../.research/godot_warcraft3/packages/gameplay/features/navigation/presentation/unit_navigator.gd)处理路点、移动转速、转弯减速、避让和分离。[路径查询](../../../.research/godot_warcraft3/packages/gameplay/features/navigation/logic/path_query.gd)、编队、群移、转向、路径平滑及综合寻路有测试覆盖 | GDScript 导航使用场景、地形与单位类型数据。若用 C# 替换移动，只保留一个位置写入方，避免与现有 walk/separate 同时推单位 |
| 普攻 | [AttackController](../../../.research/godot_warcraft3/packages/gameplay/features/combat/actions/attack_controller.gd)有追击、前摇、出手点、冷却、攻击移动和坚守。[ProjectileService](../../../.research/godot_warcraft3/packages/gameplay/features/combat/actions/projectile_service.gd)处理远程和法术弹道 | 移动可逐渐转身，攻击的 _face_target 却直接设置 rotation.y。实测背向时会立即转正。需保留本项目起手角度、取消后摇和防重复掷骰规则 |
| 技能 | [技能表](../../../.research/godot_warcraft3/packages/gameplay/catalog/ability_behavior_catalog.gd)与[施法控制器](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/logic/ability_cast_controller.gd)有目标过滤、走入射程、读条、引导、取消。另有法力、冷却、自动施放、光环和状态效果 | 找到六项所需技能中的四项对应实现。召唤寿命测试通过，完整技能链未验证 |
| UI 与控制台 | [主 HUD](../../../.research/godot_warcraft3/apps/game/scenes/game_hud.tscn)、[命令卡](../../../.research/godot_warcraft3/apps/game/client/command_card/command_card.gd)、头像、小地图、状态图标、物品栏、资源条、对局结果，另有 [Panku 性能命令](../../../.research/godot_warcraft3/apps/game/client/debug/perf_probe.gd) | 命令卡模块测试通过。图标、头像、光标和演出依赖外部数据。现有调试控制台没有实现项目的战术管道、矩阵指令和脚本语义 |
| AI 与对局 | [对手模块](../../../.research/godot_warcraft3/apps/game/app/match/opponent_ai_module.gd)提供经营和军队逻辑。主场景默认加载 Echo Isles，生成双方基地，开启经济和军队 AI。另有采集、建造、训练、升级、商店、英雄成长等实现 | [胜负规则](../../../.research/godot_warcraft3/packages/gameplay/match/rules/melee_victory_rules.gd)看团队剩余建筑。需要单独的遭遇战开局、三英雄 AI、召唤物排除、英雄全灭和重开逻辑 |
| 工具和美术 | [地图编辑器](../../../.research/godot_warcraft3/apps/map_editor/project.godot)、[资产查看器](../../../.research/godot_warcraft3/apps/asset_viewer/project.godot)、模型编译和缓存校验工具均在仓库。编辑命令、文件与历史操作、资产审计目录测试通过 | 未附带完整游戏美术和地图数据。实际地图编辑预览、角色模型与完整 HUD 没有通过端到端检查 |

### 六个技能怎么接

| 技能 | 上游代码 | 适配要求 |
|---|---|---|
| 风暴之锤 | [有弹道和眩晕](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/logic/storm_bolt_ability.gd) | 弹道到达时只做一次判定。上游在伤害调用后单独加眩晕，未命中时必须跳过 |
| 雷霆一击 | [有范围伤害与减速](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/logic/thunder_clap_ability.gd) | [范围结算](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/effects/effect_damage_aoe.gd)按成功处理收集目标。需区分请求有效和 D20 命中，避免未中也减速 |
| 冰风暴 | [有多波暴风雪](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/logic/blizzard_zone.gd) | 上游含引导、分波和友伤。保留本项目单次对敌逐人判定、未中半伤，避免多次掷骰 |
| 水元素 | [有召唤](../../../.research/godot_warcraft3/packages/gameplay/features/abilities/logic/summon_unit_ability.gd) | 对齐 15 秒寿命、可控、重复召唤的身份校验及不计入胜负 |
| 刀扇 | 当前行为表未发现对应项 | 沿用现有范围独立检定，未中零伤 |
| 闪烁 | 当前行为表未发现对应项 | 沿用现有落点预览、射程截断和空位搜索。已有群体传送的选人、引导规则不适用 |

## 4. 两项专门验证

**① C# 核心能独立服务六单位移动。** [测试脚本](../../../.research/checks/six_units.gd) · [实测日志](../../../.research/checks/six-out.log)

在 Godot 通过原始 C# 桥建立 24 × 16 网格，30 Hz，两个玩家各三个单位，中央有一面只留绕行空间的墙。所有单位接到向对面移动的命令后，连续 12 个 Godot 处理帧不调用 Step。此间模拟帧和单位位置保持不动。恢复推进 450 步后，6 个单位都绕行并抵达指定目标，记录到的穿墙次数为 0。还原开始移动前的快照并重放 450 步，状态摘要一致。

这只验证了测试地图的导航和时钟控制，未测试单位包围、对打、完整碰撞或多人同步。上游 500 单位压力用例虽通过分离和恢复断言，但记录 94 次 MoveFailed，结束时还有 321 条移动命令。不能由此推断大规模寻路已成熟。

**② GDScript 普攻可接入 D20。** [测试脚本](../../../.research/checks/attack_policy.gd) · [测试场景](../../../.research/checks/attack_policy.tscn) · [实测日志](../../../.research/checks/attack.log)

用两个无模型节点、一条仅在内存中生效的自制武器数据和原始 AttackController，注入临时 [DamagePipeline](../../../.research/godot_warcraft3/packages/gameplay/features/combat/logic/damage_pipeline.gd) 子类。固定命中加值 +6、目标 AC 16、伤害 8。两次调用分别用骰面 9 和 10，生命依次为 96 和 88。未发现原有护甲减伤和新规则重复扣血。该测试只覆盖近战普攻的一个命中边界，未接入实战项目，也未验证远程、死亡、法术或随机性。

**战术暂停仍需开发。** [CommandRouter.submit_request](../../../.research/godot_warcraft3/packages/gameplay/entities/commands/command_router.gd) 当前统一处理停止、移动、指定攻击和攻击移动，显式拒绝追加命令。技能还走独立的目标选择和施法模块。当前规则每人只留最后一令，可在执行前为移动、攻击、技能统一暂存目标与落点，恢复时再检查目标存活、召唤物身份和冷却。切换暂停还要处理 GDScript 的 AI、施法、状态、弹道、召唤、动画以及 [场景计时器](../../../.research/godot_warcraft3/packages/foundation/infra/scene_delay.gd)，并让镜头与输入继续工作。单独停止 C# 步进无法暂停整场游戏。

## 5. 构建、测试与启动障碍

| 检查 | 结果 | 范围 |
|---|---|---|
| [C# 内核与数据集成](../../../.research/checks/kernel.log) | 3,224 项内核检查、4 项内容集成检查通过 | 不包含渲染与完整实战 |
| [游戏 C# 构建](../../../.research/checks/build.log) | 成功 | 使用本机 .NET 和 Godot 离线包 |
| [游戏默认用例](../../../.research/checks/game-results.txt) | 28 项中 17 通过、6 未通过、5 超时 | 首轮 16 通过。创建本地临时目录后，[模型表现用例复测](../../../.research/checks/compiled-retest.log)通过 |
| 额外游戏用例 | 15 项中 9 通过、6 未通过 | 补测移动、编队、输入、技能等 |
| [编辑器和查看器](../../../.research/checks/tools-results.txt) | 10 项中 4 通过、2 未通过、4 超时 | 需要真实数据的场景未验证 |
| [游戏主入口](../../../.research/checks/boot-out.log) | 无窗口加载到资源向导，限制 160 帧后退出 | 未见 ASSET_CACHE_READY 或 APP startup PASS。退出码 0 不能表示开局成功 |

[逐项清单](../../../.research/checks/results.md) · [本机执行器](../../../.research/checks/verify.py) · [上游测试入口](../../../.research/godot_warcraft3/tools/workspace/test_apps.py)

本机沿用上游的用例准备和通过判据，单项观察上限从 240 秒缩短到 22 秒，便于对缺资源的场景做初筛。共 53 项 Godot 用例，计入一次复测后 30 通过、14 未通过、9 超时。超时保留为未确认。不要将这个比例当成功能完成度，也不能把所有未通过都归因于引擎缺陷。

- **资源阻塞。** 本机 1.30.4 为 Data/config、data、indices 布局，安装目录未找到经典 MPQ。仓库的[源导入器](../../../.research/godot_warcraft3/tools/asset-convert/src/runtime-source-import.mjs)使用 ClassicMpqSource。[启动脚本](../../../.research/godot_warcraft3/apps/game/boot.gd)会先进入资源检查流程。按本机当前配置，缺少地图高度、单位武器表、技能数据和 UI 等，不能直接完成开局。换了数据源仍需复测。
- **独立的测试问题。** [模块绑定测试](../../../.research/godot_warcraft3/tests/integration/selftest_module_bindings_game.gd)第 48 行 SelectorStub 与 UnitSelector 类型不兼容。若干技能自测以独立脚本启动时报 TagManager 不可见，同时也缺技能表。[追击朝向用例](../../../.research/checks/game-selftest_attack_chase_facing.log)在缺 UnitWeapons 数据时未进入预期前摇。不能据此断言完整资源下该功能损坏。
- **资源与代码需分别规划。** 主仓库、C# 内核和两个插件所附许可证为 MIT，游戏美术与地图数据不随这些代码附送。我们的独立原型可以继续用现有自制角色和场地。

## 6. 主工程选择与验收门槛

1. **现在保留 GodotD20。** 保持当前场地、角色、HUD、战斗判定和暂停操作可玩。先让新导航通过统一接口提供位置、速度和到达状态。若用 C# 桥，将本项目 60 Hz 战斗时钟与 30 Hz 导航分频，并继续用战斗层处理转身和出手。
2. **若想采用上游完整界面，另做独立遭遇战入口。** 用自有场地和单位数据启动六人对战，关闭双方基地、经济和生产，替换建筑判负逻辑。先核实无外部游戏安装时选中、框选、命令卡、目标圈、头像和冷却反馈是否齐全，再判断节省了多少开发。
3. **满足以下条件再切换主工程。** 启动不要求调试者手工补缓存。战法贼六技能与水元素可用。暂停期间可改令，恢复无补帧或二次掷骰。正侧背转身差异保留。双方英雄全灭判定和重开正确。通过 [GodotD20 现有测试](../../../archive/prototypes/GodotD20/tests/check.gd)的等效检查与 60 局模拟，再对照人工操作手感。

这次没有切换技术栈或把外部工程推送到远端。两项隔离验证和日志都在本机调研目录，当前双击 [Play.cmd](../../../archive/prototypes/GodotD20/Play.cmd) 仍运行原来的 3V3。

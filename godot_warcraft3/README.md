# RTS-DND 主工程

双击仓库根目录的 [Play-NvN.cmd](../Play-NvN.cmd)，或用 Godot 4.7.2 .NET 打开 [apps/game/project.godot](apps/game/project.godot) 按 F5。默认进入 [选人场景](apps/game/encounter/nvn.tscn)。[Play-3v3.cmd](../Play-3v3.cmd) 直接打开经典 3v3。[Play-War3Godot.cmd](../Play-War3Godot.cmd) 仍启动上游回音岛的本地副本。

## 自定义遭遇战

1. 首次默认 3v3。用顶部的加减按钮选 1v1 到 8v8。左侧切换蓝队（玩家）和红队（电脑），点队员，再点中间头像替换。允许重选同一角色，也可把蓝队复制给红队后单独编辑。
2. 12 个头像各有对应模型。同职业的角色共用基础数值与技能池，换同职业头像会保留构筑，换职业则恢复新职业的默认配置。右上角可以预览模型及属性。
3. 每人 3 点，默认各投 1 点，每项最多 2 点。先减后加，在主属性、体质和防御训练之间分配。主属性影响命中与普攻，体质影响生命，防御训练影响 AC。
4. 点右侧技能槽，再点下方技能替换。已装备的技能会与当前槽位交换。悬停查看说明。战士、盗贼四选二用 Q/W，法师七选四用 Q/W/E/R。
5. 点击“进入战场”或按 Enter，自动保存双方构筑到 `user://encounter_teams_v1.cfg`。部署时可先安排指令，按空格开战、暂停或继续。暂停时每人保留最后一条指令。
6. F1–F8 或点右侧蓝队头像选人。右键点敌人头像集火，点队友头像跟随。单体技能也可点右侧头像指定目标。L 显示最近的战斗记录，B 结束当前对战并返回配队页。再次开战会重新计分。

首次可以先按 F2，按 Q 后点红队脚下布置冰风暴。按 F3 用 Q 指定红方法师施放捕获网。按空格观察两次判定，按 L 查看命中与伤害。

## 经典 3v3

从选人页点“经典 3v3”或用独立快捷入口进入。这里沿用原来的固定阵容和六项技能。

1. 按 F1 选战士，按 Q 后点红方战士，安排飞锤。
2. 按 F2 选法师，按 Q 后左键点地面安排冰风暴。蓝圈表示半径。
3. 按 F3 选刺客，按 W 后点落点。超出射程会截断，落点被占用时搜索附近空位。
4. 空格开战。可以随时再按空格暂停，改令后再按空格继续。暂停期间每人保留最后一条命令。弹道、动作、冷却、召唤寿命、状态与 AI 使用同一战斗时钟。英雄全灭判负，水元素不影响胜负。

| 控制 | 功能 |
|---|---|
| 左键点选或拖框，Tab | 选友军，多选时切换主控 |
| 右键地面、敌方、友方 | 移动、集火、跟随 |
| A 后左键，S，H | 攻击或攻击移动，停止，坚守 |
| Q / W | 经典模式下战士飞锤 / 雷霆一击，法师冰风暴 / 水元素，盗贼刀扇 / 闪烁 |
| Esc 或右键 | 取消瞄准。Esc 也可取消框选或关闭文字输入 |
| 方向键、鼠标贴边、Alt + WASD | 沿屏幕方向移动镜头，拖框时停止贴边滚动 |
| Alt + Q/E，滚轮，Home | 旋转，缩放，重置镜头 |
| Enter | 输入 -r 重开、-cam 回中、-p 暂停或继续、-auto 切换自动连战 |

## 结构与可替换内容

- [teams.gd](apps/game/encounter/teams.gd) 维护选人表、头像与模型对应关系、属性换算和存档校验。[draft.gd](apps/game/encounter/draft.gd) 负责编辑与预览。[nvn.gd](apps/game/encounter/nvn.gd) 将两队配置复制到独立战斗场景。新增角色时也需更新 [资源清单脚本](tools/encounter-pack.mjs) 和预览镜头高度。
- 主工程取自 godot_warcraft3 的 18b7a701 游戏应用快照，含已展开的 packages、运行插件和 rts_kernel_cs 源码。直接维护 apps/game 内的源文件。上游的多应用同步脚本不适用于此目录。授权文件见 LICENSE、licenses/ 与 external/rts_kernel/LICENSE。
- 遭遇战使用主工程的模型编译、缓存、队色、坐标体系和 Godot 项目。独立的 [battle.gd](apps/game/encounter/battle.gd) 继承 GodotD20 的 60 Hz 模拟、平地避让、施法、AI 和胜负规则。此模式没有加载基地、采集、建筑判负、地图寻路或第二套伤害系统。
- [balance.gd](apps/game/encounter/balance.gd) 集中保存角色、技能和时间参数，按开头枚举排列。修改后重新启动。范围检定逐目标投 D20，加值达到 AC 即命中。冰风暴按一次范围攻击计算，未中半伤。飞锤和雷霆一击只在命中后触发控制。改动默认平衡时也要核对测试中固定的预期值。
- [skin.gd](apps/game/encounter/skin.gd) 定义模型、图标、动画与缩放。默认索引在 .local/encounter/index.json。可复制该索引，用 RTSDND_ART_INDEX 指向新索引的绝对路径，文件值相对于新索引目录或使用 res:// 路径。模型可用 Godot 场景，包含 MeshInstance3D 和 AnimationPlayer。自制模型可将 wc3_team_colors 设为 false，保留脚下阵营圈。用 [actor.gd](apps/game/encounter/actor.gd) 适配动作，出手时刻由战斗模拟决定。草地和泥地使用 8×4 图集，布局变化时修改 ground.gdshader。
- 本机游戏资源、生成包和 DLL 均留在本地。普通启动无需运行 Node 或访问魔兽安装目录。当前原型依赖本地资源包或自备替换包。

## 构建与测试

本机已经生成资源。在此目录运行 PowerShell 脚本 `./Build-Encounter.ps1 -SkipArt` 可复用本地包，构建 .NET、导入 Godot 并运行 [经典模式测试](apps/game/encounter/tests/check.gd) 和 [NvN 测试](apps/game/encounter/tests/nvn.gd)。对应日志为 .local/tests.log 和 .local/nvn-tests.log。前者包含 60 局对战，后者检查选人、存档、技能、暂停、战场操作以及 8 种规模共 24 局自动对战。仅有旧版 3v3 资源包时要先重新生成美术。

重新生成美术时运行 `./Build-Encounter.ps1`。用 -Godot 指定 4.7.2 .NET 控制台程序，-GameDir 指定本地 1.30.4 CASC 安装目录，-CascDll 指定 x64 CascLib.dll。本机工具目录已有该库。首次准备还需 .NET SDK、Node.js、npm 锁定依赖与 Godot 的离线 NuGet 包。资源生成由 tools/encounter-pack.mjs 调用上游转换器与 Godot 编译 worker。仅提供当前 Windows 开发环境的启动与验证流程。

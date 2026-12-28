# RTS-DND 主工程

双击仓库根目录的 [Play-NvN.cmd](../Play-NvN.cmd)，或用 Godot 4.7.2 .NET 打开 [apps/game/project.godot](apps/game/project.godot) 按 F5。默认进入 [选人场景](apps/game/encounter/nvn.tscn)。[Play-3v3.cmd](../Play-3v3.cmd) 直接打开经典 3v3。[Play-War3Godot.cmd](../Play-War3Godot.cmd) 仍启动上游回音岛的本地副本。

## 自定义遭遇战

1. 首次默认 3v3。用顶部的加减按钮选 1v1 到 8v8。左侧切换蓝队和红队，点队员，再选中间的职业和右侧形象。两队均可单独编辑，也可以先复制蓝队。
2. 四个职业各有四个形象预设。按住模型拖动可旋转，点击下方装备行选择护甲、头盔、主手和适用的副手。装备只改变外观。换同职业形象保留配点、技能和适配装备，切换职业恢复该职业的默认配置。旧存档可继续使用。
3. 在右侧设职业等级（1～6，默认 5）与六维。每项 8～18，合计 74，先减后加。悬停查看强韧、反射、意志和各技能 DC。战场悬停左下人物面板查看六维和豁免，L 查看检定明细。详见 [六维、BAB 与修订稿实装对照](NvN六维与豁免实装对照.md)。
4. 默认进入职业树。选分支和通用专长，悬停技能查看解锁条件、冷却、检定与使用次数。战技职业 3 级开放 Q W，5 级再开 E R。法师点“法术矩阵”或按 F，每行准备一项。详见[四职业与伤害规则](NvN四职业与伤害规则.md)。
5. 点击“进入战场”或按 Enter，保存到 `user://encounter_teams_v3.cfg`。点顶部“职业树 / 自由配技”可单独切换当前角色，点“旧阵容”读取 v2 或 v1 存档，保留旧文件。部署时可先安排指令，空格开战、暂停或继续。
6. F1–F8 或点右侧蓝队头像选人。右键点敌人头像集火，点队友头像跟随。单体技能也可点右侧头像指定目标。L 显示最近的战斗记录，B 结束当前对战并返回配队页。再次开战会重新计分。

默认阵容中，按 F2 选法师，依次按 F、R、W，再点红队脚下施放火球术。按 F3 选游侠，用 W 对红方法师施放捕获网。按空格观察两次判定，按 L 查看命中与伤害。

## 角色装配与圣武士

经典 3v3 和 NvN 的人形角色共用 [装配逻辑](apps/game/encounter/loadout.gd)。战士持斧，游侠和自由配技的盗贼双持匕首，法师持杖，圣武士持剑盾。分别使用本机已绑定的 Darius、Akali、Soraka、Leona 动作库。经典模式保持原阵容和技能，水元素仍用原模型。

[人物动作](apps/game/encounter/combat_motion.gd) 按本机绑定库的原始速度播放。战士、法师、盗贼交替使用两段普攻，圣武士轮换三段。每段的武器接触或弹道发射时点写在 [ATTACK_MARKERS](apps/game/encounter/balance.gd)，根据绑定后的武器运动估算，独立于角色攻击间隔和技能冷却。后续行动可以打断收招，通过姿势混合衔接，不强制加速播完。技能结算仍按本项目的前摇表。暂停冻结动作，胜负判定后保留最后的收招和倒地。

NvN 和经典 3v3 采用对应英雄一级无加成的基础数值。四个职业每秒普攻 0.625 次，连续普攻的两次起手相隔 1.60 秒。每秒移动的地图单位数为战士 [340](https://wiki.leagueoflegends.com/en-us/Darius)、法师 [325](https://wiki.leagueoflegends.com/en-us/Soraka)、游侠及盗贼 [345](https://wiki.leagueoflegends.com/en-us/Akali)、圣武士 [335](https://wiki.leagueoflegends.com/en-us/Leona)。疾风斩和减速效果仍按原规则生效，水元素单独使用原参数。

本地四套男女动作和装备缓存齐全时，构建会运行 [实战动作测试](apps/game/encounter/tests/motion.gd)。详情见 `.local/motion-tests.log`。

职业树默认 5 级圣武士为 98 HP（含健壮 +10）、AC 19、命中 +8、普攻 1d8+3。力量影响进攻，正魅力调整值提高三项豁免。

| 默认键 | 技能 | 效果 |
|---|---|---|
| Q | 圣疗 | 接触自己或受伤友军，治疗 2d8 + 力量调整值 + 4。冷却 10 秒 |
| W | 炽锋突进 | 冲向目标，4 秒内下次近战命中附加 1d6 火焰。冷却 8 秒 |
| E | 至圣斩 | 近战攻击命中后额外造成 2d8 神圣伤害。冷却 6 秒 |
| R | 辟邪斩 | 用 Leona/Spell4 标记一名敌人，标记持续到目标或施术者倒下、改标或本局结束。冷却 12 秒 |

参考 [Pathfinder 的 Smite Evil](https://www.d20pfsrd.com/classes/core-classes/paladin/) 的单目标攻击和伤害加成。Demo 没有阵营善恶判定，辟邪斩可用于任意敌人。只有施术者本人对标记目标的普攻与至圣斩获得额外力量调整值的命中加成和固定 4 点伤害。默认命中从 +8 变为 +11。选中圣武士时有金色目标提示，空闲时优先攻击标记目标，手动指令优先。战术栏可以输入 `paladin | cast smite enemy.1 | cast divine enemy.1`。

本机角色资源在 `.local/motion`。需准备 warrior.scn、四套男女动作库、equipment 下的装备、脸型和男性体型缓存。缺失时保留原模型回退。使用有图形设备的 Godot 在应用目录下运行 `--script res://encounter/tests/portraits.gd` 可更新本地预设头像。头像不随每件装备实时变化。普通启动无需 BG3 本体。

## 战术聊天

在 NvN 战场按 Enter 或点左下角“战术指令”，输入一行后按 Enter 发送。↑ / ↓ 调出历史，Esc 取消。输入 `help` 或 `help sql` 查看示例。完整语法见 [战术命令行](战术命令行.md)。

```text
SELECT id FROM allies WHERE role='warrior' ORDER BY hp LIMIT 1
move -120 160 | cast w | attack enemy.2
mage | cast q enemy.mage | cast e enemy.lowest_hp
all | queue
```

上面四行按默认配装依次选中血量最低的战士、安排战士的三个动作、给法师安排两个技能、查看全队计划。SQL 使用 Windows 自带的 SQLite，只查询当前存活单位的内存快照。输入 `+ attack enemy.2` 可追加命令，`clear` 清除后续步骤，`stop` 立即停止。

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

- [teams.gd](apps/game/encounter/teams.gd) 维护选人表、头像与模型对应关系、属性换算和存档校验。[draft.gd](apps/game/encounter/draft.gd) 负责编辑与预览。[nvn.gd](apps/game/encounter/nvn.gd) 将两队配置复制到独立战斗场景。原有备用模型和技能图标由 [资源清单脚本](tools/encounter-pack.mjs) 生成。
- 主工程取自 godot_warcraft3 的 18b7a701 游戏应用快照，含已展开的 packages、运行插件和 rts_kernel_cs 源码。直接维护 apps/game 内的源文件。上游的多应用同步脚本不适用于此目录。授权文件见 LICENSE、licenses/ 与 external/rts_kernel/LICENSE。
- 遭遇战使用主工程的模型编译、缓存、队色、坐标体系和 Godot 项目。独立的 [battle.gd](apps/game/encounter/battle.gd) 继承 GodotD20 的 60 Hz 模拟、平地避让、施法、AI 和胜负规则。此模式没有加载基地、采集、建筑判负、地图寻路或第二套伤害系统。
- [balance.gd](apps/game/encounter/balance.gd) 集中保存角色、技能和时间参数，按开头枚举排列。修改后重新启动。以下仅适用于经典 3v3。范围检定逐目标投 D20，加值达到 AC 即命中。冰风暴按一次范围攻击计算，未中半伤。飞锤和雷霆一击只在命中后触发控制。改动默认平衡时也要核对测试中固定的预期值。
- [skin.gd](apps/game/encounter/skin.gd) 定义模型、图标、动画与缩放。默认索引在 .local/encounter/index.json。可复制该索引，用 RTSDND_ART_INDEX 指向新索引的绝对路径，文件值相对于新索引目录或使用 res:// 路径。模型可用 Godot 场景，包含 MeshInstance3D 和 AnimationPlayer。自制模型可将 wc3_team_colors 设为 false，保留脚下阵营圈。用 [actor.gd](apps/game/encounter/actor.gd) 适配动作，出手时刻由战斗模拟决定。草地和泥地使用 8×4 图集，布局变化时修改 ground.gdshader。
- 本机游戏资源、生成包和 DLL 均留在本地。普通启动无需运行 Node 或访问魔兽安装目录。当前原型依赖本地资源包或自备替换包。

## 构建与测试

构建脚本还会运行 [战术聊天与 SQL 测试](apps/game/encounter/tests/tactics.gd)，日志为 .local/tactics-tests.log。更新到这个版本后需要重新构建 .NET，以加载 [UnitQuery.cs](apps/game/encounter/UnitQuery.cs)。

本机已经生成资源。在此目录运行 PowerShell 脚本 `./Build-Encounter.ps1 -SkipArt` 可复用本地包，构建 .NET、导入 Godot 并运行 [经典模式测试](apps/game/encounter/tests/check.gd) 和 [NvN 测试](apps/game/encounter/tests/nvn.gd)。对应日志为 .local/tests.log 和 .local/nvn-tests.log。前者包含 60 局对战，后者检查选人、存档、重击抗性、各分支技能、暂停、战场操作以及 8 种规模共 48 局自动对战。仅有旧版 3v3 资源包时要先重新生成美术。

重新生成美术时运行 `./Build-Encounter.ps1`。用 -Godot 指定 4.7.2 .NET 控制台程序，-GameDir 指定本地 1.30.4 CASC 安装目录，-CascDll 指定 x64 CascLib.dll。本机工具目录已有该库。首次准备还需 .NET SDK、Node.js、npm 锁定依赖与 Godot 的离线 NuGet 包。资源生成由 tools/encounter-pack.mjs 调用上游转换器与 Godot 编译 worker。仅提供当前 Windows 开发环境的启动与验证流程。

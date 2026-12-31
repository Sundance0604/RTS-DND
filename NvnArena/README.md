# NvN Arena 开发工程

双击 [Play-Arena.cmd](Play-Arena.cmd) 进入配队。它用本机 UE 5.8 的游戏模式运行 [NvnArena.uproject](NvnArena.uproject)。要编辑场景、材质或特效，直接打开这个工程。开发和试玩都不需要打包。

## 修改与运行

- 战斗规则和模拟在 [Source/NvnArena](Source/NvnArena)，动作插件在 [Plugins/NvNMotion](Plugins/NvNMotion)。改 C++ 前先退出运行中的工程，保存后双击启动脚本。新增、删除或重命名源文件后可显式执行 `-Build` 让 UE 检查构建依赖。
- [Content/GameData](Content/GameData) 保存职业数值、换装、技能动作、配队界面数据和图片。修改 JSON 或图片后重新启动即可。界面目录下的 `cache` 也是游戏素材，请一并保留。
- 常用阵容位于 `Saved\Teams\NvN.roster`。测试使用单独的 `Saved\Tests\I1.roster`。备份时保留常用阵容和全部 Content。
- Git 只收录 Content 下的战斗规则 `nvn_rules.json`、界面与装备配置 `nvn_mock.json` 和技能动作映射 `skill_cues.json`。从 Git 克隆后，启动前需从本地素材备份补齐地图、UE 资产、`GameData/Interface/` 图片和含骨骼数据的 `GameData/wardrobe_F.json`、`GameData/wardrobe_M.json`。保留 Git 中的三份配置。
- 整个工程可以复制到其他路径。保留 Config、Content、Plugins、Source、项目文件和启动脚本。开发机需安装 UE 5.8、Visual Studio 的 C++ 工具链及 Windows SDK。引擎安装目录不同可设置 `UE_ROOT`，或传入 `-UE`。

在本目录打开 PowerShell 即可使用以下命令。

```powershell
.\Play-Arena.cmd -BuildOnly
.\Play-Arena.cmd -Quick
.\Play-Arena.cmd -Check
.\Play-Arena.cmd -Check -NoFX
```

依次用于仅编译编辑器模块、用已存阵容直接进入战场、离屏回归、禁用粒子复测。两次回归结果写到 `Saved\Tests\commands-events.txt` 和 `Saved\Tests\nofx-events.txt`，同版本两份记录应完全一致。启动日志在 `Saved\Logs`。

## 登陆滩行军原型

双击仓库根目录的[启动北境远征.cmd](../启动北境远征.cmd)，也可以运行 `.\Play-NvN.cmd -Expedition`。双击原有的 `Play-NvN.cmd` 仍进入竞技场配队。启动远征默认在登陆滩创建一支新队，含 3 级战士、圣武士、游侠和法师各一人。要继续之前的行军，选定档位后按 F9。新开局不会自动覆盖旧档或竞技场阵容。

- 按 H 或点击右上角的“操作指引”展开或收起快捷键。界面优先使用 Windows 宋体，没有宋体时使用引擎中文字体。
- 左键点人、点下方职业卡或拖框选择。Shift 加选，F1～F4 切人，Tab 全选。右键地面改令，X 停止，空格暂停。暂停时仍可下令。
- 中键拖动镜头，滚轮缩放，Q、E 旋转，F 或 Home 跟随选中成员。切出窗口时暂停，回来按空格继续。世界时钟从第 1 天 08:00 起算，每秒推进 60 步，正常速度下 15 分钟为游戏一天。暂停、失焦和退出期间不推进。
- **F5 保存、F6 循环选择 1～3 号档位、F9 读取所选档位**。行军途中或暂停时都可保存。读取会替换当前未保存的进度，恢复原来的战役和队员 ID、构筑、装备、位置、朝向、队员选择、行军路线、命令、时间和暂停状态。退出前请手动保存并确认提示。
- 玩家存档在 `Saved/Worlds/Northwatch/`。同一档位的 `.a` 和 `.b` 轮流写入，备份时请一起保留。读取时优先使用最近的有效记录，两份都不可用时保留当前游戏。首版支持当前登陆区和四个固定构筑。
- 本轮范围为 UE 坐标 X 165～385 米、Y −25～195 米。出生点约为 (362, 62)，营地候选点约为 (290, 50)。地面使用 1 米网格、坡度与海拔检查和树干、岩石的简化阻挡。路径搜索有节点上限，复杂地形可能需要分段下令。营地还没有可交互建筑。
- 从仓库根目录执行 `.\Play-NvN.cmd -Check -Expedition` 复测。先连续走到营地，再启动新进程从途中记录续行，对照每人的抵达步号。测试只写 `Saved/Tests/Worlds/S1/` 下的远征档位，含故意损坏的测试数据。日志位于 `Saved/Logs/island-check.log` 和 `Saved/Logs/island-resume.log`，截图在 `Saved/Tests/S1-*.png`。

本地雪岛素材与主工程其余美术同样不纳入 Git。首次准备可在本目录执行 [Import-Island.ps1](Import-Island.ps1)，默认读取相邻的 IslandLab/Content，也可传入 `-Source` 指定同版本目录。脚本检查同名冲突，复制并校验缺失文件，然后调用 UE 编辑器命令导出运行用地形。五个编辑器笔刷和原地形对象的导入副本保留在 `Saved/IslandEditor`，地形渲染与碰撞仍使用原有的 64 个代理。只在 IslandLab 中继续雕刻地形。运行与编译只用主工程自己的素材。

队员会绕过停下的队友，在交叉路段和窄口依次通行。遇阻时会尝试绕行，连续受阻 180 个移动检查步后会停止并提示重新下令。新版远征档保存等待进度，读取旧版档时从零开始计等待步数。

室外行军单独使用 [S1.2 专项验收](MarchAudit.md)，覆盖实岛往返、交叉避让、单格窄口、临时封路与持续封路，保留逐步轨迹。

## S0 性能基准

首次测量与优化前后的逐轮对照见 [S0 报告](S0.md)。

在本目录依次执行以下命令。结果会覆盖同名测试输出，需要留作对照时先复制到另一目录。

```powershell
.\Play-Arena.cmd -Benchmark
.\Play-Arena.cmd -Benchmark -NoFX
.\Measure-S0.ps1 | Format-List
```

每个进程使用 1920×1080 离屏渲染，保持项目画质，关闭垂直同步。默认 3v3、8v8 各连续跑三次，每轮固定种子 42、双边自动决策、360 个 60 Hz 模拟步，镜头固定。首轮含首次装配与技能首用，后两轮复用进程。两种模式都不读取或写入玩家阵容。

`Saved/Tests/S0-{fx,nofx}.csv` 逐帧记录。帧间隔按相邻游戏逻辑开始时刻计算，每轮第一帧没有前值，汇总排除第一帧。Enter 包含重建角色，单列于帧间隔之外。first_cast 标在施法执行帧，其耗时体现在下一行的 wall_ms。tick_ms 覆盖竞技场更新，包含规则、事件与表现同步，不含 Slate 绘制和引擎其余工作。GPU 时间和绘制调用取最近可用的 RHI 结果，可能滞后。进程工作集和 DXGI 本地显存每 60 帧采一次，单位 MiB，零值需核查设备是否支持。foreground 记录应用焦点，离屏进程通常为 0。

汇总脚本先比对两份 `S0-*-events.txt` 的事件序列，再按轮次计算帧耗时分位数、长帧与资源峰值。单步规则 CPU P95 见 `Saved/Logs/S0-*.log` 的 `rules_p95`。启动、首用、同进程复跑和完整战役的结果应分开解读。

## 试一局

从配队页进入战场后默认暂停，先下令再按空格开战。左击头像或按 F1–F8 选人，右击地面移动、右击敌人攻击。Q、W、E、R 施放职业技能，法师按 F 展开法术矩阵。空格暂停或恢复，L 查看战报，B 返回配队。滚轮缩放，中键拖动镜头，Home 复位。

本工程只保留现行职业配技，启动时关闭声音。左侧头像使用工程内按形象编号匹配的 16 张固定图片。角色换装会更新预览和战场模型，头像不会随换装重新生成。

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

## 试一局

从配队页进入战场后默认暂停，先下令再按空格开战。左击头像或按 F1–F8 选人，右击地面移动、右击敌人攻击。Q、W、E、R 施放职业技能，法师按 F 展开法术矩阵。空格暂停或恢复，L 查看战报，B 返回配队。滚轮缩放，中键拖动镜头，Home 复位。

本工程只保留现行职业配技，启动时关闭声音。左侧头像使用工程内按形象编号匹配的 16 张固定图片。角色换装会更新预览和战场模型，头像不会随换装重新生成。

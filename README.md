# RTS-DND

在 Godot 中进行可暂停的 D20 小队战斗。用 [Play-NvN.cmd](Play-NvN.cmd) 选人、配置职业与技能，再进入战场。每队可选 1～8 人，默认 3 对 3。

## 从哪里开始

| 要做的事 | 入口 |
|---|---|
| 启动、操作、构建与测试 | [主工程说明](godot_warcraft3/README.md) · [Godot 项目](godot_warcraft3/apps/game/project.godot) |
| 查看当前职业与战斗规则 | [四职业实装表](docs/gameplay/NvN四职业与伤害规则.md) · [战术指令](docs/gameplay/战术命令行.md) |
| 继续设计职业 | [职业树 v3 修订稿](docs/design/NvN六级职业树_v3.md) · [通用专长](docs/design/NvN全职业通用专长表.md) |
| 查找设计、研究和旧版资料 | [文档索引](docs/README.md) · [历史原型](archive/prototypes/) |
| 交办任务和验收 | [Agent 分工](AGENTS.md) · [PAK 工具与交付说明](pak-get/TOOLS.md) |

## 在 Windows 上运行

- 已有本地资源和构建产物时，双击根目录的 **Play-NvN.cmd**。如 Godot 安装在其他位置，设置 `GODOT_EXE` 指向 Godot 4.7.2 .NET 可执行文件。
- 首次克隆需要 .NET SDK、Godot .NET、项目所需的自备资源和本地工具。Git 仓库不包含游戏安装包、提取物、角色缓存或第三方 DLL。参照[构建说明](godot_warcraft3/README.md#构建与测试)准备基础资源。动作和展示资源按需配置。
- 如果已备好 `godot_warcraft3/.local/encounter/`，可在仓库根目录执行以下命令重新构建并跑回归。

```powershell
pwsh -File ./godot_warcraft3/Build-Encounter.ps1 -SkipArt
```

## 开发目录

- [encounter/](godot_warcraft3/apps/game/encounter/) 包含配队、战斗模拟、战术指令、场景展示和回归测试。[motion/](godot_warcraft3/apps/game/motion/) 和 [studio/](godot_warcraft3/apps/game/studio/) 负责角色动作、装配和预览。
- [tools/equipment/](godot_warcraft3/tools/equipment/) 负责装备导入与材质检查。[tools/stage/](godot_warcraft3/tools/stage/) 读取交付的松散文件并处理展示场景。
- [launchers/](launchers/) 集中存放辅助入口。`Play-Motion.cmd` 可预览动作，`Play-Armor.cmd`、`Play-Body.cmd`、`Play-Faces.cmd` 和 `Play-Warrior.cmd` 分别预览装备、体型、面部和角色。用 `Play-Showcase.cmd` 加载本地展示素材。`Play-War3Godot.cmd` 依赖本机研究副本。
- `launchers/Import-Equipment.cmd` 更新预览缓存，`Audit-Materials.cmd` 输出审计报告，`Pack-Showcase.cmd` 只打包自行放入收件夹的 GLB。
- [pak-get/](pak-get/) 是 DeepSeek Harness 的提取工作区。源码随 Git 管理，`extracted/`、`manifests/`、实验副本及备份保留在本地。主工程只读交付目录。

项目许可证见 [LICENSE](LICENSE)，主工程与第三方组件的许可见 [主工程 LICENSE](godot_warcraft3/LICENSE)、[licenses/](godot_warcraft3/licenses/) 和 [rts_kernel](godot_warcraft3/external/rts_kernel/LICENSE)。

# 协作与验收

## 分工

| 任务 | 默认负责人 | 交付 |
|---|---|---|
| PAK 定位、提取、补齐清单和核对大小 | DeepSeek Harness | 在 `pak-get/` 工作，按[交付说明](pak-get/TOOLS.md)提供相对路径、数量、验证结果与缺口 |
| 资料归类、表格整理、链接检查、复现问题、运行已有测试 | 基础 agent | 限定目录和输入，交回改动文件、执行命令、结果与未解决项 |
| 规则与存档、核心模拟、跨模块接入、性能、复杂故障、合并验收 | Codex 等高级 agent | 确认接口与影响范围，补回归，复核变更再合入主工程 |

用户明确指定的分工优先。任务开始前查看 `git status -sb`，保留已有工作。多人并行时按文件划分写入范围。遇到超出约定的改动，在交接说明中列出，避免直接改写另一方的代码。

## 项目约定

- 唯一主工程是 `godot_warcraft3/apps/game/`。从 `encounter/nvn.tscn` 进入，3 对 3 使用 NvN 的人数选项。保留旧存档、角色和技能编号的兼容性。
- 职业设计依据为[带 edit 批注的修订稿](docs/design/NvN六级职业树_v3.md)。已实现范围见[实装表](docs/gameplay/NvN四职业与伤害规则.md)、`career_rules.gd` 和 `tests/nvn.gd`。草稿里还有未实现的职业。旧文档和 `archive/prototypes/` 用于查证历史。
- 提取和导入分开。提取侧保留包内层次及来源，输出到 `pak-get/extracted/` 和 `pak-get/manifests/`。Godot 侧从交付目录读取，转换缓存放在 `godot_warcraft3/.local/`。先在实验副本中验证的改动，交接时列出与主工程的差异。
- 仓库只提交项目代码、说明和必要配置。不要强制添加本机游戏素材、缓存、日志、ACL 备份、凭据或完整工程副本。新工具若被忽略，用 `git check-ignore -v 路径` 检查并仅为需要的源码开放规则。

## 交接模板

```text
目标与验收条件
可写目录 / 只读输入
修改文件或产物路径
验证命令 / 通过数量 / 失败项
遗留问题与下一步接入点
```

文档改动核对相对链接。主工程变更使用 `pwsh -File ./godot_warcraft3/Build-Encounter.ps1 -SkipArt`，需要已有本地资源。涉及展示场景时，另跑 `encounter/tests/showcase.gd` 和 `encounter/tests/source_stage.gd`。记录缺失依赖和未运行项。提交前检查 `git diff --cached --stat`，按任务范围暂存。

# PAK 提取与交接

在 `pak-get/` 运行以下命令。此目录保留给 DeepSeek Harness。本机 `README.md` 记录具体批次、来源、预览图与检查报告，随提取工作更新。Git 只维护工具源码、选定的实验脚本与本说明。

## 输入与输出

| 路径 | 用途 |
|---|---|
| [tools/bg3pak/](tools/bg3pak/) | C# 命令行工具，列出包内容、验证计划、提取和读取记录 |
| [tools/build-manifests.py](tools/build-manifests.py) | 使用本地护甲表、`../.research/BG3-audit/three/`、模组目录清单生成计划，游戏 Data 可用 `BG3_DATA` 指定 |
| `manifests/` | 本地计划、验证报告和交接索引。补充批次放入独立子目录 |
| `extracted/` | 按分类和原始包内路径存放文件。保留 `Public/`、`Generated/` 层次，分卷通过主包读取 |
| [tools/stage-gap/](tools/stage-gap/) | 额外材质依赖分析，输入为本地导出的表和主工程材质需求清单 |
| [LOLBIND/ashe/scripts/](LOLBIND/ashe/scripts/) | 实验副本的绑定、预览、诊断脚本。配套 Python 工具在 [tools/ashe/](tools/ashe/)，按需安装 NumPy 和 Pillow。预览依赖本地 `godot_warcraft3-copy/` |

## 常用检查

命令行工具使用 .NET 8 x64。需自行准备 `BG3-Multitool/0.13.4-local/` 中的 LSLib、OpenTK 及其依赖和 `tools/native/ijwhost.dll`。解码器的版权信息见 [BitKnit.cs](tools/bg3pak/BitKnit.cs) 与 [pybg3 许可证](../godot_warcraft3/tools/stage/LICENSE-pybg3.txt)。

```powershell
dotnet build ./tools/bg3pak/Bg3Pak.csproj -c Release
$tool = './tools/bg3pak/bin/Release/net8.0/Bg3Pak.dll'
dotnet $tool validate ./manifests/all-plan.csv ./manifests/validation.csv
```

按任务范围确认计划和报告后，使用 `extract-plan` 指定计划、输出目录和报告。主批次运行 [summarize.py](tools/summarize.py) 汇总结果。补充批次单独交付清单，避免覆盖主批次。以下命令仅检查本地文件，使用 Python 3 标准库，无需访问游戏包。

```powershell
python ./tools/verify-manifests.py ./manifests/extracted-files.csv ./manifests/stage-gap/extracted-stage-files.csv
```

可只传本次索引。每行提供相对于 `pak-get/` 的 `extracted_path` 以及 `size_bytes` 或 `expected_size`，有 `sha256` 时一并验证。空清单、缺失、大小或哈希不符都会返回非零。索引核对范围限于所列文件，另需核对计划数量和未命中项。

交付时附上来源包、包内路径、实际文件数、失败项及清单位置。素材是否能解析、绑定和显示，交由主工程侧通过[场景工具](../godot_warcraft3/tools/stage/)和[场景测试](../godot_warcraft3/apps/game/encounter/tests/source_stage.gd)核对。

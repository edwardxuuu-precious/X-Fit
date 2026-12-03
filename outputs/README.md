# 正式交付与历史报告

本目录存放正式规划、训练计划/复盘、Notes 导入记录、阶段测试摘要与存储清理台账。最新需求与交付状态统一从[需求总索引](../docs/requirements/INDEX.md)、[工具速查](../scripts/README.md)与[当前事实索引](../docs/operations/事实与内容索引.md)进入；单次设备交付以对应需求档案与回执为准。

| 常用目录 | 内容与边界 |
|---|---|
| [planning/](planning/) | 正式任务树与规划，不等同于已实施功能 |
| [training-plan/](training-plan/)、[training-review/](training-review/) | 确认方案、候选与训练复盘；以各文件状态区分 |
| [notes-import/](notes-import/) | 导入来源与核对材料，被工具或测试读取的文件不可删 |
| [exercise-catalog/](exercise-catalog/)、[exercise-artwork-confirmation/](exercise-artwork-confirmation/)、[exercise-review/](exercise-review/) | 动作与插图的确认及审核记录 |
| [simulator-real-data/](simulator-real-data/) | 手机快照到模拟器的单向对齐记录，不代表实时同步 |
| [stage-validation/](stage-validation/)、[test-results/](test-results/) | 阶段测试摘要，原失败、跳过与未知继续保留 |
| [design/](design/) | previews、iterations、prototypes 三类设计产出；[说明](design/README.md) |
| [storage-retirement/](storage-retirement/) | 精确清理台账（含最新 [2026-12-03 清理结果](storage-retirement/20261203-project-cleanup.json)）、原生测试摘要和清理脚本 |
| [refactoring/](refactoring/) | 11/10 结构迁移、等价比较与本地验证摘要 |
| [archive/2026-08/](archive/2026-08/) | 五份早期报告，正文保持，仅作历史参考 |

2026-12-03 与 2026-11-10 清理的精确目标和结果分别维护在 [20261203-project-cleanup.json](storage-retirement/20261203-project-cleanup.json) 与 [20261110-project-cleanup.json](storage-retirement/20261110-project-cleanup.json)。旧原包相邻的 `*.retired-*.json` 指向留存摘要或展开目录，不能据此恢复已退役原包。

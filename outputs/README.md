# 正式交付与历史报告

当前手机交付记录为 2026-11-09 的 [Build63 回执](../artifacts/exercise-detail-cards/20261109-174846/phone63-install/result.json)。对应界面范围见[动作详情卡片需求](../docs/requirements/2026-11-09/174846_exercise-detail-cards.md)。当前任务与验收边界仍以[事实索引](../docs/operations/事实与内容索引.md)和各需求文件为准。

| 常用目录 | 内容与边界 |
|---|---|
| [planning/](planning/) | 正式任务树与规划，不等同于已实施功能 |
| [training-plan/](training-plan/)、[training-review/](training-review/) | 确认方案、候选与训练复盘；以各文件状态区分 |
| [notes-import/](notes-import/) | 导入来源与核对材料，被工具或测试读取的文件保留 |
| [exercise-catalog/](exercise-catalog/)、[exercise-artwork-confirmation/](exercise-artwork-confirmation/) | 动作与插图的确认记录 |
| [simulator-real-data/](simulator-real-data/) | 手机快照到模拟器的单向对齐记录，不代表实时同步 |
| [stage-validation/](stage-validation/)、[test-results/](test-results/) | 阶段测试摘要，原失败、跳过与未知继续保留 |
| [design/](design/) | previews、iterations、prototypes 三类设计产出，归并前209文件；[说明](design/README.md) |
| [storage-retirement/](storage-retirement/) | 精确清理结果、原生测试摘要和核对脚本 |
| [refactoring/](refactoring/) | 当前结构迁移、等价比较、本地验证与手机测试程序清理记录 |
| [archive/2026-08/](archive/2026-08/) | 五份早期报告，正文保持，仅作历史参考 |

11/10 清理的精确目标和结果只维护在[唯一清理结果](storage-retirement/20261110-project-cleanup.json)。旧原包相邻的 `*.retired-20261110.json` 指向留存记录，不能据此恢复原包或重放原始录像。

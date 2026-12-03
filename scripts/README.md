# X-Fit / PeakEra 脚本与工具速查

本目录存放项目的本地编排、验证、手机只读同步与数据审计工具。所有涉及手机或真机的脚本均遵循只读默认或显式开关门禁，不会隐式修改手机 SQLite 或自动提交 Git。

## 1. 训练编排、备注提取与手机受控同步（高频）

| 脚本 | 用途 | 常用调用示例 |
|---|---|---|
| [`xfit-read-workout-notes.py`](xfit-read-workout-notes.py) | 只读提取手机库或备份 JSON 中的动作备注（`performanceNotes`）与整课备注（`session.notes`），自动过滤系统导入文本 | `python3 scripts/xfit-read-workout-notes.py --latest-local --format markdown` |
| [`xfit-validate-coach-plan.py`](xfit-validate-coach-plan.py) | 按 `docs/training/用户训练偏好.md` 校验候选 `review.json` 的动作数、组数、交替块时间线（≤90 分钟）与备注处置闭环 | `python3 scripts/xfit-validate-coach-plan.py <review.json> --notes-context <notes.json>` |
| [`xfit-meal-exchange.py`](xfit-meal-exchange.py) | Mac ↔ iPhone 受控交换入口（单日/整周计划预览、写入、回读、Notes 补录、餐食周导出与评估回写）；绑定 SHA-256 确认 | `python3 scripts/xfit-meal-exchange.py daily-training-preview --device <UDID> --payload <pkt.json> --approved-sha256 <sha> --output <new-dir>` |
| [`xfit-refresh-simulator-from-phone.py`](xfit-refresh-simulator-from-phone.py) | 将手机真实数据单向刷新到主预览模拟器（先备份模拟器、逐字段校验 25 表与原图、保持云同步关闭、手机只读） | `python3 scripts/xfit-refresh-simulator-from-phone.py`（默认保留最新 2 份快照＋单测固定快照；`--no-prune` 可全保留） |
| [`xfit-training-archive.py`](xfit-training-archive.py) | 训练档案与本地归档辅助工具 | `python3 scripts/xfit-training-archive.py --help` |

## 2. 需求管理、阶段验证与质量检查（高频）

| 脚本 | 用途 | 常用调用示例 |
|---|---|---|
| [`xfit-new-requirement.sh`](xfit-new-requirement.sh) | 在用户明确确认后，于 `docs/requirements/YYYY-MM-DD/` 按模板建档 | `XFIT_CONFIRMED=1 XFIT_CONFIRMATION_NOTE="<确认摘要>" scripts/xfit-new-requirement.sh "需求标题"` |
| [`xfit-generate-requirements-index.py`](xfit-generate-requirements-index.py) | 扫描 `docs/requirements/` 自动生成最新按日期与状态汇总的 `docs/requirements/INDEX.md` | `python3 scripts/xfit-generate-requirements-index.py` |
| [`xfit-stage-validation.sh`](xfit-stage-validation.sh) | 阶段固化统一分层测试入口（`non-device` / `device` / `all` / `dry-run`）；默认退出时自动清理 `/tmp` 临时 DerivedData | `scripts/xfit-stage-validation.sh non-device` |
| [`xfit-audit-store.py`](xfit-audit-store.py) | 只读审计 SwiftData/SQLite `default.store` 25 表 WAL 完整性、核心计数与原图哈希，支持安装前后守恒比对 | `python3 scripts/xfit-audit-store.py audit <store-dir> <out-dir>` |
| [`xfit-check-ui-components.py`](xfit-check-ui-components.py) | 检查 UI 组件一致性与规范边界 | `python3 scripts/xfit-check-ui-components.py` |
| [`xfit-verify-exercise-techniques.py`](xfit-verify-exercise-techniques.py) | 核对个人库与扩展库动作教学说明覆盖和精确身份 | `python3 scripts/xfit-verify-exercise-techniques.py <personal-snapshot.json>` |
| [`xfit-build-external-catalog.py`](xfit-build-external-catalog.py) | 从 `data/external-exercises/` 重建外部动作目录资源 | `python3 scripts/xfit-build-external-catalog.py --help` |
| [`xfit-project-loop.py`](xfit-project-loop.py) | 读取旧项目循环周期账本状态（只读） | `python3 scripts/xfit-project-loop.py status --cycle docs/operations/cycle-20260927.json` |

## 3. 历史冻结工具（Notion 独立通道与协调，默认不启用）

以下脚本保留用于历史验证与可追溯性，不主动调用、不配置新凭证：
- `xfit-notion-access.py`、`xfit-notion-live-workspace.py`、`xfit-notion-workspace.py`
- `notion-coordinate.mjs`、`notion-coordination-validate.mjs`、`notion-coordination/`

## 4. 自动化测试入口

- **Python 主测试套件（由 `xfit-stage-validation.sh` N03B 自动运行）**：
  ```bash
  python3 -m unittest discover -s scripts/tests -v
  ```
- **历史循环与 Notion 协调合同测试（根目录 `tests/`）**：
  ```bash
  python3 -m unittest discover -s tests -v
  ```

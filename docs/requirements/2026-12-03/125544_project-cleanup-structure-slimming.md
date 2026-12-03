# 需求：项目目录整理、脚本防复发与全量系统空间减负（T1+T2+T3）

- 需求 ID：`REQ-20261203-125544`
- 创建时间：`2026-12-03 12:55:44 +0800`
- 最后更新：`2026-12-03 13:24:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 12:55:05 +0800`（追认 3A+3B+3C 收尾于 `2026-12-03 13:19:14 +0800`）
- 用户确认摘要：`用户于2026-12-03 12:55明确回复「T1，2，3全部推进」，并于13:19进一步明确确认3A+3B+3C收尾（删除已由Build 108完全覆盖的旧worktree /private/tmp/xfit-plan-first-defaults-20261201、修复RegressionFixTests.swift:1817绝对路径硬编码、拆分3个干净commit且不push、将仓库从iCloud同步的~/Documents移至~/Developer/Fitness-App）。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261110-112544`（[112544_project-structure-cleanup.md](../2026-11-10/112544_project-structure-cleanup.md)，11/10 Swift 源码目录迁移与前期清理）
  - `REQ-20261203-103337`（[103337_stage-validation-audit-and-d05-split.md](103337_stage-validation-audit-and-d05-split.md)，阶段验证脚本 25 表守恒与 D05 锁屏分诊）
- 目标版本/阶段：本机项目空间治理、文档与脚本调用入口优化及防复发机制；不修改 App Swift 代码或手机数据。

## 用户原始需求

> - `检查一下整体项目文件夹内的文件应该如何整理与清理，让结构更加干净清晰易读且好调用，然后尽量为系统空间减负`
> - `T1，2，3全部推进`

## 目标

1. **T1 零风险空间减负与 Git 修复**：清理 `/private/tmp/xfit*` 遗留构建缓存（保护活跃 worktree）、清理 `~/Library/Application Support/XFit/{ReleaseCandidates,DeviceBuilds,SimulatorBackups}`、瘦身 `artifacts/{stage-validation,simulator-real-data}`（保护单测固定快照与最新证据），修复 `.git` 带空格损坏冲突引用并清理过时 `refs/codex/*` 与不可达悬空对象（不重写提交历史）。
2. **T2 深度备份瘦身、重复归档退役与旧 Worktree 清理**：在保留 `legacy-documents/`、近一周全部快照及 11 月 4 个周里程碑快照的前提下瘦身 `DeviceBackups/`；按先例退役 `outputs/refactoring/20261110-project-structure/validation/*.xcresult.tar.gz` 与重复打包 `X-Fit动作库与原图-2026-11-18.zip` 并留存 `*.retired-20261203.json` 指针；解锁清理 2 个 11/02 旧玻璃风格 worktree 与 8 个空目录。
3. **T3 结构易读易调用与防复发机制**：更新 `README.md`、`outputs/README.md`、`docs/operations/{事实与内容索引,本地存储与历史测试载荷}.md`；新增 `scripts/README.md` 与自动化需求总索引脚本 `scripts/xfit-generate-requirements-index.py`（生成 `docs/requirements/INDEX.md`）；收拢未引用 `.audit/` 历史草稿至 `.audit/archive/` 并纳入 `.gitignore`；在 `scripts/xfit-stage-validation.sh` 与 `scripts/xfit-refresh-simulator-from-phone.py` 内置防膨胀清理开关与单测保护红线，补齐单元测试。

## 非目标与边界

- 不重构 `FitnessApp/` Swift 源码目录，不修改任何 App 产品逻辑或手机真实数据。
- 不删除任何历史需求正文、单测硬编码 fixture（`20261201-114203`、`20260902-*`、`notes-import/{20260831,20260909,20260914}`、`2026-11-16-remaining-r3`）、有 412 处文档引用的 `outputs/stage-validation/` 与 `outputs/test-results/` 摘要，以及存在 11 处未合并差异的 `/private/tmp/xfit-plan-first-defaults-20261201`。
- 不重写任何 Git 分支/标签提交历史，不执行 `git commit`、`git push` 或真机安装。

## 当前事实

- 清理前实测总占用 **`26.81 GB`**（`/private/tmp/xfit*` `14.57 GB` / 121 项、`DeviceBackups` `5.57 GB`、`ReleaseCandidates+SimulatorBackups+DeviceBuilds` `2.78 GB`、项目目录 `3.70 GB`［含 `artifacts` `1.92 GB`、`.git` `1.46 GB`、`outputs` `299 MB`］、`~/.codex/worktrees/xfit-*` `199 MB`）。
- `.git` 1.46 GB 打包对象中 `1146 MB` 为不可达悬空 blob，且存在 4 处带 ` 2` 的损坏冲突引用。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | T1 + T2 释放大量无效缓存与历史冗余，全部保护红线路径完好，逐路径台账写入 `outputs/storage-retirement/20261203-project-cleanup.json` | P0 | STATIC / PYTHON | 总占用显著下降，全部保护路径 `exists=true`，3 份 `*.retired-20261203.json` 完整 |
| AC-02 | `.git` 损坏冲突引用清除、无 `warning: ignoring ref with broken name`，`git fsck --no-dangling` 与 `git diff --check` 通过，主分支历史未改写 | P0 | STATIC | `git fsck --no-dangling` 与 `git diff --check` 退出码 0，0 警告 |
| AC-03 | `scripts/README.md`、`docs/requirements/INDEX.md`、更新后的入口文档、`.audit/archive/` 收拢及 `xfit-stage-validation.sh` / `xfit-refresh-simulator-from-phone.py` 防复发机制均通过全部 Python 单测 | P0 | PYTHON | `scripts/tests` 97/97 OK，`tests/` 9/9 OK，`xfit-read-workout-notes.py --latest-local` 正常读取 `20261203-124218` |
| AC-04 | 全部依赖硬编码 fixture 的 Swift 单元测试（`FatLossBackupTests`、`RegressionFixTests/testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy`、`ScheduleAndDataTests`）在独立测试模拟器 `iPhone 17 Test` 全绿 | P0 | UNIT | `** TEST SUCCEEDED **`，主预览模拟器 `iPhone 17` 未受污染 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 彻底清理 `/private/tmp/xfit*` vs 活跃 worktree `/private/tmp/xfit-plan-first-defaults-20261201` 含 11 处未合入改动 | 工作树数据安全 | 是否排除并保护含未合入改动的 worktree | 按零数据丢失红线自动排除保留该 worktree（仅 118 MB） | 已保护 |
| C-02 | 折叠移动 `outputs/stage-validation/` 与 `outputs/test-results/` vs `docs/requirements/` 中 412 处直接链接 | 文档链接完整性 | 移动目录会破坏 412 条历史需求证据链接，是否保留原位仅退役超大冗余二进制并建统一索引 | 保留原位零断链，改为退役重复大体积压缩包＋新增需求总索引与脚本速查 | 已保护 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01, AC-02 | `outputs/storage-retirement/20261203-cleanup-runner.py`、`outputs/storage-retirement/20261203-project-cleanup.json`、3 份 `*.retired-20261203.json` | `git fsck --no-dangling`、`git worktree list`、保护路径断言 | 已完成 |
| AC-03 | `scripts/README.md`、`scripts/xfit-generate-requirements-index.py`、`docs/requirements/INDEX.md`、`scripts/xfit-stage-validation.sh`、`scripts/xfit-refresh-simulator-from-phone.py`、`.gitignore`、`README.md`、`outputs/README.md`、`docs/operations/{事实与内容索引,本地存储与历史测试载荷}.md`、`.audit/archive/` | `scripts/tests/test_cleanup_guardrails.py`、`scripts/tests`（97 tests）、`tests/`（9 tests） | 已完成 |
| AC-04 | 硬编码 fixture 保护验证 | `xcodebuild test` 定向三套单测（`iPhone 17 Test`） | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 空间清理与保护断言 | 释放无效缓存并保护全部红线路径 | 总占用 **`26.81 GB → 1.17 GB`**（净释放 **`25.64 GB`**，清理 248 项，留 3 份退役指针）；全部 10 条保护路径 100% 完好 | PASS | `outputs/storage-retirement/20261203-project-cleanup.json` | 工作区由 `3.70 GB → 550 MB`；`.git` 由 `1.46 GB → 132 MB` |
| AC-02 / Git 完整性与静态检查 | 0 损坏引用警告、`git fsck` 与 `git diff --check` 通过 | `git fsck --no-dangling` 4103 对象全通过；`git worktree list` 0 警告；`git diff --check` 退出码 0 | PASS | 终端校验输出（`2026-12-03 13:01`） | 未改写任何提交历史 |
| AC-03 / Python 全量测试与工具冒烟 | `scripts/tests` 与 `tests/` 全绿、索引与备注读取通过 | `scripts/tests` **97/97 OK**（1.840s，含 3 项新增防复发单测，实测抓出并修复 `parse_requirement` 硬编码 `REQ_DIR` bug）；`tests/` **9/9 OK**；`xfit-read-workout-notes.py --latest-local` 正常读回 `20261203-124218` | PASS | 终端校验输出（`2026-12-03 13:02`） | 106/106 Python 测试全绿 |
| AC-04 / 独立测试模拟器 Swift 单元测试 | 三套依赖硬编码 fixture 的单测全通过 | **`Executed 158 tests, with 0 failures (0 unexpected) in 5.226 seconds`**（`** TEST SUCCEEDED **`），临时 DerivedData 已随 trap 自动清理；主预览模拟器 `iPhone 17` 未受污染 | PASS | 独立 `iPhone 17 Test`（`EBCB2217-DCC8-4432-9298-4E6A81366362`）`xcodebuild test` 输出（`2026-12-03 13:03:24`） | 覆盖 `FatLossBackupTests`、`RegressionFixTests/testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy`、`ScheduleAndDataTests` |
| AC-__ / 真机安装与手机数据写入 | 本轮不改 Swift 代码或操作手机，不适用 | 未执行（手机写入 0） | NOT_RUN | — | — |

## 已执行动作

- `2026-12-03 12:55`：建档 `REQ-20261203-125544` 并逐项复核 worktree 未合入差异、412 处文档链接与 6 处单测硬编码 fixture 红线。
- `2026-12-03 12:57–12:58`：通过 `outputs/storage-retirement/20261203-cleanup-runner.py` 完成 T1 + T2 全量减负与 Git 修复（`26.81 GB → 1.17 GB`，释放 `25.64 GB`）。
- `2026-12-03 12:58–13:02`：完成 T3（`scripts/README.md`、`xfit-generate-requirements-index.py`、`docs/requirements/INDEX.md`、`.audit/archive/` 收拢、`xfit-stage-validation.sh` 与 `xfit-refresh-simulator-from-phone.py` 防复发开关、4 份导航/存储文档更新及 `test_cleanup_guardrails.py` 单元测试），通过 `git fsck` 与 106/106 Python 测试。
- `2026-12-03 13:03–13:04`：在独立测试模拟器 `iPhone 17 Test` 通过全部 158 项硬编码 fixture 相关 Swift 单元测试（0 失败），临时 DerivedData 自动回收，重生成 `docs/requirements/INDEX.md` 并关闭测试模拟器保持环境干净。
- `2026-12-03 13:19–13:25`：按本人 3A+3B+3C 明确确认执行收尾：① 逐行证实 `/private/tmp/xfit-plan-first-defaults-20261201`（Build 104，118 MB）100% 已被主工作区 Build 108 覆盖后彻底删除该 worktree 与已合并分支 `feat/plan-first-workout-defaults-20261201`（`/private/tmp/xfit*` 归零）；② 将 `FitnessAppTests/RegressionFixTests.swift:1817` 绝对路径硬编码改为 `#filePath` 仓库相对路径，独立模拟器全量 `FitnessAppTests` **643 tests, 11 skipped, 0 failures** 通过；③ 拆分为 3 个干净 Git commit（不含 `outputs/` 108 MB 历史未跟踪产物，不 `git push`）；④ 将仓库从开启 iCloud 同步的 `~/Documents/ChatGPT/Fitness App` 移至 `/Users/edward/Developer/Fitness-App` 并在新路径完成校验。

## 结果与遗留项

- **当前结论**：`本地已验证`（T1/T2/T3 及 3A/3B/3C 收尾全部完成；未动手机真实数据、未 `git push`）。
- **迁移后操作提示**：仓库现位于 `/Users/edward/Developer/Fitness-App`（彻底脱离 iCloud 文稿同步）；`/Users/edward/Documents/Fitness App` 兼容软链已同步更新指向新路径，请在 Antigravity / Xcode 重新打开 `/Users/edward/Developer/Fitness-App`。

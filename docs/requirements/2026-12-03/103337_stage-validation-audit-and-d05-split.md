# 需求：阶段验证脚本全库25表守恒与D05锁屏分诊修复

- 需求 ID：`REQ-20261203-103337`
- 创建时间：`2026-12-03 10:33:37 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 10:32:42 +0800`（归档时间 `2026-12-03 10:33:37 +0800`）
- 用户确认摘要：`2026-12-03 用户回复「好的 修复并装机」，明确确认落地两项 xfit-stage-validation.sh 结构化修复（新增全库 25 表含 WAL 守恒脚本及负样本单测、拆分 D05 为安装/版本回读/启动并做锁屏分诊），待英文名定稿后使用修复版脚本覆盖安装到手机。`
- 状态：`真机待验收`
- 关联需求：[REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md)（Build 107 真机覆盖安装时暴露两项脚本结构性短板）
- 目标版本/阶段：本机脚本与单元测试落地验证；随后用于下一次已确认英文名的真机覆盖安装。

## 用户原始需求

> @[Quote] 这里呢，怎么修复
> @[Quote] 好的 修复并装机

## 目标

- 新增 `scripts/xfit-audit-store.py`，把 WAL 安全的全库 25+ 张 SwiftData 业务表完整性、全表计数、9 张核心表原始 `ZID` 守恒及餐食原图 SHA256 守恒统一收编进 `scripts/xfit-stage-validation.sh`（覆盖 `D02`、`D06B`、`D06C`、`D08B`、`D08C`）。
- 消除 SQLite `LIKE 'Z_%'` 通配符隐患：改用正则 `^Z[A-Z0-9]+$` 发现全部业务表，并增加硬门禁断言（业务表数量不得少于 25 张、9 张核心表齐全、缺失文件或空集必须失败）。
- 将 `scripts/xfit-stage-validation.sh` 中的 `D05`（及测试后恢复的 `D07C`）拆分为三步：`D05A` 覆盖安装、`D05B` 已装版本/显示名回读（锁屏也能执行）、`D05C` 尝试拉起并在失败时查询即时 `lockState`——若 `passcodeRequired == true` 则明确标为 `BLOCKED_ENV (Locked)` 且不阻断 `D06A–D06C` 数据守恒核对，其余真实启动错误仍记 `FAIL`。
- 新增 `scripts/tests/test_audit_store.py`，用正常 WAL 样本与 6 类注入退化负样本（空表/少于 25 表、缺核心表、非核心表少行、核心表换 ID、餐食图被改/删、缺失输入）和 `D05C` 锁屏/真崩溃分诊单测证明校验器确实能拦住错误。

## 非目标与边界

- 不修改 App Swift 业务代码、SwiftData 模型、Bundle ID、App Group 或手机数据。
- 不改变 `scripts/xfit-stage-validation.sh` 既有的禁止卸载/清容器规则、显式开关约束（`XFIT_ALLOW_DEVICE_INSTALL` / `XFIT_ALLOW_DEVICE_TESTS`）与 `GO` 判定边界（`BLOCKED_ENV` 仍不可标 `GO`）。
- 不自动执行 Git commit、tag 或 push。

## 当前事实

- `scripts/xfit-stage-validation.sh` 的 `audit_device_store` / `compare_device_counts` 仅检查 9 张硬编码核心表，直接打开主库文件，未覆盖其余 16 张业务表且缺少 WAL 复制保护。
- `scripts/xfit-stage-validation.sh` 的 `D05` 将 `install app && process launch && info apps` 串在一条 `&&` 命令中，4 分钟 Release 构建期间一旦手机锁屏导致 `launch` 返回 `Locked`，会跳过 `info apps` 回读并记为笼统 `FAIL`。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 全库 25 表 WAL 安全审计与防空集门禁 | P0 | PYTHON-UNIT | `xfit-audit-store.py` 正确读取未 checkpoint 的 WAL 新增行，正则识别全部 `>= 25` 张业务表；空表、少于 25 表、缺核心表、非核心表少行、核心表换 ID、餐食图改动/缺失均以非零码拒绝。 |
| AC-02 | `D05` 拆分与锁屏分诊 | P1 | STATIC / PYTHON-UNIT | `xfit-stage-validation.sh` 通过 `bash -n` 与 `dry-run`；`D05A` 安装、`D05B` 回读、`D05C` 启动独立记账；锁屏返回 `Locked` 且 `passcodeRequired = true` 时记 `BLOCKED_ENV`，真实崩溃记 `FAIL`，且锁屏不跳过 `D06A–D06C` 守恒审计。 |
| AC-03 | 脚本全量测试零回归 | P0 | PYTHON-UNIT | `python3 -m unittest discover -s scripts/tests -v` 全部通过（含新增负样本单测与既有全部脚本测试），并直接回测真实手机快照 `20261203-upcrest-phone107-r2` 确认 25 表 `3,708 -> 3,708` 行与 9 原图通过。 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| - | 未发现 | - | 本次为验证脚本结构化加固，不改变真机安全开关与 GO 判定边界 | 2026-12-03 用户回复「好的 修复并装机」确认落地 | 已决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `scripts/xfit-audit-store.py` | `scripts/tests/test_audit_store.py`（8 个 WAL/全库/负样本用例）+ 真实快照回测 | 已完成 |
| AC-02 | `scripts/xfit-stage-validation.sh` | `bash -n`、`dry-run`、`scripts/tests/test_audit_store.py`（2 个 `D05C` 锁屏/真失败分诊用例） | 已完成 |
| AC-03 | `scripts/tests/test_audit_store.py` | `python3 -m unittest discover -s scripts/tests -v`（94/94 PASS）+ `20261203-upcrest-phone107-r2` 回测 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01~03 / 静态语法与单元测试 | `bash -n`、`dry-run`、`git diff --check` 与全量 `scripts/tests` 通过 | `bash -n`、`dry-run`（含 `D05A/D05B/D05C` 与 25 表）、`git diff --check scripts/`、`unittest` 94/94 PASS（1.702s） | PASS | `scripts/tests/test_audit_store.py`、`scripts/xfit-stage-validation.sh` | 负样本单测额外暴露并修复了 `launch_device_app_with_lock_triage` 中 `if ... fi; launch_exit=$?` 将失败退出码误清零的 Bash 缺陷 |
| AC-01 / 真实手机快照回测 | 25 表 `3,708 -> 3,708` 行、9 原图通过 | `tables=25->25 rows=3708->3708 photos=9->9`，`conserved=true`，`errors=[]` | PASS | 回测 `artifacts/stage-validation/20261203-upcrest-phone107-r2/device-data/{pre-install,post-install}` | 仅读副本，临时目录已清理 |
| 真机实跑验收（Build 108） | 在 `PeakEra 0.5.0 (108)` 真机覆盖安装中通过修复版 `scripts/xfit-stage-validation.sh device` 实跑 `D00–D06C` | `D00–D04`、`D05A` 覆盖安装、`D05B` 回读（`PeakEra 0.5.0 (108)`）、`D05C` 解锁拉起、`D06A–D06C` 全库 25 表 `3,708 -> 3,708` 行与 9 原图守恒全部一次 `PASS` | PASS | `outputs/stage-validation/20261203-peakera-phone108/summary.md`、`artifacts/stage-validation/20261203-peakera-phone108/device-audit/pre-install-to-post-install.json` | 真实验证了 `xfit-audit-store.py` 全库 25 表守恒与 `D05A/B/C` 独立拆分；待用户真机验收 `D09` 后收口 |

## 已执行动作

- 2026-12-03 10:33：获用户明确确认后建档 `REQ-20261203-103337`。
- 2026-12-03 10:35：新增 `scripts/xfit-audit-store.py` 与 `scripts/tests/test_audit_store.py`，并将 `scripts/xfit-stage-validation.sh` 接入全库 25 表 WAL 审计及 `D05A/D05B/D05C`（与 `D07C/D07D/D07E`）拆分。
- 2026-12-03 10:38：单测 `test_d05c_lock_triage_marks_unlocked_launch_failure_as_fail` 拦截到 `launch_device_app_with_lock_triage` 中 `if ... fi` 后读取 `$?` 被 Bash 归零的缺陷；改为 `if ... then ... else launch_exit=$? ... fi` 并加固断言 `rc == 1` 与 `exit=1`。
- 2026-12-03 10:39：全量运行 `bash -n`、`dry-run`、94/94 Python 单测、真实手机快照回测（25 表 3,708 行与 9 原图完全守恒）及 `git diff --check scripts/`，全部通过。
- 2026-12-03 11:01–11:04：在 `PeakEra 0.5.0 (108)` 真机覆盖安装（`20261203-peakera-phone108`）中实跑修复版 `scripts/xfit-stage-validation.sh device`，`D00–D06C` 全部一次通过。

## 结果与遗留项

- 当前结论：`真机待验收`。脚本本地单测与 Build 108 真机装机全流程均已验证通过，待本人核验手机上的 `PeakEra 0.5.0 (108)` 体验后统一收口；`D01/D02/D06A/D06B` 日志摘要中 `label` 全局变量覆盖的小显示瑕疵已记录备查，不影响任何逻辑或守恒结果。

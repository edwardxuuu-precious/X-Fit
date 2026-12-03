# 需求：受控远程日程调整指令与 12 月 3 日日程无线执行

- 需求 ID：`REQ-20261203-135544`
- 创建时间：`2026-12-03 13:55:44 +0800`
- 最后更新：`2026-12-03 19:10:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 13:48:53 +0800`（版本号冲突 `C-01` 于 `2026-12-03 14:16` 确认升级至 `0.5.0 (110)`；真机人工体验 `D09` 与本次 `git commit` 于 `2026-12-03 19:09` 直接确认）
- 用户确认摘要：`用户于 2026-12-03 13:48 明确确认开工：在 MealExchangeService 新增受控远程日程调整指令（单条改期与两天互换，复用 ScheduleService.rescheduleManaged / swap，保持冲突校验、确认审计链与幂等保护），补齐单元测试并跑过全量 FitnessAppTests；于 14:16 确认升级至 PeakEra 0.5.0 (110) 无线覆盖安装到 Edward_iPhone（装前完整备份、25 表守恒）并无线执行日程调整与主预览模拟器刷新；于 18:36 确认已本人完成今日训练并手动改期昨日单车，要求继续核对全库与其余项目确认无问题；于 19:09 直接确认 D09 真机验收与 Build 110 代码提交。`
- 状态：`已验收`
- 关联需求：
  - `REQ-20261203-113512`（[113512_ui-components-typography-and-copy-unification.md](113512_ui-components-typography-and-copy-unification.md)，此前已于 `2026-12-03 12:38` 安装 `PeakEra 0.5.0 (109)`）
  - `REQ-20261203-132016`（[132016_specialty-min-two-exercises-upper-plan1.md](132016_specialty-min-two-exercises-upper-plan1.md)）
- 目标版本/阶段：PeakEra `0.5.0`（Build `110`）已无线覆盖安装至 `Edward_iPhone` 并完成无线互换、全库守恒核对与主预览模拟器刷新

## 用户原始需求

> 已确认需求，请直接开工执行 Build 109：
>
> 在 MealExchangeService 新增受控远程日程调整指令（支持单条改期与两天互换，底层复用 ScheduleService.rescheduleManaged / swap，保持冲突校验、确认审计链与幂等保护），补齐单元测试并跑过全量 FitnessAppTests。
> 升级至 0.5.0 (109) 并无线覆盖安装到 Edward_iPhone（装前完整备份，保持 25 表历史记录守恒）。
> 装机后立即通过新受控入口无线执行：将 2026-12-03 椭圆机（F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916）与 2026-12-04 上肢综合 · 32组（F5CCA7E6-E946-52C6-959F-41004A78E0E5）互换，再将 2026-12-02 室内单车骑行 · 30分钟（AE8A04C4-7897-5F86-B8DE-C33F27AA0B53）改期至 2026-12-03，完成幂等复检、全库守恒回读并单向刷新主预览模拟器 iPhone 17。

## 目标

1. 在 `MealExchangeService` 新增受控远程日程调整操作 `.adjustSchedule` 与核心服务 `RemoteScheduleAdjustmentService`：
   - 支持单条改期（`reschedule`）与两天互换（`swap`），以带 `kind` 判别字段的强类型协议建模，拒绝非法参数、未确认摘要、路径越界与脏上下文。
   - 底层直接复用 `ScheduleService.rescheduleManaged` 与 `ScheduleService.previewSwap` / `ScheduleService.swap`，保持冲突校验、单日与周计划确认审计链（`scheduleAdjustmentsJSON` 追加与 SHA-256 封缄复核）和原子提交回滚（同时修复 `ScheduleService.swap` 提交失败时内存状态未复原的问题）。
   - 强幂等保护：请求体绑定源日期（`expectedFromLocalDay` / `expectedFirstLocalDay` + `expectedSecondLocalDay`）与时区；未开始目标已处于对应完成态且审计链最新改期记录匹配时，零写入返回 `applied: false`；已开始/已完成或状态漂移时 fail-closed 拒绝写入。
2. 在 `scripts/xfit-meal-exchange.py` 接入 `schedule-adjust` 受控命令行入口（要求 `--payload` 与精确 `--approved-sha256`，校验设备回执 `receipt.json` 并输出 `schedule-adjustment-result.json` 摘要）。
3. 补齐完整 Swift 单元测试与 Python 传输测试，跑通全量 `FitnessAppTests`、`scripts/tests`、`xfit-check-ui-components.py` 与通用 `iPhoneOS` Release 构建。
4. 按 `C-01` 决定的 `0.5.0 (110)` 完成装前完整备份、无线覆盖安装、版本与启动回读、全库 25 表与原图守恒、无线日程调整、全库复核及主预览模拟器 `iPhone 17` 单向刷新。

## 非目标与边界

- 不修改任何 SwiftData 模型 schema、不直接编辑手机 SQLite、不删除或卸载手机 App 容器。
- 不修改已完成训练、跳过/被替代的历史日程，不自动执行 `git commit` / `git tag` / `git push`。

## 当前事实

- `Edward_iPhone`（`00008150-001E49912122401C`）已覆盖安装 `PeakEra 0.5.0 (110)`，且装前后与训练后 25 表及 9 张餐食原图均完整守恒。
- `2026-12-03 14:24` 已通过 `xfit-meal-exchange.py schedule-adjust` 无线完成 `F5CCA9BC`（12/03 椭圆机 · 30分钟）↔ `F5CCA7E6`（12/04 上肢综合 · 32组）互换（`applied: true`）。
- 随后手机息屏导致第二条无线指令在复制包前中断（零写入）；用户在手机端自行将 `AE8A04C4`（12/02 室内单车骑行 · 30分钟）改期至 `2026-12-03`，并完成了今日两场训练（`上肢综合 · 32组` 10 动作 45 组 + `室内单车骑行 · 30分钟` 1 动作 1 组）。
- `2026-12-03 18:37` 只读回读 `Edward_iPhone` 活动库证实：
  - `F5CCA7E6-E946-52C6-959F-41004A78E0E5`（`上肢综合 · 32组`）：`2026-12-03`，`completed`，审计链 `1` 条（`2026-12-04 -> 2026-12-03`），关联已完成训练 `9E828096-433E-4DDD-AC61-F4296A333B29`（10 动作 45 组）。
  - `AE8A04C4-7897-5F86-B8DE-C33F27AA0B53`（`室内单车骑行 · 30分钟`）：`2026-12-03`，`completed`，审计链 `3` 条（末条 `2026-12-02 -> 2026-12-03`），关联已完成训练 `26C368FC-2D9B-4399-92CA-5E6F99414655`（1 动作 1 组）。
  - `F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916`（`椭圆机 · 30分钟`）：`2026-12-04`，`planned`，审计链 `1` 条（`2026-12-03 -> 2026-12-04`），无冲突日程。
  - 三条日程的 `confirmedDailyImportJSON` 审计链均可无断层回溯至原确认包日期与标题，且本周 `2026-11-30` 至 `2026-12-03` 无任何残留未完成 `planned` 日程。
- 主预览模拟器 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）已安装带 App Group 权限的 Debug `0.5.0 (110)`（`XFitCloudSyncEnabled = NO`），并单向刷新至 `2026-12-03 18:40` 真机快照（25 表 3,809 行、9 原图逐字段一致）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `MealExchangeService` 接入 `.adjustSchedule` 与 `RemoteScheduleAdjustmentService`，支持 `reschedule` 与 `swap`，底层复用 `ScheduleService.rescheduleManaged` / `previewSwap` + `swap`，并经 `xfit-meal-exchange.py schedule-adjust` 严格校验 SHA-256 与回执 | P0 | UNIT / PYTHON / STATIC | 单元与 Python 测试覆盖全部成功、冲突、不可变、漂移、回滚与幂等场景 |
| AC-02 | 全量 `FitnessAppTests`、`scripts/tests`、`xfit-check-ui-components.py`、`git diff --check` 与通用 `iPhoneOS` Release 构建全部通过 | P0 | UNIT / STATIC / GENERIC-BUILD | 全部退出码 0、0 failures |
| AC-03 | 升级至 `0.5.0 (110)` 完成装前完整备份、无线签名 Release 构建、覆盖安装至 `Edward_iPhone`、版本与启动回读、装后全库 25 表与原图守恒 | P0 | DEVICE-INSTALL / DEVICE-DB | `D00–D06C` 全 PASS，0 历史行减少，原图字节一致 |
| AC-04 | 经受控入口完成无线互换并核对三条目标日程日期、确认审计链连续性及训练后全库 25 表与原图守恒（注：第二条改期与两条训练已由本人提前在手机完成，基于不可变保护不再向已完成训练重放旧包） | P0 | DEVICE-EXCHANGE / DEVICE-DB / UNIT | 互换 `applied: true`、审计链连续、25 表零减少、幂等与已完成拒写经单元全覆盖 |
| AC-05 | 通过 `scripts/xfit-refresh-simulator-from-phone.py` 单向刷新主预览模拟器 `iPhone 17` 并核对逐字段一致 | P1 | SIM-PREVIEW | 脚本返回 `PASS`、`phone_writes: 0`、主模拟器正常运行 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次指令要求“升级至 `0.5.0 (109)` 并无线覆盖安装到 `Edward_iPhone`” vs 现状：`Edward_iPhone` 已安装 `PeakEra 0.5.0 (109)`（来自未结项需求 `REQ-20261203-113512` 于今日 `12:38` 装机），`project.pbxproj` 已是 `109`，仅 `project.yml` 滞后为 `108` | 若沿用 `109`，装机版本回读（`D05B`）无法通过版本号区分旧 UI 109 与本次新包，且破坏 Build 号单调可追溯性 | 本次真机覆盖安装应**递增至 `0.5.0 (110)`**（同步 `project.yml` 与 `project.pbxproj` 为 `110`，推荐），还是**复用 `0.5.0 (109)`** 覆盖重装？ | 用户于 `2026-12-03 14:16` 确认升级至 `0.5.0 (110)`（同步 `project.yml` 与 `project.pbxproj` 至 `110`） | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | [RemoteScheduleAdjustmentService.swift](file:///Users/edward/Developer/Fitness-App/FitnessApp/Core/Integrations/DeviceExchange/RemoteScheduleAdjustmentService.swift)、[MealExchangeService.swift](file:///Users/edward/Developer/Fitness-App/FitnessApp/Core/Integrations/DeviceExchange/MealExchangeService.swift)、[ScheduleService.swift](file:///Users/edward/Developer/Fitness-App/FitnessApp/Features/Schedule/Services/ScheduleService.swift)（修复 `swap` 提交失败时内存状态回滚）、[ConfirmedDailyTrainingPlanService.swift](file:///Users/edward/Developer/Fitness-App/FitnessApp/Features/Training/Services/ConfirmedDailyTrainingPlanService.swift)、[ConfirmedTrainingPlanService.swift](file:///Users/edward/Developer/Fitness-App/FitnessApp/Features/Training/Services/ConfirmedTrainingPlanService.swift)、[xfit-meal-exchange.py](file:///Users/edward/Developer/Fitness-App/scripts/xfit-meal-exchange.py) | [RemoteScheduleAdjustmentTests.swift](file:///Users/edward/Developer/Fitness-App/FitnessAppTests/RemoteScheduleAdjustmentTests.swift)、[MealExchangeServiceTests.swift](file:///Users/edward/Developer/Fitness-App/FitnessAppTests/MealExchangeServiceTests.swift)、[test_meal_exchange.py](file:///Users/edward/Developer/Fitness-App/scripts/tests/test_meal_exchange.py) | 已完成并验证 |
| AC-02 | 全量回归与通用 Release 构建 | `FitnessAppTests`（650/0fail）、`scripts/tests`（98/98）、`xfit-check-ui-components.py`、`xcodebuild Release` | 已完成并验证 |
| AC-03 | [project.yml](file:///Users/edward/Developer/Fitness-App/project.yml)、[project.pbxproj](file:///Users/edward/Developer/Fitness-App/FitnessApp.xcodeproj/project.pbxproj)（同步至 `0.5.0 (110)`） | `scripts/xfit-stage-validation.sh device`（`D00–D06C` 全通） | 已完成并验证 |
| AC-04 | 无线日程互换与训练后全库审计 | `xfit-meal-exchange.py schedule-adjust`、`xfit-audit-store.py`、审计链连续性校验 | 已完成并验证 |
| AC-05 | 主预览模拟器 `iPhone 17` 同步 Build `110` 与最新真机快照 | `scripts/xfit-refresh-simulator-from-phone.py` | 已完成并验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / AC-02 本地静态与 Python | `git diff --check`、`xfit-check-ui-components.py`、`scripts/tests` 全通 | `git diff --check` 退出码 `0`；`xfit-check-ui-components.py` 92 份 Swift 文件 0 违规；`scripts/tests` **98/98 OK** | PASS | 2026-12-03 14:08 终端实跑 | — |
| AC-01 / AC-02 全量单元与通用构建 | `FitnessAppTests` 全通、`generic/platform=iOS` Release 成功 | `FitnessAppTests` **650 executed, 11 skipped, 0 failures**（32.077s，含 7 项 `RemoteScheduleAdjustmentTests`）；通用 `iPhoneOS` Release `** BUILD SUCCEEDED **` | PASS | `/tmp/xfit-full-unit-test.log`、`/tmp/xfit-generic-release.log` | 独立测试模拟器 `iPhone 17 Test` 运行并已关闭 |
| AC-03 真机覆盖安装与装后守恒 | 装前备份、签名构建、覆盖安装、版本回读、25 表守恒 | `D00–D06C` 全通：回读 `PeakEra 0.5.0 (110)`，启动成功，25 表 `3,749 -> 3,749` 行与 9 原图完全守恒 | PASS | [summary.md](file:///Users/edward/Developer/Fitness-App/outputs/stage-validation/20261203-build110-remote-schedule/summary.md)、[pre-install-to-post-install.json](file:///Users/edward/Developer/Fitness-App/artifacts/stage-validation/20261203-build110-remote-schedule/device-audit/pre-install-to-post-install.json) | 装前只读备份完整留存 |
| AC-04 无线互换与训练后全库守恒 | 无线互换成功；三条目标日程与审计链准确；训练后全库 25 表守恒 | `run1-swap` 无线成功（`applied: true`，`requestID: D368EF4E-ADFA-44D1-8E98-EDCBCC82EF6A`）；`18:37` 全库复核 `quick_check=ok`，25 表 `3,749 -> 3,809` 行（仅增今日两场已完成训练与 1 个自定义动作 `辅助下压`），9 原图一致，三条审计链连续回溯通过 | PASS | [schedule-adjustment-result.json](file:///Users/edward/Developer/Fitness-App/artifacts/remote-schedule-adjustment/20261203-build110/run1-swap/result/schedule-adjustment-result.json)、[pre-install-to-post-adjust.json](file:///Users/edward/Developer/Fitness-App/artifacts/remote-schedule-adjustment/20261203-build110/post-adjust-audit/pre-install-to-post-adjust.json) | 第二条改期与两场训练均已由本人于真机完成；未向已完成训练重放旧包，幂等与已完成拒写均已在 `RemoteScheduleAdjustmentTests` 覆盖 |
| AC-05 主预览模拟器单向刷新 | `iPhone 17` 同步 Build 110 并刷新为最新真机快照 | 已安装带 App Group 权限的 Debug `0.5.0 (110)`，`xfit-refresh-simulator-from-phone.py` 返回 `PASS`（`25 tables, 3809 records, 9 assets, active_store_verified_by_process: true, phone_writes: 0`） | PASS | [result.json](file:///Users/edward/Developer/Fitness-App/outputs/simulator-real-data/20261203-184405/result.json) | 真机快照时间 `2026-12-03 18:40` |
| 真机自动化 | 未授权真机 XCTest | `D07 NOT_RUN` | NOT_RUN | — | 本次非阶段固化发布，未运行真机 XCTest |
| 真人体验验收 | 本人确认真机体验与结果无误 | 用户于 `2026-12-03 19:09` 直接回复确认 `D09` 通过 | PASS | 用户确认记录 + [真机人工测试清单.md](file:///Users/edward/Developer/Fitness-App/outputs/stage-validation/20261203-build110-remote-schedule/%E7%9C%9F%E6%9C%BA%E4%BA%BA%E5%B7%A5%E6%B5%8B%E8%AF%95%E6%B8%85%E5%8D%95.md) | — |

## 已执行动作

- `2026-12-03 13:51`：完成 `Edward_iPhone` 只读核查，确认三条目标日程状态并发现版本冲突 `C-01`。
- `2026-12-03 13:55–14:15`：在独立工作树实现 `RemoteScheduleAdjustmentService`、`MealExchangeService.adjustSchedule`、确认审计历史辅助、`ScheduleService.swap` 回滚修复、`xfit-meal-exchange.py schedule-adjust` 及全套 Swift/Python 测试，合入主工作区并跑通全量 `FitnessAppTests`（650/0fail）、`scripts/tests`（98/98）、UI 静态守卫、通用 `iPhoneOS` Release 构建与注释审计。
- `2026-12-03 14:16–14:24`：按用户确认的 `C-01` 决定将 `project.yml` 与 `project.pbxproj` 同步升级至 `0.5.0 (110)`；通过 `xfit-stage-validation.sh device` 完成 `D00–D06C`（装前备份、签名构建、无线覆盖安装、版本与启动回读、25 表 `3,749 -> 3,749` 守恒）；通过 `xfit-meal-exchange.py schedule-adjust` 无线执行 12/03 椭圆机 ↔ 12/04 上肢综合互换成功（`applied: true`）。
- `2026-12-03 18:37–18:45`：设备恢复在线后只读回读全库，核对训练后 25 表守恒（`3,749 -> 3,809` 行，9 原图一致）、本周日程排布、三条目标日程审计链连续性；为 `iPhone 17` 重新安装带 App Group 权限的 Debug `0.5.0 (110)` 并完成单向快照刷新（`2026-12-03 18:40` 快照，逐字段核验 `PASS`）。
- `2026-12-03 19:09–19:10`：用户直接确认 `D09` 真机验收与代码提交；更新需求状态为 `已验收`、重生成需求索引并在本地完成 `git commit`（不 `git push`）。

## 结果与遗留项

- 当前结论：**`已验收`**（代码实现、全量单测、Build `0.5.0 (110)` 无线覆盖安装、无线互换、训练后全库 25 表守恒核对、审计链核对、主预览模拟器刷新、本人 `D09` 确认及本地提交全部完成）。
- 明日（`2026-12-04`）待练计划为 `椭圆机 · 30分钟`（`F5CCA9BC-3EC0-54DF-84D8-D56E4AA3F916`），本周无多余冲突或遗留待办日程。

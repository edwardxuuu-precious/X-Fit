# 需求：渐强瘦身后核心Bug分批修复

- 需求 ID：`REQ-20261130-160655`
- 创建时间：`2026-11-30 16:06:55 +0800`
- 最后更新：`2026-12-01 11:35:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-11-30 16:06:55 +0800`（`C-02`、`BUG-037`）；`2026-11-30 23:20 +0800`（`C-01` 与 `BUG-037` 二次确认）
- 用户确认摘要：`用户确认 C-02 同意仅修复核心代码 Bug（10 个缺图动作与 2 组重名动作另开独立需求）；二次确认 BUG-037 同日快速记体重每次新增独立记录（取代 REQ-20261130-161409 中 BUG-06 同日覆写规则）；确认 C-01 拆分为 BUG-017 修复（提前结束训练不得缩减常驻模板组数并保留处方与留空策略）与 BUG-018 保持原状（训练开始后的修改不回写查看计划，两者保持独立）；未启用 iCloud 同步，不开发 CloudKit 餐食照片同步。`
- 状态：`真机待验收`
- 关联需求：
  - `REQ-20261130-071816`（App 全量瘦身 Build 100，真机待验收）
  - `REQ-20261130-161409`（[161409_bug.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/161409_bug.md)，已完成 `本地已验证`；本需求在其基础上复用已落地的 24 项重叠修复，并按用户明确指令用 `BUG-037` 独立新增记录规则取代其中 `BUG-06` 同日覆写规则）
- 目标版本/阶段：Build 101 候选（仅在用户明确授权后再执行 git commit、tag 或真机覆盖安装）

## 用户原始需求

> 1. `/goal 这个app现在有什么bug吗，全面完整检查先把bug全部找出来`
> 2. `那接下来具体应该如何修复`
> 3. `等瘦身完成` / `我目前还没有上云啊` / `要配图啊` / `新增独立记录`
> 4. `已经完成瘦身了`
> 5. `啥意思，我正式训练的时候有时候是会更改计划的，按照我更改的来记录，c-02同意`
> 6. `可以`（再次确认同日快速记体重采用新增独立记录）
> 7. `对 是合理的`（确认修复 `BUG-017`）/ `这个不需要，两个可以不同步，训练开始后的修改，查看计划里面可以没有`（确认 `BUG-018` 不改动）

## 目标

在 `REQ-20261130-071816`（Build 100 瘦身）与 `REQ-20261130-161409`（全量性能优化与 Bug 修复）之后，核对并补齐留存的全部核心代码缺陷、独立只读审查发现的 9 项 P1/P2 隐患及回归测试：

1. **与 `REQ-20261130-161409` 对齐复用（24 项已验证落地，无需重复改动）**：
   - `BUG-001`、`BUG-002`、`BUG-005`、`BUG-008`、`BUG-009`、`BUG-010`、`BUG-011`、`BUG-012`、`BUG-013`、`BUG-014`、`BUG-015`、`BUG-016`、`BUG-025`、`BUG-034`、`BUG-036`、`BUG-038`、`BUG-039`、`BUG-041`、`BUG-043`、`BUG-049`、`BUG-050`、`BUG-055`、`BUG-077(2)`、`BUG-096`、`BUG-099`、`BUG-107`。
2. **Wave A（训练状态机、模板写回保护、实时交互与 HealthKit）**：
   - `BUG-017`（确认修复）、`BUG-019`、`BUG-020`、`BUG-021`、`BUG-022`（保留 `usedPlanDefaults` 修正，尊重既有单测锁定的“保留手填尾组不静默增加计划组数”契约）、`BUG-056`、`BUG-057`、`BUG-058`、`BUG-059`、`BUG-061`、`BUG-062`、`BUG-063`、`BUG-093`、`BUG-094`、`BUG-095`。
3. **Wave B（日程编排、指标统计、历史回填/导入与进度投影）**：
   - `BUG-030`、`BUG-031`、`BUG-035`、`BUG-075`、`BUG-076`、`BUG-077(1)(3)`、`BUG-078`、`BUG-097`、`BUG-098`。
   - 注：`BUG-033` 经既有单元测试 `ScheduleAndDataTests.testHistoricalBackfillIgnoresLegacyRestInputAndWritesNoNewRestValues` 核实，历史补录刻意忽略旧 `restDurationSeconds` 并写入 `nil`，属于已锁定产品契约，故保留原行为。
4. **Wave C（身体记录独立新增与范围校验、健康助手、设置提醒、跨时区与设备历史合并）**：
   - `BUG-037`（按用户二次确认改为同日新增独立记录 + 合理区间校验，取代 `161409` 的 `BUG-06` 覆写规则）、`BUG-040`、`BUG-052`、`BUG-079`、`BUG-080`、`BUG-100`。
5. **Wave D（动作目录 UUID/映射与说明目录、餐食照片时机重置、Apple Watch 骑行同步、设备交换与脚本修复）**：
   - `BUG-044`（代码与 JSON 映射断层修复，不画新图）、`BUG-045`、`BUG-082`、`BUG-084(2)`、`BUG-085(1)`、`BUG-086`、`BUG-087(2)`、`BUG-105`、`BUG-106`。
6. **独立只读审查追加修复（3 项 P1 + 6 项 P2）**：
   - `MealPhotoComposer` 相册选图延迟判空防误关、`HealthKitService.healthStore` 并发 `OSAllocatedUnfairLock` 防竞态、`HealthBodySnapshot.deduplicatedEntries` 跨日按指标去重防重复导入、`335CAF55` 教学目录器械修正为 `"杠铃片"`、编辑已确认动作同步清空旧标准中英文名、`ScheduleService.deleteTemplate` 保护被已放弃训练/跳绳引用的 `.planned` 日程、`WorkoutService.syncMenu` 体重来源日期与快照单位一致、`TrainingMetrics.volumeSummary` 补齐自重回退、`EditorialProgressQueryHost.refreshSignature` 覆盖原地编辑防陈旧缓存。

## 非目标与边界

- 不修改 `BUG-018`（用户明确决定训练开始后的修改与查看计划保持独立，无需同步）。
- 不在本需求中处理 10 个缺图活跃动作补图、重绘 `B14AEC6E` 配图以及真机实库 2 组活跃重名动作（`引体向上`、`跳绳`，`BUG-108`/`BUG-109`）；该部分遵循 `AGENTS.md` 规则 7 另开独立需求逐一确认后执行。
- 不开发 CloudKit 餐食照片云同步（用户未使用 iCloud）。
- 不自动执行 `git commit`、`git tag`、发布或真机覆盖安装；主预览模拟器 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）保持真实手机数据零污染。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 与 `REQ-20261130-161409` 重叠的第 1 批 P0 修复全部核对在盘生效且无回归 | P0 | UNIT/SERVICE | `Batch1CoreBugFixTests` 与相关既有单元测试全部通过 |
| AC-02 | Wave A 训练状态机、`BUG-017` 常驻模板保护、减组重排、自重加组、清空默认、HealthKit 导出与 UI 弹窗修复全部落地且 `BUG-018` 未改动 | P1 | UNIT/SIM-UI | 新增与既有训练单测、UI 测试全部通过 |
| AC-03 | Wave B 统计区间与自重容量、1RM、日程冲突、历史补录/导入原子回滚、进度投影别名归并与自重标签全部修复 | P1 | UNIT/SIM-UI | `TrainingMetricsTests`、`ProgressProjectionTests`、`RegressionFixTests` 与 `RedesignUITests` 全绿 |
| AC-04 | Wave C `BUG-037` 同日新增独立体重记录与范围校验、`BUG-079`/`100` 稀疏 7 日均线与跳绳/部位解析、`BUG-080` 休息通知清理、`BUG-052` 跨时区口径、`BUG-040` 设备历史合并全部修复 | P1 | UNIT/SIM-UI | 更新后与新增回归单测全绿 |
| AC-05 | Wave D 动作映射/UUID/说明目录、重名与审核编辑、进行中深蹲防合并、餐食删空重置、骑行同步锁屏与候选匹配、设备交换与 Python 脚本修复全部落地 | P1/P2 | UNIT/PYTHON/SIM-UI | Swift 单测、80 项 Python 测试与 `PyramidHistoryUITests` 全绿 |
| AC-06 | 独立只读审查发现的 3 项 P1 + 6 项 P2 全部修复并补齐回归单测 | P1 | UNIT/REVIEW | 0 P0、所有 P1/P2 审查发现闭环 |
| AC-07 | 完整隔离 `non-device` 验证通过且主预览模拟器 `iPhone 17` 未受污染 | P0 | STATIC/PYTHON/UNIT/SIM-UI/GENERIC-BUILD | `git diff --check`、80 项 Python 测试、619 项单元测试、16 个 UI 测试套件、通用 `iPhoneOS` Release 构建全部通过 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 现有可复用专项模板回写（`BUG-017`）+ 开练读取逻辑（`BUG-018`） | `WorkoutService.swift`、`PlanView.swift`、`ScheduleAndDataTests.swift` | (1) 提前结束训练是否禁止把常驻模板组数改少；(2) 开练后修改是否需要同步到查看计划 | 用户明确回复：“对 是合理的”（修复 `BUG-017`）；“这个不需要，两个可以不同步，训练开始后的修改，查看计划里面可以没有”（保持 `BUG-018` 原状） | 已决定并实施 |
| C-02 | 核心代码 Bug 修复 vs 10 个缺图动作补图及真机库 2 组活跃重名动作清理（`BUG-108`/`BUG-109`） | 真机数据与 `AGENTS.md` 规则 7 | 是否先修复核心代码 Bug，配图与重名动作另开独立需求 | 用户回复“c-02同意” | 已决定并实施 |
| C-03 | `REQ-20261130-161409` 中 `BUG-06` 同日快速记体重覆写既有手工记录 vs `BUG-037` 同日新增独立记录 | `WellnessModels.swift`、`BodyMeasurementsView.swift`、`ScheduleAndDataTests.swift`、`RegressionFixTests.swift` | 同一天多次快速记体重时，覆盖原记录还是新增独立记录 | 用户两次明确确认“新增独立记录”/“可以”；本需求正式取代 `161409_bug.md` 中 `BUG-06` 覆写规则，并保留双向指针 | 已决定并实施 |

## 实现映射

| 验收 ID / 批次 | 修改文件 | 回归测试 | 状态 |
|---|---|---|---|
| AC-02（Wave A） | `WorkoutService.swift`、`ActiveWorkoutView.swift`、`MuscleCoverageService.swift`、`HealthKitService.swift`、`PlanView.swift` | `ScheduleAndDataTests`、`MuscleCoverageTests`、`PyramidHistoryTests`、`RegressionFixTests`（`testBUG017...`、`testBUG020...`、`testBUG057And058And094...`、`testBUG061...`） | 已完成 |
| AC-03（Wave B） | `ScheduleService.swift`、`PlanView.swift`、`ScheduledPlanEditor.swift`、`TrainingMetrics.swift`、`ConfirmedDailyTrainingPlanService.swift`、`HistoricalWorkoutService.swift`、`HistoryView.swift`、`ProgressProjection.swift`、`EditorialHomeViews.swift` | `TrainingMetricsTests`、`ProgressProjectionTests`、`TrainingFeedbackTests`、`ConfirmedTrainingPlanTests`、`RegressionFixTests`（`testBUG030And031And097...`、`testBUG075...`、`testBUG077...`、`testBUG078...`） | 已完成 |
| AC-04（Wave C） | `WellnessModels.swift`、`BodyMeasurementsView.swift`、`NotificationService.swift`、`AppSettingsView.swift`、`DailyPlanService.swift`、`TrainingPlanPresentation.swift`、`ConfirmedTrainingPlanService.swift`、`EditorialHomeViews.swift`、`DeviceHistoryMergeService.swift` | `ScheduleAndDataTests`、`RegressionFixTests`（`testQuickWeightSaveCreatesIndependent...`、`testBUG037...`、`testBUG079And100...`、`testBUG040...`） | 已完成 |
| AC-05（Wave D） | `ExerciseDisplayNames.swift`、`ExerciseCatalogService.swift`、`ExerciseSetupSheet.swift`、`ExerciseEditorView.swift`、`ExerciseExplanationView.swift`、`ExerciseTechniqueCatalog.json`、`MealDraftTiming.swift`、`MealPhotoComposer.swift`、`AppleWatchCyclingSync.swift`、`HomeAppleWatchCycling.swift`、`MealExchangeService.swift`、`scripts/xfit-meal-exchange.py`、`scripts/xfit-refresh-simulator-from-phone.py`、`scripts/xfit-validate-coach-plan.py`、`PyramidHistoryUITests.swift` | `ExerciseDisplayNamesTests`、`NotesCatalogSupplementTests`、`AppleWatchCyclingSyncTests`、`MealExchangeServiceTests`、`RegressionFixTests`（`testBUG044And045And082And084...`、`testBUG085And086...`）、`scripts/tests/test_meal_exchange.py`、`scripts/tests/test_coach_plan_validation.py` | 已完成 |
| AC-06（独立审查闭环） | `MealPhotoComposer.swift`、`HealthKitService.swift`、`AppSettingsView.swift`、`ExerciseTechniqueCatalog.json`、`ExerciseCatalogService.swift`、`ScheduleService.swift`、`WorkoutService.swift`、`TrainingMetrics.swift`、`EditorialHomeViews.swift` | `RegressionFixTests.testIndependentReviewFollowUpFixes` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-07 / Git 静态检查 | 无空白与冲突标记 | `git diff --check` 退出码 0 | PASS | 本地终端验证（`2026-12-01 10:18`） | 无错误 |
| AC-05, AC-07 / Python 脚本全量测试 | `scripts/tests` 全部通过 | `Ran 80 tests in 2.010s — OK`（含新增 `test_retry_cleans_stale_result_directory_before_recopying` 与 `test_booleans_are_rejected...`） | PASS | `python3 -m unittest discover -s scripts/tests -v` | 80/80 通过 |
| AC-01~07 / 模拟器全量单元测试 | `FitnessAppTests` 全部通过 | **619 tests executed, 11 skipped, 0 failures** (`** TEST SUCCEEDED **`) | PASS | `/tmp/xfit-final-green-$$` + `iPhone 17 Test` (`EBCB2217-DCC8-4432-9298-4E6A81366362`) | 含 14 项本需求新增/更新回归测试 |
| AC-02~07 / 模拟器全量 UI 测试 | `FitnessAppUITests` 16 个套件全绿 | 首次全量运行 14/16 套件 206 项一次性通过（0 failures）；修正 `ScheduleService.validatePlacement` 与 `PyramidHistoryUITests` 后重跑 `PyramidHistoryUITests`（1/1）+ `RedesignUITests`（11/11）全部通过（`UI_RC=0`） | PASS | 独立 `iPhone 17 Test` 模拟器，测后已 `Shutdown`；主预览模拟器 `iPhone 17` (`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`) 全程未触碰 | 16/16 UI 测试套件全绿 |
| AC-07 / 通用 iPhoneOS Release 构建 | 无签名 Release 编译通过 | `** BUILD SUCCEEDED **` (`REL_RC=0`) | PASS | `/tmp/xfit-final-green-$$` `generic/platform=iOS` Release | 无编译错误 |
| AC-06 / 独立只读审查 | 无未解决 P0/P1/P2 | 发现 0 P0 / 3 P1 / 6 P2，全部修复并复测通过 | PASS | 独立审查 subagent `21bf1ae2-3945-445f-8842-f8509bfb7415` | 闭环验证 |
| 真机覆盖安装（D00–D05） | 用户授权后执行 | `Edward_iPhone` 覆盖安装并启动 `0.5.0 (101)` 成功（签名包 `14 MB`） | PASS | `artifacts/stage-validation/20261201-build101-device/results.tsv`, `device-app-readback.json` | 覆盖安装，未卸载或清容器 |
| 活动 App Group 数据回读（D01–D02, D06A–C） | 安装前后核心表与原图不减少 | SQLite `quick_check=ok`，9 张核心表记录数与全部 UUID、餐食原图安装前后 100% 一致 | PASS | `artifacts/stage-validation/20261201-build101-device/device-audit/pre-install-to-post-install.txt` | 与 `REQ-20261130-161409` 同包 Build 101 |
| 真机自动化（D07） | 用户授权后执行 | 未启用 `XFIT_ALLOW_DEVICE_TESTS=1`，未执行 | NOT_RUN | `artifacts/stage-validation/20261201-build101-device/results.tsv` | - |
| 真人体验验收（D09） | 真机安装后由用户勾选 | 未开始 | BLOCKED_HUMAN | `outputs/stage-validation/20261201-build101-device/真机人工测试清单.md` | 待真机覆盖安装后由本人体验确认 |

## 已执行动作

- `2026-11-30 16:06`：经 `scripts/xfit-new-requirement.sh` 建立本需求档案，确认 `C-02` 范围并暂停等待并行优化任务 `REQ-20261130-161409` 完成。
- `2026-11-30 23:33`：`REQ-20261130-161409` 收口；只读对账确认 24 项重叠缺陷已落地，用户最终确认 `C-01`（修 `BUG-017`、不动 `BUG-018`）与 `BUG-037`（新增独立记录）。
- `2026-11-30 23:40 – 2026-12-01 08:06`：按 Wave A → B → C → D 实施全部留存修复并补齐 Swift/Python 回归单测。
- `2026-12-01 08:12 – 08:35`：独立只读审查 Agent 复核全部 30 个文件，修复其发现的 3 项 P1 与 6 项 P2 隐患并补齐单测，全量 619 项单测与 Release 构建通过。
- `2026-12-01 08:36 – 10:17`：在隔离测试模拟器 `iPhone 17 Test` 运行全量 `FitnessAppUITests`；修复最后 2 处 UI 回归边界并重验通过全量单测（619/619）、修复 UI 套件（12/12）与通用 `iPhoneOS` Release 构建。
- `2026-12-01 11:32 – 11:34`：经用户授权执行 `scripts/xfit-stage-validation.sh device`（`20261201-build101-device`），完成真机 `0.5.0 (101)` 签名覆盖安装与活动数据守恒回读（`D00–D06C` 全过），需求状态更新为 `真机待验收`。

## 结果与遗留项

- **当前结论**：本需求与 `REQ-20261130-161409` 同包合并完成 `0.5.0 (101)` 真机覆盖安装与安装前后活动数据 100% 守恒核验，需求状态更新为 **`真机待验收`**。
- **遗留门禁**：
  1. 真机人工体验验收（`docs/X-Fit_真机人工测试清单.md`）状态为 `BLOCKED_HUMAN`，待真机实际使用确认；真机 XCTest（`D07`）为 `NOT_RUN`。
  2. 10 个缺图活跃动作补图、重绘 `B14AEC6E` 及真机实库 2 组活跃重名动作（`引体向上`、`跳绳`，`BUG-108`/`BUG-109`）按 `C-02` 与 `AGENTS.md` 规则 7 留待下一份独立需求逐项确认后处理。

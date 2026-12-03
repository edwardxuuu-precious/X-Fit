# 需求：提前执行未来训练自动归属今天并顺延计划

- 需求 ID：`REQ-20261201-165355`
- 创建时间：`2026-12-01 16:53:55 +0800`
- 最后更新：`2026-12-01 21:56:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 16:53:38 +0800`（需求确认单与 C-01~C-04）；`2026-12-01 21:45:32 +0800`（真机覆盖安装授权）
- 用户确认摘要：`用户于2026-12-01 16:53回复「全部确认开始修复」，确认需求确认单及C-01~C-04全部采用推荐方案A：替代161409 C-02恢复力量+有氧+跳绳提前执行；点击提前开练预览顺延并于完成时原子生效、放弃不变；区间[今天, 原日期)未开始计划右移+1天；加入2026-12-01/02两笔UUID一次性幂等纠偏迁移；随后于21:45回复「可以安装进去手机了」授权真机覆盖安装（不含真机 XCTest 或 Git 提交）。`
- 状态：`真机待验收`
- 关联需求：
  - `REQ-20261130-161409`（[161409_bug.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/161409_bug.md)，本需求正式取代其 `C-02`「未来日期禁止直接开练」规则，双向指针已互挂）
  - `REQ-20261130-063242`（[063242_confirmed-upper-week-phone.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/063242_confirmed-upper-week-phone.md)，本周 11/30–12/04 上肢周确认计划）
  - `REQ-20261126-204431`（[204431_saved-plan-single-reschedule.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-26/204431_saved-plan-single-reschedule.md)，单场改期与确认计划来源审计链）
  - [Build 105 阶段固化测试计划](../../releases/0.5.0/2026-12-01-early-shift-phone105/阶段固化测试计划.md)（合并保留原 Build 104 `REQ-20261201-171936`）
- 目标版本/阶段：`0.5.0 (105)` 已覆盖安装至 `Edward_iPhone`，启动与数据守恒及实机 `12/01–12/02` 纠偏回读均已通过，待本人实机体验确认（Git commit/tag 待后续指令）

## 用户原始需求

> 已经开始了明天的训练但是做完了他还是没有将时间替换到今天，应该替换过来然后其他计划顺延
>
> （附手机首页 `12月2日 周三` 截图：显示 `今 1` 为待练时钟图标、`2` 为已完成对勾，`背部专项＋二头＋核心` `33 / 33 组已记录`，下方 `接下来` 为 `3 周四 椭圆机 30 分钟`。）
>
> 全部确认开始修复

## 目标

1. 正式取代 `REQ-20261130-161409` 的 `C-02` 规则，为未来待练计划（力量训练、单段有氧、跳绳）提供清晰的「提前到今天开练 / 提前到今天记录」入口，并在执行前向用户展示将移至今天及需顺延的计划预览。
2. 提前执行未来计划时采用「完成时原子生效、放弃不变」策略：
   - 力量训练点击「提前开练」弹出顺延预览确认，确认后开始记录；中途放弃训练时所有日程日期原样不动；点击完成训练时原子将目标日程与 `WorkoutSession` 的归属日期改为今天，并顺延受影响计划。
   - 有氧与跳绳在记录完成页内联展示顺延预览，取消不写入任何数据；确认保存时原子完成记录并将目标日程移至今天、顺延受影响计划。
3. 顺延算法采用区间右移：把原未来日 $D$（$D > T$）的目标计划移至今天 $T$，并将 $[T, D)$ 区间内所有尚未开始（`.planned`、未被替代、无非放弃实际训练或跳绳记录）的计划依次顺延 `+1` 天，不波及 $D$ 之后的计划（保护周末休息安排），不移动已完成、进行中、已跳过或被替代的日程，且完整追加 `ConfirmedDailyTrainingPlanService` / `ConfirmedTrainingPlanService` 的 `reschedule` 审计记录，失败整体回滚。
4. 在 `SeedDataService` 启动流程中加入严格限定到 `2026-12-01 / 2026-12-02` 两笔真实 UUID（`521ADDE4-A333-4582-9600-F07F90D065D0` / `6ACCA7D9-6D3A-52B8-A2F5-E098750269CA` 与 `AE8A04C4-7897-5F86-B8DE-C33F27AA0B53`）的一次性幂等纠偏迁移，将今天已完成却落在 `2026-12-02` 的背部训练迁回 `2026-12-01` 并把 `2026-12-01` 仍未开始的单车有氧顺延至 `2026-12-02`，同时完整保留单日确认来源审计链。
5. 提前完成后自动切换首页选中日期到今天，保证首页当天状态、进展页统计与日历/日程视图即时一致。

## 非目标与边界

- 不修改除本次授权纠偏记录（`521ADDE4` / `6ACCA7D9` / `AE8A04C4`）外的任何历史已完成训练记录、组数、重量或动作快照。
- 不自动改动已跳过、进行中、已完成或被新版替代的历史日程。
- 不修改训练处方内容与偏好版本（已核对 `docs/training/用户训练偏好.md`）。
- 仍禁止把任何实际训练记录的时间戳写到未来日期（`date > .now` 或未来 `scheduleDay == recordDay` 仍被拒绝）；未显式开启 `allowEarlyCompletionToToday` 的程序化旧调用继续拒绝未来日程。
- 未获用户后续明确授权前，不执行 `git commit`、`git tag` 或真机覆盖安装，不直接改写手机 SQLite。

## 当前事实

- `2026-12-01 11:42:03` 手机只读快照（`artifacts/simulator-real-data/20261201-114203/phone-source/phone-application-support/default.store`）：
  - `2026-11-30`：`胸部专项＋三头＋核心 · 32组`（`079FA195`，`completed`）
  - `2026-12-01`：`单车有氧 · 30分钟`（`AE8A04C4-7897-5F86-B8DE-C33F27AA0B53`，`planned`，`Asia/Shanghai`，单日确认导入）
  - `2026-12-02`：`背部专项＋二头＋核心 · 32组`（`6ACCA7D9-6D3A-52B8-A2F5-E098750269CA`，`completed`，单日确认导入），关联 `WorkoutSession` `521ADDE4-A333-4582-9600-F07F90D065D0`（`startedAt=2026-12-01 08:54:30`，`completedAt=2026-12-01 10:11:30`，33/33 组已完成，`trainingLocalDay='2026-12-02'`）
  - `2026-12-03`：`椭圆机 · 30分钟`（`F5CCA9BC`，`planned`）；`2026-12-04`：`上肢综合 · 32组`（`F5CCA7E6`，`planned`）；`2026-12-05`、`2026-12-06` 无安排。
- 代码根因：
  - `WorkoutService.start` 调用 `TrainingHistoryDate.capture` 将 `session.trainingLocalDay` 固定为 `schedule.plannedLocalDay`。
  - `WorkoutService.finish` 原仅更新 `status = .completed` 与 `completedAt`，不改写日程/会话日期，也不顺延其他计划。
  - `ProgressProjection.read` 仅统计 `day <= today`，导致落在 `2026-12-02` 的训练在 `2026-12-01` 进展页不可见。
  - `REQ-20261130-161409` 的 `C-02` 原在 `EditorialHomeViews`、`TrainingDateMenuView`、`DailyWorkoutBuilderView`、`CardioWorkoutService` 与 `TrainingDateMenuService` 禁用未来日期直接开练/记录。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 未来待练计划（力量、有氧、跳绳）提供清晰的提前到今天执行入口与顺延预览，取消不写入任何数据 | P0 | UNIT/SIM-UI | 首页、日期菜单、单日构建页按类型显示提前执行入口与顺延预览；取消前后数据库零改动 |
| AC-02 | 完成提前执行后，目标日程与实际记录（力量 `WorkoutSession` / 有氧 `WorkoutSession` / 跳绳 `JumpRopeEntry`）归属日期均变为今天，$[T, D)$ 内未开始计划原子顺延 `+1` 天，$D$ 之后计划不动，单日/整周确认来源回读通过，写入失败完整回滚 | P0 | UNIT/SERVICE | `ScheduleService`、`WorkoutService`、`CardioWorkoutService`、`WellnessToolService` 原子提交、审计链回读与故障回滚全部通过 |
| AC-03 | 完成后首页切回今天显示已完成状态、进展页当天计入该训练；中途放弃训练不修改任何日期；已完成/进行中/已跳过/被替代日程不被误移动 | P0 | UNIT/SERVICE/SIM-UI | 首页、进展页、日历、日程与放弃路径断言全绿 |
| AC-04 | 针对 `2026-12-01 11:42:03` 真实快照隔离副本的一次性幂等迁移把 `521ADDE4`/`6ACCA7D9` 移至 `2026-12-01`、`AE8A04C4` 顺延至 `2026-12-02`，二次运行零脏写，确认来源回读通过，进行中训练延后，其余记录零丢失 | P0 | UNIT/SERVICE/SIM-PREVIEW | 真实快照隔离副本与单元测试全部通过，核心表记录数守恒 |
| AC-05 | `scripts/xfit-stage-validation.sh non-device` 全量验证通过，主预览模拟器真实数据不受测试污染 | P0 | STATIC/PYTHON/UNIT/SIM-UI/GENERIC-BUILD | 静态检查、Python、全量单元测试、全量 UI 测试与通用 `iPhoneOS` Release 构建均通过，主模拟器未触碰 |
| AC-06 | 真机覆盖安装、安装前后数据守恒回读与真人体验验收 | P0 | DEVICE/DEVICE-MANUAL | 仅在用户后续明确授权装机时执行 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次需求 vs `REQ-20261130-161409` `C-02`（未来日期禁直接开练） | 首页、日期菜单、单日构建页、有氧/跳绳录入、`TrainingCoachUITests` | 是否替代 `C-02` 并恢复未来计划提前执行（力量＋有氧＋跳绳 vs 仅力量） | 确认采用方案 A：替代 `161409` `C-02`，力量＋有氧＋跳绳均支持提前到今天执行，保留双向取代指针 | 已决定并实施 |
| C-02 | 日期替换与顺延的执行时机（完成时生效 vs 开始即改） | `WorkoutService`、`ScheduleService`、放弃训练行为 | 开始前预览、完成时原子生效（放弃不变）vs 开始即移动（放弃回滚） | 确认采用方案 A：开始前预览顺延，完成时原子生效，中途放弃原排期不变 | 已决定并实施 |
| C-03 | “其他计划顺延”的算法（区间 $[T, D)$ 右移 +1 vs 全部后续 +1） | `ScheduleService` 与周末休息偏好 | 仅将 $[T, D)$ 内未开始计划右移 +1 天填补空位，还是把 $D$ 之后全部后推 | 确认采用方案 A：仅 $[T, D)$ 内未开始计划右移 +1 天，$D$ 之后计划保持不动 | 已决定并实施 |
| C-04 | 是否顺带纠偏手机上今天已落在 `12/02` 的真实记录 | `SeedDataService` 启动幂等迁移 | 是否加入严格限定 `521ADDE4`/`6ACCA7D9`/`AE8A04C4` 的一次性幂等纠偏迁移 | 确认采用方案 A：纳入一次性幂等纠偏迁移并保留确认来源审计链 | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `ScheduleView.swift`（`EarlyExecutionStartRequest`、`EarlyExecutionShiftBanner`、`EarlyExecutionStartSheet`）、`EditorialHomeViews.swift`、`TrainingDateMenuView.swift`、`DailyWorkoutBuilderView.swift`、`CardioWorkoutViews.swift` | `TrainingCoachUITests`（`testHomePlanWeekPreservesSavedDetailsAndSupportsLargeText`、`testEarlyFutureStrengthCompletionMovesToTodayAndShiftsPendingPlan`、`testEarlyFutureCardioCompletionMovesToTodayAndShiftsPendingPlan`）、`TrainingDateMenuUITests` | 已完成 |
| AC-02 | `ScheduleService.swift`（`EarlyExecutionShiftPlan`、`StagedEarlyExecutionShift`、`previewEarlyExecutionShift`、`stageEarlyExecutionShift`）、`WorkoutService.swift`（`finish` 原子顺延与回滚）、`CardioWorkoutService.swift`（`record` 显式提前完成与回滚）、`WellnessModels.swift`（`recordJumpRope` 显式提前完成、未来日期拦截与回滚）、`TrainingDateMenuService.swift` | `RegressionFixTests`（`testEarlyStrengthCompletionMovesToTodayShiftsIntervalAndUpdatesProgress`、`testEarlyStrengthMultiDayIntervalShiftAndAtomicRollbackOnCommitFailure`、`testEarlyCardioAndJumpRopeCompletionShiftIntervalAndRejectFutureTimestamps`、`testEarlyShiftEdgeCasesCrossYearDiscardedDraftInProgressDirectFutureRopeAndCompletedBike`）、`TrainingDateMenuTests`、`ConfirmedTrainingPlanTests` | 已完成 |
| AC-03 | `ActiveWorkoutView.swift`（提前完成后刷新首页至今天）、`TrainingDateMenuView.swift`（`showActive` 返回切至完成日 + 跨午夜跳绳时间处理）、`DailyWorkoutBuilderView.swift`（完成后自动关闭避免陈旧状态） | `RegressionFixTests`、`TrainingCoachUITests`、`TrainingDateMenuUITests` | 已完成 |
| AC-04 | `ScheduleService.swift`（`reconcileConfirmedEarlyBackSession20261201`）、`SeedDataService.swift` | `RegressionFixTests`（`testReconcileConfirmedEarlyBackSession20261201IsIdempotentPreservesAuditAndDefersActive`、`testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy`） | 已完成 |
| C-01 双向指针 | `docs/requirements/2026-11-30/161409_bug.md` | — | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-05 / 本地静态检查与工程可读（N01, N02） | `git diff --check` 无错、工程与 Scheme 可读 | `N01`、`N02` 退出码均为 0 | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N01.log`、`N02.log` | `N03` 后端不存在记 `NOT_RUN` |
| AC-05 / Python 脚本测试（N03B） | `scripts/tests` 全绿 | `Ran 84 tests in 2.999s — OK` | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N03B.log` | 84/84 通过 |
| AC-05 / Simulator App 构建（N04） | Simulator 编译通过 | `** BUILD SUCCEEDED **` | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N04.log` | 独立测试模拟器 `iPhone 17 Test` |
| AC-01~04 / 全量单元与服务测试（N05 + 同步复测） | 全部单元测试 0 失败（含 5 项新增提前执行/实库迁移回归测试） | 首轮 `N05` 629/631 通过（仅共享工作区中并行 `165635` 会话尚未落盘的 2 项配图别名红测失败）；待并行文件就绪后复跑全量 `FitnessAppTests`：**Executed 631 tests, 11 skipped, 0 failures**（`** TEST SUCCEEDED **`），含 `testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy` 实库副本通过 | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N05.log`、`/tmp/xfit-early-shift-unit-final.log` | 保留首轮 `N05` 原始记录不覆盖 |
| AC-01, AC-03, AC-05 / 模拟器全量 UI 测试（N06 + 定向复测） | 全部 16 个 UI 套件通过 | 首轮 `N06` 15/16 套件（220/222 用例）一次通过，全部提前执行新用例与 `TrainingDateMenuUITests`（24/24）均绿；`TrainingCoachUITests` 中 2 项无关手势/时序波动用例在隔离复测中 **2/2 通过**（`testBackCoreArtworkAcrossSavedAndCurrentPlan`、`testContinuousDatesStayCompleteAfterSlowReverseAndInertialScrollingAtLargestTextSize`） | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N06.log`、`/tmp/xfit-early-shift-ui-rerun.log` | 独立 `iPhone 17 Test` 测后已 `Shutdown`；主预览模拟器 `iPhone 17` 真实库全程未触碰 |
| AC-05 / 通用 iPhoneOS Release 构建（N07） | 无签名 `generic/platform=iOS` Release 编译通过 | `** BUILD SUCCEEDED **` | PASS | `artifacts/stage-validation/20261201-early-shift-nondevice/N07.log` | 无编译错误 |
| AC-02 / 独立正确性审查 | 无未解决 P0/P1；原子性、回滚与审计链核验通过 | 独立只读审查报告 **0 P0 / 0 P1 / 5 P2**；已闭环修复 4 项可落地的代码与边界问题（直接跳绳未来日拦截、跳绳跨午夜时间、构建页返回陈旧态、`WorkoutService.finish` 回滚卫生）并补齐跨年/放弃草稿/进行中/已完成单车等边界单测 | PASS | 独立审查 subagent `01401d0b-fcf7-412b-b775-82976838d917` | 全部原子性与审计链不变量已核验 |
| AC-06 / 真机覆盖安装（D00–D05） | 用户授权后执行 `scripts/xfit-stage-validation.sh device`（合并保留原 Build 104 `171936`） | 合并候选 `0.5.0 (105)` 先通过 640 项全量单测（0 失败），随后 `D00–D05` 全 PASS：`Edward_iPhone` 覆盖安装并启动成功，版本回读 `0.5.0 (105)` | PASS | `artifacts/stage-validation/20261201-early-shift-phone105/{results.tsv,D04.log,D05.log,device-app-readback.json}` | 禁止卸载或清容器；无 Build 104 回退 |
| AC-06 / 真机自动化（D07） | 按需授权执行 | 未启用 `XFIT_ALLOW_DEVICE_TESTS=1`，未执行 | NOT_RUN | `artifacts/stage-validation/20261201-early-shift-phone105/results.tsv` | — |
| AC-04, AC-06 / 活动 App Group 数据回读（D01–D02, D06A–C） | 装机前后核对核心表与原图守恒，并核实实机 `12/01–12/02` 纠偏 | SQLite `quick_check=ok`，9 张核心表（`81 / 510 / 2034 / 114 / 40 / 22 / 4 / 11 / 6`）与 9 张餐食原图安装前后 100% 守恒；安装启动后实库 WAL 回放确认 `6ACCA7D9`（背部）与 `521ADDE4`（会话）已迁回 `2026-12-01`（`adj_count=1`）、`AE8A04C4`（单车有氧）已顺延至 `2026-12-02`（`adj_count=1`）、`12/03` 椭圆机与 `12/04` 上肢综合保持原日 | PASS | `artifacts/stage-validation/20261201-early-shift-phone105/device-audit/pre-install-to-post-install.txt`、`outputs/stage-validation/20261201-early-shift-phone105/summary.md` | 实机实证迁回与顺延生效 |
| AC-06 / 真人体验验收（D09） | 真机安装后由本人勾选 `docs/X-Fit_真机人工测试清单.md` | 待本人实机打开核对 `12/01` 背部已完成、`12/02` 单车有氧及未来日提前开练入口 | BLOCKED_HUMAN | `outputs/stage-validation/20261201-early-shift-phone105/真机人工测试清单.md` | 不得以脚本或模拟器结果替代 |

## 已执行动作

- `2026-12-01 16:46 – 16:53`：只读核对 `2026-12-01 11:42:03` 手机快照与当前源码，定位日期归属与 `161409` `C-02` 冲突，提交需求确认单。
- `2026-12-01 16:53`：用户明确回复「全部确认开始修复」，正式创建本需求档案并补充 `161409_bug.md` 双向取代指针。
- `2026-12-01 16:59 – 17:33`：完成 `ScheduleService` 提前执行预览与原子区间顺延引擎、力量/有氧/跳绳三类服务接入、一次性 `2026-12-01/02` 幂等纠偏迁移（接入 `SeedDataService`）以及首页/日期菜单/单日构建/有氧与跳绳记录页预览与自动切回今天交互。
- `2026-12-01 17:34 – 19:40`：补充 5 项单元/实库隔离副本回归测试与 2 项端到端 UI 测试，更新 `homePlanWeek` UI 断言；独立只读审查回报 0 P0 / 0 P1 / 5 P2，随即将 4 项代码与边界测试改进全部落地。
- `2026-12-01 19:41 – 21:38`：在独立测试模拟器 `iPhone 17 Test` 上执行 `scripts/xfit-stage-validation.sh non-device`（`20261201-early-shift-nondevice`），并对首轮并行会话导致的 2 项无关配图单测及 2 项无关手势波动 UI 用例完成复测全绿（全量 631/631 单元测试 0 失败、16/16 UI 套件覆盖全绿、84/84 Python 测试全绿、通用 `iPhoneOS` Release 构建通过）；主预览模拟器 `iPhone 17` 真实数据核对未受污染。
- `2026-12-01 21:45 – 21:55`：获用户明确授权覆盖安装；先查验 `Edward_iPhone` 当前已装 `0.5.0 (104)`（`REQ-20261201-171936`），在隔离目录合并 Build 104 与根工作区全部已验证改动生成无回退 `0.5.0 (105)` 候选，复跑全量 `FitnessAppTests` 640/640（15 skipped, 0 failures）通过，随后执行统一真机入口 `scripts/xfit-stage-validation.sh device`（`20261201-early-shift-phone105`），`D00–D06C` 全绿，实时回读 `0.5.0 (105)`、9 张核心表与 9 张原图 100% 守恒，实库 WAL 回读确认 `2026-12-01` 背部训练归位与 `2026-12-02` 单车有氧顺延均已生效；需求状态更新为 **`真机待验收`**。

## 结果与遗留项

- **当前结论**：合并保留 Build 104 全部功能的 `0.5.0 (105)` 已安全覆盖安装到 `Edward_iPhone`，安装前后数据 100% 守恒，且实机首次启动已自动将今天的背部训练归位到 `12/01`、单车有氧顺延到 `12/02`，需求状态更新为 **`真机待验收`**（`D07` `NOT_RUN`、`D09` `BLOCKED_HUMAN`，未标 `GO`）。
- **遗留门禁与待授权项**：
  1. 请你在手机上打开「渐强」核对 `12/01` 背部已完成、`12/02` 单车有氧待练、以及未来日期的「提前开练 / 提前记录」体验（`D09 / BLOCKED_HUMAN`，人工清单见 [真机人工测试清单.md](../../../outputs/stage-validation/20261201-early-shift-phone105/真机人工测试清单.md)）。
  2. Git commit / 合并 `feat/plan-first-workout-defaults-20261201` 至 `main` 及主预览模拟器同步刷新（均待你另行确认指令后执行）。

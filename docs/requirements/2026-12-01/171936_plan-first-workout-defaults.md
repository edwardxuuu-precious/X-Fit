# 需求：开练默认对齐本次计划与口径配图统一

- 需求 ID：`REQ-20261201-171936`
- 创建时间：`2026-12-01 17:19:36 +0800`
- 最后更新：`2026-12-02 06:59:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 16:54:37 +0800`（建档于 `17:19:36 +0800`；Build 104 装机授权于 `21:08:58 +0800`；补修小项与统一版合入装机及真机单测授权于 `21:45:16 +0800` 及 `2026-12-02 06:53:48 +0800`）
- 用户确认摘要：`用户确认C-01（明确替代2026-11-02/11-09旧历史优先覆盖计划规则，改为日程开练优先带入本次计划、无计划值或临时加动作回退历史，并安全对齐已开未手改场次，保留开练后手改与已开始/完成组）与C-02（统一每侧列头及计划/训练页名称与配图映射）；随后追加确认修复7D5EC7DC命名统一、2项P2审查备注、合入根工作区本日全部并行改动并执行统一版0.5.0 (106)真机覆盖安装与D07A真机全量单测（不含Git提交或发布）。`
- 状态：`真机待验收`（统一版 `0.5.0 (106)` 已合入根工作区并通过独立合并审查、本地全量 642 单测/16 定向 UI、以及真机统一入口 `20261202-unified-phone106` 全程 `D00–D06C`、`D07A` 真机 642 单测 0 失败、`D07C` 正式包恢复与 `D08A–C` 含 WAL 全库 25 表 3,708 行及 9 原图 100% 守恒；仅剩 `D07B` 无线 UI 按停测规则记 `BLOCKED_ENV` 与 `D09` 真人体验验收）
- 关联需求：
  - 替代旧「日程开练时历史优先覆盖明确计划」规则（已建立双向指针）：[REQ-20261102-143438](../2026-11-02/143438_workout-recording-history-defaults.md)、[REQ-20261109-125335](../2026-11-09/125335_workout-inline-defaults.md)
  - 关联同日图示与说明同步：[REQ-20261201-165635](165635_exercise-artwork-display-name-sync.md)
  - 触发证据来源计划：[REQ-20261130-063242](../2026-11-30/063242_confirmed-upper-week-phone.md)（`12/02 背部专项＋二头＋核心 · 32组`）
- 目标版本/阶段：0.5.0 本地修复与独立模拟器验证（根工作区合入、主预览覆盖、真机安装与 Git 提交待并行会话落定及用户另行确认）

## 用户原始需求

> 为什么计划跟训练不一样，我刚开始，没修改过，他们应该是一样的呀，除非我开始训练后手动改了那才不用搞
> （附真机两张对比截图：「查看计划」中「死虫式」显示 `每侧数量 个` 10×4、「双滑轮高位下拉」显示哑铃占位图；「进行中」训练页中「死虫式」显示 `数量 个` 16×4、「双滑轮高位下拉」有器械配图、第 3 项显示「滑轮低位划船」）
>
> 确认

## 目标

1. 计划优先初始化：从日程开始训练（含菜单同步新增组、剩余计划替换、初始空组补填与恢复计划值）时，只要本次计划给出了明确目标（非数值负重单位有正次数，或数值负重单位有正重量/明确零重），初始实际输入值直接带入本次计划的重量、次数与单双侧口径（`actualEntrySource = .plan`），不再被上次历史记录覆盖；计划明确要求重量留空（备注含「重量待当天热身确定」「重量留空」）的组保持留空不造数；计划未给值（如重量 0 且策略 `.blank` 且未强制留空）或临时无配置加动作时回退兼容上次历史。
2. 安全对齐已开未改场次并严格保护手改记录：打开进行中训练时，对仍由旧规则自动填入（`actualEntrySource == .history`、`sourceHistorySetID != nil`）且未手改、未开始、未完成、无 RIR/PR/减组/休息/弹力带输入的组，若本次计划已有明确目标，安全对齐到计划值；开练后手动改过、已开始、已完成、已减组或合法历史回退行全部原样保留，历史已完成训练与原计划目标继续分离保留。
3. 统一单侧列头与口径展示：「进行中」训练页组表列头与大字号标签根据各组实际/目标 `repsSide` 判断单侧（包括 `.count` 如死虫式显示 `每侧数量 个`、`.kilogram` 如侧屈山羊挺身显示 `每侧次数`、`.second` 单侧显示 `每侧秒数 秒`，双侧保持 `秒数 秒`，混合组提供提示行），与「查看计划」一致；已完成行朗读摘要同步体现「每侧」。
4. 统一计划页与训练页的动作名称与配图映射：在不破坏 `(UUID, 完整名称)` 精确校验与已保存计划快照完整性的前提下，补齐 `11/30`–`12/04` 计划快照中 7 个动作的精确配图、动作说明及展示名别名，使「双滑轮高位下拉」「低位滑轮划船」「杠铃划船」「绳索弯举」等在「查看计划」与「进行中」显示一致的名称与准确图示。

## 非目标与边界

- 不修改已完成或已放弃的历史训练记录，不重算历史训练容量。
- 不修改已保存手机/主预览 SQLite 中的 `ZSCHEDULEDWORKOUT` 快照（保留 `scheduleIntegritySHA256` 完整性），不破坏共享 UUID 有氧动作（`B14AEC6E`）的名称分图约束。
- 不放宽 `ExerciseArtwork.Catalog` 的 `(UUID, 完整名称)` 精确查找，不做模糊匹配。
- 本轮不覆盖安装手机、不写入手机数据库、不执行 Git commit / tag / push；不覆盖并行会话在根工作区 `/Users/edward/Documents/ChatGPT/Fitness App` 中持有的未提交文件。

## 当前事实

- 基线提交：`e6d1504d`（0.5.0 Build 103）；完整实现与验证位于隔离 git worktree `/tmp/xfit-plan-first-defaults-20261201`（分支 `feat/plan-first-workout-defaults-20261201`，13 个文件 `+1001/-106`）。
- 根工作区当前有并行会话活跃改动（含 `WorkoutService.swift` 提前开练顺移、`ActiveWorkoutView.swift`、`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json`、`ExerciseDisplayNamesTests.swift`、`TrainingMetricsTests.swift` 及 `REQ-20261201-165635`、`REQ-20261201-204729`），因此按共享状态隔离原则暂未自动合入根工作区。
- 只读核对 2026-11-30 手机备份库与 Build 103 代码确认：`12/02` 整课 8 动作中有 7 个在旧规则下被历史覆盖；修复后全量 630 条单元测试、6 条定向 UI 测试与无签名 Release 构建在隔离 worktree 全部通过，独立 Pro 只读正确性审查给出 `PASS`（0 P0/P1）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 日程开练计划优先与回退规则 | P0 | UNIT/SERVICE/SIM-UI | 有明确计划值（含 `.count`/`.second`/`.bodyweight`/正 kg/明确 0 kg）时直接带入计划重量、次数与单双侧口径（`actualEntrySource = .plan`），不被上次历史覆盖；备注要求重量留空时保持留空（`.blank`）；无计划重量（`0 + .blank` 且未强制留空）或临时无配置加动作时可回退兼容历史 |
| AC-02 | 已开未改安全对齐与手改/已开始保护 | P0 | UNIT/SERVICE/SIM-UI | 进行中场次里未手改、未开始、未完成的自动历史预填行（`.history` + `sourceHistorySetID != nil`）在有明确计划目标时自动对齐计划且幂等；手改（`.manual`）、已开始、已完成、有 RIR/PR/休息/减组/弹力带或合法历史回退行全部原样保留，保存失败原子回滚；原计划与历史在 `ⓘ` 中分开保留 |
| AC-03 | 训练页单侧列头与口径一致 | P1 | UNIT/SIM-UI | 全组 `repsSide == .single` 的 `.count`（如死虫式）显示 `每侧数量 个`，`.kilogram` 单侧显示 `每侧次数`，`.second` 单侧显示 `每侧秒数 秒`（双侧保持原 `秒数 秒`）；混合单双侧显示明确提示行；大字号与完成摘要一致体现每侧 |
| AC-04 | 计划页与训练页名称与配图一致 | P1 | UNIT/STATIC | 11/30–12/04 计划快照中的 7 个动作在「查看计划」与「进行中」解析为同一展示名、同一准确图示与动作说明；继续严格保持 `(UUID, 完整名称)` 校验（改名/错误 UUID 返回 `nil`） |
| AC-05 | 本地构建、定向与回归验证及独立审查 | P0 | STATIC/UNIT/SIM-UI/GENERIC-BUILD | 红灯复现、全量单元测试、定向独立模拟器 UI 测试、无签名 `iPhoneOS` Release 构建与独立正确性审查全部通过 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 旧规则 [REQ-20261102-143438](../2026-11-02/143438_workout-recording-history-defaults.md) & [REQ-20261109-125335](../2026-11-09/125335_workout-inline-defaults.md)（有历史时上次实际覆盖本次计划） vs 本次诉求（刚开练未手改应与计划一致，仅保留开练后手改） | `WorkoutInitialActual`、`WorkoutService.start`/`backfillInitialBlankActuals`/`syncMenu`/`insertExercise`/`restorePlanDefaults` 及已开未改对齐 | 是否明确替代旧历史优先覆盖计划规则，并对已开未改场次自动对齐 | 用户回复「确认」，明确替代旧规则并安全对齐已开未改场次，保留手改与已完成组；已完成双向指针标注 | 已确认 |
| C-02 | 是否同批修复单侧列头与计划/训练名称配图差异 | `ActiveWorkoutView` + 资源映射表 | 是否合并在同一需求内一并修复 | 用户回复「确认」，合并修复 | 已确认 |
| C-03 | 同日并行会话在根工作区修改 `WorkoutService.swift`、`ActiveWorkoutView.swift`、`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json` 等重叠文件 | 根工作区合入边界 | 隔离开发并等待并行会话落定后再三方合入，不覆盖他人未提交改动 | 按共享状态隔离原则保存在独立 worktree `/tmp/xfit-plan-first-defaults-20261201`，待并行会话稳定后合入 | 已核对 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01, AC-02 | `MuscleCoverageService.swift`（`WorkoutInitialActual.Selection`、`allowsHistoryFallback`、`planFallback`）、`WorkoutService.swift`（`start`、`backfillInitialBlankActuals`、`alignUntouchedHistoryActualsToPlan`、`insertExercise`、`syncMenu`、`restorePlanDefaults`）、`ActiveWorkoutView.swift`（`prepareWorkoutView`） | `WorkoutRecordingDefaultsTests`、`PyramidHistoryTests`、`ScheduleAndDataTests`、`ConfirmedTrainingPlanTests`、`TrainingExperienceUITests` | 已验证（隔离 worktree） |
| AC-03 | `ActiveWorkoutView.swift`（`ActiveWorkoutSetColumns`、`SetLogRow` 大字号与 `completedSummary`） | `TrainingMetricsTests`、`TrainingExperienceUITests`、`FitnessAppUITests/testIsometricWorkoutRecordsOneSecondsFieldAndCompletedSummary` | 已验证（隔离 worktree） |
| AC-04 | `ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json`、`personal-exercise-display-names.json` | `ExerciseDisplayNamesTests`、`TrainingMetricsTests` | 已验证（隔离 worktree） |
| 双向指针 | `143438_workout-recording-history-defaults.md`、`125335_workout-inline-defaults.md` | 人工与 `git diff` 核对 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01, AC-04 / 红灯复现（改前基线 `e6d1504d`） | 新增断言在改前源码上按预期红灯 | 计划优先/留空 2 用例 exit 65（16 fails，含 `[16,16,16,16] != [10,10,10,10]`、`[25,26,27,28] != [30,35,40,45]`、`[25,26] != [0,0]`）；快照别名 1 用例 exit 65（3 fails，含 `史密斯平卧推 != 史密斯卧推`、`nil UIImage`） | PASS（预期红灯） | 实现子任务 `afc7073e` 实跑日志 | 证明测试有效捕捉旧缺陷 |
| AC-01..04 / 静态检查与独立正确性审查 | `git diff --check` 0 错、JSON 0 重复、独立审查 0 P0/P1 | `git diff --check` exit 0；JSON 校验 exit 0（309 唯一图示键、200 说明项、81 展示名/101 `rawNames`）；独立 Pro 只读审查 `0f37cede` 给出 `PASS`（0 P0/P1，仅 2 条非阻塞 P2 备注） | PASS | `0f37cede` 审查报告、直接 `git diff --check` | 未放宽 `(UUID, 完整名称)` 规则 |
| AC-01..04 / 全量单元与服务测试 | `FitnessAppTests` 全绿且末次改动后 6 个核心测试类全绿 | 全量 `FitnessAppTests` exit 0（630 tests, 0 failures, 11 skipped）；末次 UI fixture 改动后复跑 6 个核心单测类 exit 0（266 tests, 0 failures, 0 skipped） | PASS | 隔离临时模拟器 `XFit-PlanFirst-Unit`（用完已销毁） | `-derivedDataPath /tmp/xfit-plan-first-dd` |
| AC-01..03 / 独立模拟器定向 UI 测试 | 计划优先、手改保留、每侧列头、合法历史回退及双侧 `秒数 秒` 全绿 | 6 条 UI 用例 exit 0（6 tests, 0 failures, 0 skipped，含新用例 `testPlanFirstStartUsesPlanOverHistoryPreservesManualEditAndShowsPerSideHeader` 与 `testIsometricWorkoutRecordsOneSecondsFieldAndCompletedSummary`） | PASS | 隔离临时模拟器（用完已销毁） | 未触碰主预览模拟器 `iPhone 17` |
| AC-05 / 通用 iPhoneOS Release 构建 | 无签名 `generic/platform=iOS` Release 编译成功 | `** BUILD SUCCEEDED **`, exit 0 | PASS | `xcodebuild -configuration Release CODE_SIGNING_ALLOWED=NO` | 非签名/安装证明 |
| 根工作区合入 / 主预览实屏复核 | 并行会话落定后三方合入并重跑验证 | 暂未执行（根工作区当前有并行会话改动重叠文件） | NOT_RUN | `git status`（2026-12-01 20:47） | 避免覆盖他人未提交工作 |
| 真机覆盖安装与数据守恒（`D00–D06C`，Run ID `20261201-plan-first-phone104`） | 经用户 21:08 授权执行 `scripts/xfit-stage-validation.sh device`（`XFIT_ALLOW_DEVICE_INSTALL=1 XFIT_ALLOW_DEVICE_TESTS=0`） | `D00–D04` 与 `D06A–D06C` 全 PASS：`Edward_iPhone` 保留数据覆盖安装成功，实时回读 `0.5.0 (104)`；安装前后 9 张核心表与全库 25 表（`3,708 -> 3,708` 行，81 场 / 510 动作 / 2,034 组 / 114 日程 / 40 餐 / 22 身体记录 / 4 跳绳 / 11 偏好 / 6 计划）及 9 张餐食原图 SHA256 100% 一致；首次 `D05` 自动拉起因构建期间锁屏返回 `Locked`（保留原 FAIL 不改写）；`21:42` 解锁后补测 `devicectl device process launch` 成功（exit 0，PID `25934` 存活，版本 `0.5.0 (104)`），启动后含 WAL 回读 `quick_check=ok`、25 表 `3,708 -> 3,708` 行、活跃动作 `203 -> 203`、9 张原图 100% 守恒 | PASS（首轮 `D05` 锁屏原 FAIL 保留；解锁后拉起与启动后守恒全 PASS） | `outputs/stage-validation/20261201-plan-first-phone104/summary.md`、`artifacts/stage-validation/20261201-plan-first-phone104/{D05.log,device-launch-retry.json,device-app-readback-retry.json,post-launch-copy.json}` | 未卸载、未清容器；实机本周日程交叉核对 `12/04` 8/8 全绿、`12/02` 8/8 图示/说明/计划优先命中 |
| 统一版 `0.5.0 (106)` 根工作区合入、独立审查与本地验证 | 无冲突合并 `171936` + 3 项小修（`7D5EC7DC`、`bandResistanceInput`、`.meter`）与根工作区 4 项并行需求，全量本地验证通过 | `git diff --check` exit 0；`scripts/tests` `84/84` PASS；真实手机日程 `>= 2026-11-30` 36/36 `0 mismatches`；独立模拟器全量 `FitnessAppTests` `642 executed, 631 passed, 11 skipped, 0 failures`；定向 UI `16 executed, 14 passed, 2 skipped, 0 failures`；无签名 Release `BUILD SUCCEEDED`；独立 Pro 审查 `a086d7ff` 返回 `PASS`（0 P0/P1） | PASS | [阶段固化测试计划.md](../../releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md) | 26/26 并行改动文件 100% 保留 |
| 统一版 `0.5.0 (106)` 真机覆盖安装、`D07A` 真机全量单测与数据守恒（Run ID `20261202-unified-phone106`） | 经用户授权执行 `scripts/xfit-stage-validation.sh device`（`XFIT_ALLOW_DEVICE_INSTALL=1 XFIT_ALLOW_DEVICE_TESTS=1 XFIT_ALLOW_DEVICE_UI_TESTS=0`） | 全流程 exit 0：`D00–D06C` 全 PASS；`D07A` 真机全量单元测试 `642 executed, 16 skipped, 0 failures`（`TEST SUCCEEDED`）；`D07C` 恢复正式 Release 并拉起回读 `渐强 0.5.0 (106)`（PID `26780` 存活）；`D08A–C` 与含 WAL 全库 25 表 `3,708 -> 3,708` 行、活跃动作 `203 -> 203`、9 张原图 SHA256 100% 守恒，且实库确认「室内单车骑行」更名迁移生效 | PASS | `outputs/stage-validation/20261202-unified-phone106/summary.md`、`artifacts/stage-validation/20261202-unified-phone106/{D07A.log,D07C.log,device-final-app-readback.json,device-audit/pre-install-to-post-tests.txt}` | 未卸载、未清容器 |
| 真机全量 UI 测试（`D07B`） | 按无线 DTX `exit 74` 停测规则显式置 `XFIT_ALLOW_DEVICE_UI_TESTS=0` | `BLOCKED_ENV`（未执行，不计为通过） | BLOCKED_ENV | `outputs/stage-validation/20261202-unified-phone106/summary.md` | 不冒充 PASS |
| 真人体验验收（`D09`） | 本人在真机打开核对后填写人工清单 | 等待本人真机上手体验确认 | BLOCKED_HUMAN | `outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md` | 不冒充 PASS |

## 已执行动作

- `2026-12-01 16:46–16:53`：只读核对源码与 11/30 手机备份库，定位 3 类差异根因并提交需求确认单。
- `2026-12-01 16:54`：用户回复「确认」；`17:19` 正式建档并创建隔离 worktree `/tmp/xfit-plan-first-defaults-20261201`（分支 `feat/plan-first-workout-defaults-20261201`）。
- `2026-12-01 17:34–19:54`：在隔离 worktree 完成红灯复现、生产代码与资源修改、全量单元测试（630/630）、定向 UI 测试（6/6）、复跑核心单测（266/266）、JSON 校验及无签名 iPhoneOS Release 构建，并销毁临时模拟器。
- `2026-12-01 20:18–20:49`：主控人工审阅完整生产 diff，独立 Pro 只读审查给出 `PASS`（0 P0/P1），在 `REQ-20261102-143438` 与 `REQ-20261109-125335` 补写双向替代指针，并回写本需求文档。
- `2026-12-01 21:08–21:44`：完成隔离 worktree `0.5.0 (104)` 覆盖安装、解锁后实机拉起与启动后含 WAL 25 表守恒验证。
- `2026-12-01 21:45–22:23`：应用户追加要求修复 `7D5EC7DC` 统一为「哑铃锤式弯举」、补齐 `bandResistanceInput` 编辑标记与 `.meter` 每侧回归单测，并无冲突合入根工作区与本日全部 4 项并行需求整合为统一版 `0.5.0 (106)`；通过本地全量 642 单测、16 定向 UI、84 Python 测试、36/36 手机日程交叉核对及独立 Pro 审查 `PASS`。
- `2026-12-02 06:54–06:58`：手机解锁后在根工作区执行统一真机入口 `scripts/xfit-stage-validation.sh device`（Run ID `20261202-unified-phone106`，`XFIT_ALLOW_DEVICE_INSTALL=1 XFIT_ALLOW_DEVICE_TESTS=1 XFIT_ALLOW_DEVICE_UI_TESTS=0`），全程 exit 0 完成 `D00–D06C`、`D07A` 真机全量 642 单元测试（16 skipped, 0 failures）、`D07C` 恢复正式 Release 包 `0.5.0 (106)` 并拉起（PID `26780` 存活）以及 `D08A–C` 和含 WAL 全库 25 表 3,708 行及 9 张餐食原图 100% 守恒验证。

## 结果与遗留项

- 当前结论：统一版 **`0.5.0 (106)`** 已安全合入根工作区并完成真机覆盖安装、`D07A` 真机 642 项全量单元测试（0 失败）、测试后正式包恢复及安装前到测试后全库 25 表 3,708 行与 9 张原图 100% 守恒验证，状态为 `真机待验收`（阶段计划见 [阶段固化测试计划.md](../../releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md)）。
- 遗留门禁：
  1. `D07B`（无线真机 UI 测试）按既往 DTX `exit 74` 停测规则记为 `BLOCKED_ENV`，不计通过；
  2. `D09`（真人真机体验验收）为 `BLOCKED_HUMAN`，待你在手机上实机体验后确认 [真机人工测试清单.md](../../../outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md)；
  3. 本轮未执行 `git commit` / `git tag` / `git push` 及主预览模拟器同步刷新，待你另行确认指令后执行。

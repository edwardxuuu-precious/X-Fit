# 需求：渐强App全量瘦身（资源、导航与架构减负）

- 需求 ID：`REQ-20261130-071816`
- 创建时间：`2026-11-30 07:18:16 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-11-30 07:17:44 +0800`
- 用户确认摘要：确认全量瘦身 1+2+3：C-01 正式废弃内置周教练、C-02A 保留极简手动加练、C-03 删除 XFitShareExtension 及 EquipmentRecognitionBackend、C-04B 批量转 HEIC 压缩 143 张动作图、C-05B 验证通过后立刻安排真机覆盖安装
- 状态：`真机待验收`
- 关联需求：取代以下需求中的内置周教练部分并建立双向指针：`docs/requirements/2026-11-16/220715_coach-32sets-bentover-pulldown.md`、`docs/requirements/2026-11-17/080829_auto-coach32-runtime.md`、`docs/requirements/2026-11-17/090609_weekly-plan-flow-ui.md`、`docs/requirements/2026-11-20/201731_week-exception-reconfirmation.md`、`docs/requirements/2026-11-23/115626_pr-only-rir-goal-coaching.md`、`docs/requirements/2026-11-23/131958_weekly-plan-scheduled-overview.md`；并按 `C-06` 选 B 合并 [REQ-20261130-071853](071853_ui-standards-training-batch1.md) 的 9 个共享训练 UI 文件
- 目标版本/阶段：0.5.0（Build 99 初装；Build 100 恢复训练首页原动感视觉并覆盖更新）

## 用户原始需求

> 这个App应该如何瘦身比较合适
> 1+2+3都做
> 是，正式废弃内置周教练
> 临时力量加练怎么处理？A（推荐）：保留极简手动选动作+设组数页（约 250 行），删除肌群恢复与自动推荐引擎；
> 删除，简化签名与打包）
> 本轮直接批量转 HEIC 或量化 PNG8 再压掉约 8 MB。
> 验证通过后立刻安排真机覆盖安装。

## 目标

- 清理 10 张死图（10.86 MB）、缩放 3 张超标分辨率图片、批量将 143 张个人动作图示转为 HEIC 并删除 `MuscleMapBase`、`ExternalExerciseCatalog.json` 及 `ExerciseTechniqueCatalog.json` 中 1,218 条外部动作说明，保留 187 条个人动作说明与全部个人动作图示。
- 底部导航由 5 Tab 收缩为 4 Tab（训练 / 饮食 / 进展 / 我的），移除“工具” Tab（`ToolsView`、`WellnessAgentService`）、死页面（`TodayView`、`ProfileView`、`Legacy*`、`WorkoutHeroKind`）、旧饮食入口（`NutritionHomeView`、`NutritionView` 宏量看板）、旧统计入口（`StatsView`、`MuscleCoverageView`）以及 13 周减脂周期界面（`GoalHomeView`、`Features/FatLoss/`）。
- 下线 App 内置整周自动教练与 32 组自动编排引擎（`CoachWeekView`、`CoachWeekService`、`Coach32Planner`、`TrainingCoachViews`、`TrainingReviewView`），同时保留并解耦外部确认单日计划同步通道（`ConfirmedDailyTrainingPlanService` + `MealExchangeService`）。
- 保留极简版手动临时力量加练页（选动作 + 设组数/重量/次数），移除肌群恢复打分与自动推荐引擎（`WorkoutRecommendationService`）。
- 删除无后端器械拍照识别（`EquipmentRecognitionSheet`/`Service` 与 `EquipmentRecognitionBackend/`）、外部开源动作库 UI/JSON、动作名称审核页（`ExerciseTerminologyReviewView`/`Service`）及 `XFitShareExtension` target。
- 将 `RootView.swift` 内 `#if DEBUG` UI 测试夹具剥离到独立 Debug 测试夹具文件，并清理已执行完毕的一次性历史数据补录入口。
- 同步精简并修复单测与 UI 测试，更新 `project.yml` 并重新生成 `FitnessApp.xcodeproj`，通过全量 `non-device` 验证与主模拟器真实数据验证后执行真机覆盖安装与全表数据守恒验证。

## 非目标与边界

- 保留 `FitnessAppApp.swift` 中的全部 25 个 SwiftData `@Model` 表定义，不做 schema 删表迁移，确保真机 3,607 条历史记录与 `DataExportService` 25 表 JSON 备份/非覆盖恢复完全兼容。
- 保留全部高频核心功能：训练首页连续日期条与当天卡片、训练执行录制（含逐组输入、器械辅助引体、弹力带阻力、常规训练隐藏 RIR、训练中增减/替换/排序动作、组间休息计时与通知）、已保存计划查看与编辑（含单场改期、两日互换、排序与组数调整）、日程与历史（含手动补录与 CSV 导入导出）、新版拍照记餐/手动记餐/周回顾、新版进展仪表盘与身体记录、个人 204 动作库与 187 条个人动作做法说明、跳绳快捷记录、Apple Watch 骑行同步、Apple Health 同步、训练偏好只读回看、外部确认单日计划同步通道。
- 不修改或裁剪 `.git` 历史和 `outputs/` 历史归档，不自动执行 `git commit` / `git tag`。
- 真机覆盖安装严格禁止卸载 App 或清空容器。

## 当前事实

- 瘦身前主工程 `FitnessApp/` 共 122 个 Swift 文件、62,300 行代码；`FitnessApp/Resources/` 共 30.68 MB（`Assets.xcassets` 28.33 MB + 5 份 JSON 2.35 MB）；另含 `XFitShareExtension/` target 与 `EquipmentRecognitionBackend/`（含 13 MB `node_modules`）。
- 2026-11-30 真机回读 `outputs/training-plan/2026-11-30-upper-week/conservation.json` 显示 25 表共 3,607 条记录与 9 张餐食原图；其中喝水、久坐、减脂计划餐单、减脂每日打卡、减脂周复盘 5 张表均为 0 条。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 死图清理、超标图缩放、143 张个人动作图示批量转 HEIC、外部动作库与外部做法说明剥离，个人 187 条动作说明与 143+8 张个人动作图示可正常加载 | P0 | UNIT / SIM-UI | `FitnessApp/Resources` 体积由 30.68 MB 降至 9 MB 以下；计划、训练和动作详情页图示与说明渲染正常 |
| AC-02 | 底部导航收敛为 4 Tab（训练 / 饮食 / 进展 / 我的），死页面、工具 Tab、旧饮食页、旧统计/减脂周期页、内置周教练、器械识别、外部动作库、术语审核与 Share Extension 已清除，极简手动加练可用 | P0 | SIM-UI | 4 个 Tab 切换正常，所有保留入口点击无白屏/崩溃，临时手动加练可保存并开始训练 |
| AC-03 | 25 张 SwiftData 表定义完整保留，真机真实数据副本（3,607 条记录 + 9 张原图）在主模拟器直接载入，JSON 备份恢复与外部确认单日计划同步通道正常 | P0 | UNIT / SERVICE / SIM-UI | 备份/恢复与单日确认同步单测通过；主模拟器载入真实数据零报错、记录数守恒 |
| AC-04 | `project.yml` 移除 `XFitShareExtension` 并重新生成 `FitnessApp.xcodeproj`，移除废弃测试后执行完整 `non-device` 验证 | P0 | NON-DEVICE | `scripts/xfit-stage-validation.sh non-device` 全部必测项 `PASS`（`N03` 因后端移除记 `NOT_RUN`） |
| AC-05 | 覆盖安装至真机并完成数据守恒回读（不卸载、不清容器） | P0 | DEVICE-INSTALL / DEVICE-DATA | 安装前备份与 `quick_check` 通过，签名 Release 覆盖安装成功，无参数冷启动正常，新版本号回读正确，安装前后 25 表原记录与 9 张原图逐字段一致 |
| AC-06 | 6 份被取代的内置周教练需求文档完成双向指针回写，本需求档案记录完整实现映射与实测证据 | P1 | DOC-AUDIT | 双向指针完整，状态按实际验证进度更新（真人体验未填前不标 `GO`） |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次下线内置周教练 vs 2026-11-16 至 11-23 期间 6 份 `真机待验收` 教练需求 | 废弃 App 内置整周自动教练与 32 组自动编排 UI/引擎，保留俯身直臂下拉、常规隐藏 RIR 和外部同步通道 | 是否正式取代/废弃内置周教练规则并建双向指针 | 是，正式废弃内置周教练 | 已决定 |
| C-02 | 临时力量加练入口 vs 删除 1,935 行 `DailyWorkoutBuilderView` | 影响首页与日程“添加力量训练”入口 | 保留极简手动选动作页还是彻底移除 | 选 A：保留极简手动选动作 + 设组数页（删除肌群恢复与推荐引擎） | 已决定 |
| C-03 | `XFitShareExtension` 与 `EquipmentRecognitionBackend` 去留 | 影响 Xcode target 数量、真机签名复杂度及 `stage-validation` N03 | 是否删除 Share Extension 与无服务器后端目录 | 删除，简化签名与打包 | 已决定 |
| C-04 | 143 张个人动作图示 PNG 压缩策略 | 影响包体大小（再省约 8 MB）与图片编码格式 | 仅缩超标图还是本轮直接批量转 HEIC / PNG8 | 选 B：本轮直接批量转 HEIC 压掉约 8 MB | 已决定 |
| C-05 | 本轮验证与交付终点 | 决定是否在本地全绿后立即覆盖安装真机 | 本地+模拟器验收后停步还是立即安排真机覆盖安装 | 选 B：验证通过后立刻安排真机覆盖安装 | 已决定 |
| C-06 | 并发需求 [REQ-20261130-071853 UI 风格规范固化与训练模块逐页优化](071853_ui-standards-training-batch1.md) 在 07:20–07:27 与本瘦身需求同时修改了 9 个共享训练 UI 文件（`EditorialHomeViews.swift`、`AppTheme.swift`、`ScheduledPlanEditor.swift`、`ScheduleView.swift`、`TrainingDateMenuView.swift`、`ActivePlanRemainingEditor.swift`、`ActiveWorkoutView.swift`、`CardioWorkoutViews.swift`、`TrainingExerciseHeader.swift`），且该需求明确“未逐页核验前不安装真机”；另 [REQ-20261130-071545](071545_cardio-natural-naming-phone98.md) 已于 07:25 将 Build 98 覆盖安装到手机（25 表增至 3,623 行） | ① 直接从此工作树构建安装真机会把未核验的 28 页 UI 改版一并带入手机；② `EditorialHomeViews.swift:1121` 存在并发改版引入的 `.frame(width: 48, minHeight: 50)` 编译错误；③ 本次真机版本号需改为 Build 99（不能复用 98） | 请决定这 9 个共享 UI 文件的处理方式：A（推荐）先将 071853 的 9 个文件 UI 改动备份为独立 patch 后还原至精简基线，纯瘦身验证通过并覆盖安装 Build 99 到真机后，再在瘦身后的 4 Tab 新基线上继续 071853；B 修复该处编译错误并将 071853 的 UI 改版与本次瘦身合并验证后一并安装 Build 99（需确认放行未逐页截图核验的 UI 改动上真机） | 选 B：保留 9 个共享 UI 文件改版、修复编译错误并合并验证后覆盖安装 Build 99 到真机 | 已决定 |
| C-07 | 真机 Build 99 体验反馈：`071853` 在 `EditorialHomeViews.swift` 中移除 124pt 斜切荧光绿 `SprintTrainingEmblem`、改为左对齐灰框与纯黑按钮后，用户反馈训练首页显得呆板（与 `071853` C-02 冲突） | 影响训练首页 `TR-01` 视觉呈现，需明确是否回退 `TR-01` 并保留其余瘦身及二级页改动 | A 仅恢复训练首页原动感视觉（斜切荧光绿徽标、居中斜体大数字、深黑＋荧光绿操作栏）；B 回退 `071853` 全部 8 个文件 UI 改版；C 保留 Build 99 | 2026-11-30 13:38 用户明确选 A：仅恢复训练首页原动感视觉，保留全部瘦身成果与其余二级页改动，验证后覆盖安装 Build 100 | 已决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `FitnessApp/Resources/Assets.xcassets`（删 11 组死图、`BrandMark` 缩至 168x168 HEIC、`SavedPlanExerciseAtlas` 转 HEIC、143 张动作图批量转 HEIC）、删 `ExternalExerciseCatalog.json`、精简 `ExerciseTechniqueCatalog.json` | `TrainingMetricsTests`（217 项图示全加载）、资源与 `Assets.car` 实测（30.68 MB -> 3.44 MB，`Assets.car` 3.29 MB） | 已验证 |
| AC-02 | `RootView.swift`、`EditorialHomeViews.swift`（4 Tab、去工具/周教练/旧页、修 `TrainingDateScroller` 回前台选中刷新与卡片状态对齐）、`DailyWorkoutBuilderView.swift`（极简手动加练）、`TrainingExerciseHeader.swift`（大字号底部安全区保存按钮）、`ExerciseExplanationView.swift`、`ExerciseCatalogService.swift`、`MealRecordingHomeView.swift`、`ProgressDashboard.swift`、`AppSettingsView.swift`、`HistoryView.swift`、`PlanView.swift`、`ActiveWorkoutView.swift`、`ExercisePickerSheet.swift`；删除 `Features/Today`、`Features/Profile`、`Features/Stats`、`Features/FatLoss`、`XFitShareExtension`、`EquipmentRecognitionBackend` 及内置教练/识别/外库/术语源码 | `FitnessAppUITests` 全量 215 项（含 4 Tab 导航、手动加练、大字号与动作说明） | 已验证 |
| AC-03 | `FitnessAppApp.swift`（保留全部 25 个 SwiftData `@Model`）、`DataExportService.swift`（25 表无损 JSON 备份/非覆盖恢复）、`ConfirmedDailyTrainingPlanService.swift`（外部单日确认同步解耦）、`MealExchangeService.swift` | `FatLossBackupTests`、`ConfirmedTrainingPlanTests`、`MealExchangeServiceTests`、`scripts/tests` 78 项、主模拟器 `iPhone 17` 25 表 3,664 行真实数据核验 | 已验证 |
| AC-04 | `project.yml`（移除 `XFitShareExtension`、`CURRENT_PROJECT_VERSION: 99`）、`FitnessApp/Info.plist`、`FitnessApp.xcodeproj`、`FitnessAppTests/`（28 文件）、`FitnessAppUITests/`（14 文件） | `scripts/xfit-stage-validation.sh non-device`（Run ID `20261130-app-full-slimming-r2`）+ 防休眠复跑 `testSavedPlanIllustratedCards` | 已验证 |
| AC-05 | Build 99（`0.5.0 (99)`）真机签名 Release 构建、保留数据覆盖安装与冷启动回读 | `scripts/xfit-stage-validation.sh device`（Run ID `20261130-app-full-slimming-device99`）+ `full-25table-conservation.json` | 真机已装，待人工验收 |
| AC-06 | 6 份被取代周教练需求双向指针回写与本档案收口 | 文档核查 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01..04 / 静态检查与构建 | N01 diff、N02 工程、N04 Simulator 构建通过 | N01/N02/N04 全部通过；主工程 Swift 由 122 文件 62,300 行降至 91 文件 40,359 行，资源由 30.68 MB 降至 3.44 MB | PASS | `artifacts/stage-validation/20261130-app-full-slimming-r2/results.tsv` | N03 因后端已删除记 `NOT_RUN` |
| AC-01..04 / 单元与脚本测试 | N03B 与 N05 全量通过 | N03B 78/78 通过；N05 `FitnessAppTests` 582/582 通过（11 跳过，0 失败） | PASS | `artifacts/stage-validation/20261130-app-full-slimming-r2/N03B.log`、`N05.log` | 含 217 项 HEIC 图示、25 表备份、单日同步与有氧命名 |
| AC-01..04 / 模拟器全量 UI | N06 全量通过 + 主模拟器真实数据预览 | N06 r2 通过 214/215（11 跳过），唯一失败 `testSavedPlanIllustratedCards` 为系统休眠 218s 事件超时，同一 r2 构建在 `caffeinate` 下 31.2s 复跑通过；主预览模拟器 `iPhone 17` 载入 12:22 实时快照 25 表 3,664 行 + 9 图零报错、逐字段一致 | PASS | `artifacts/stage-validation/20261130-app-full-slimming-r2/N06.log`、`primary-sim-real-data-verified.png`、`outputs/simulator-real-data/20261130-122250/result.json` | 隔离测试模拟器已销毁，主预览保持真实数据 |
| AC-04 / 通用 iPhoneOS 构建 | N07 Release 无签名构建通过 | `xcodebuild` generic iPhoneOS Release 构建通过 | PASS | `artifacts/stage-validation/20261130-app-full-slimming-r2/N07.log` | 无警告无报错 |
| AC-05 / 真机覆盖安装 | D00–D05 签名构建、不卸载覆盖安装、启动与版本回读 | D00–D05 全通过；真机签名 Release `.app` 32.14 MB（`Assets.car` 3.29 MB，无 Share Extension），entitlements 保留 `group.com.edward.FitnessApp` 与 HealthKit，覆盖安装并启动后回读 `渐强 0.5.0 (99)` | PASS | `artifacts/stage-validation/20261130-app-full-slimming-device99/results.tsv`、`D04.log`、`device-app-readback.json` | 未卸载、未清容器 |
| AC-05 / 真机自动化 | 按真机自动化策略执行 | 按既定暂停规则未开启 `XFIT_ALLOW_DEVICE_TESTS` | NOT_RUN | `artifacts/stage-validation/20261130-app-full-slimming-device99/results.tsv` | D07 记 `NOT_RUN` |
| AC-05 / 活动 App Group 数据回读 | 25 表原记录与 9 张原图逐字段守恒 | D06A/B/C 通过；额外全表 SHA256 核对证实安装前后 25 表共 3,664 条记录与 9 张餐食原图逐行逐字节 100% 一致 | PASS | `artifacts/stage-validation/20261130-app-full-slimming-device99/full-25table-conservation.json` | `quick_check=ok` |
| AC-05 / 真人体验验收 | 本人在真机自然使用后填写 | 待真人在手机上体验 4 Tab、手动加练、HEIC 图示与 `071853` 新训练样式 | BLOCKED_HUMAN | `outputs/stage-validation/20261130-app-full-slimming-device99/真机人工测试清单.md` | 不由脚本代填，不标 `GO` |

## 已执行动作

- 2026-11-30 07:18：创建正式需求档案并回写用户确认的 C-01 至 C-05 决定。
- 2026-11-30 07:19–07:20：完成资源瘦身（`FitnessApp/Resources` 由 30.68 MB 降至 3.44 MB，降幅 88.8%：删 11 组死图 12.74 MB、143 张动作图示 PNG 转 HEIC 由 13.05 MB 降至 2.13 MB、`SavedPlanExerciseAtlas` 转 HEIC 保留 1774x887 由 987 KB 降至 230 KB、`BrandMark` 缩至 168x168 由 794 KB 降至 2.8 KB、删 `ExternalExerciseCatalog.json` 1.53 MB、`ExerciseTechniqueCatalog.json` 剥离 1,218 条外部说明由 753 KB 降至 165 KB 并保留 Build 98 新增的 187 条个人说明与别名）。
- 2026-11-30 07:21–07:32：剥离共享组件，解耦 `ConfirmedDailyTrainingPlanService` 与 `DataExportService`（保留 25 表无损备份/非覆盖恢复），删除全部第 1+2+3 批废弃模块、`XFitShareExtension` 及 `EquipmentRecognitionBackend`，将 `RootView` 缩为 4 Tab 并分离 `#if DEBUG` 测试夹具，重写极简手动 `DailyWorkoutBuilderView`，删除 12 个废弃单测与 3 个废弃 UI 测试并重新生成 `FitnessApp.xcodeproj`。主工程 Swift 源码由 122 文件 62,300 行降至 91 文件 40,359 行（-35.2%）。
- 2026-11-30 07:33–07:54：发现并发需求 `REQ-20261130-071853` 写入 9 个共享训练 UI 文件并上报冲突 `C-06`；用户拍板选 B（保留 9 文件改版、修复编译错误、合并验证并按 Build 99 安装真机）。
- 2026-11-30 07:55–12:18：修复 4 项单测与 6 处真实代码问题（含 `TrainingDateScroller` 回前台日期条选中态不刷新、`TrainingRecordLayout` 大字号底部保存按钮可达性、训练卡片状态间距、动作双语搜索与 `Seated Dip` 副标、未关联动作说明文案及 `WorkoutExerciseOrderSheet` 残留菜单跳转），补齐 6 份被取代周教练需求的双向指针；完成 `non-device`（r2）与防休眠复跑，582 项单测、78 项脚本测试、215 项 UI 测试与通用 iPhoneOS Release 构建全部通过。
- 2026-11-30 12:21–12:25：销毁隔离测试模拟器；通过 `scripts/xfit-refresh-simulator-from-phone.py` 以 12:22 实时只读手机快照刷新主预览模拟器 `iPhone 17` 并核验 25 表 3,664 行 + 9 图零漂移；随后在真机解锁状态下通过 `scripts/xfit-stage-validation.sh device` 完成 Build 99 签名 Release 覆盖安装、冷启动回读（`0.5.0 (99)`）及安装前后 25 表 3,664 行 + 9 张餐食原图全字段 SHA256 守恒核对。
- 2026-11-30 13:38–13:53：按用户对真机首页观感的反馈与确认（`C-07` 选 A），将 `EditorialHomeViews.swift` 还原为原训练首页动感视觉（保留 4 Tab、回前台日期条刷新修复、`entryStatus` 顶部对齐与瘦身清理），升级版本号至 **Build 100（`0.5.0 (100)`）**，同步恢复 `TrainingCoachUITests` 原严格布局断言；在主预览模拟器 `iPhone 17` 验证 25 表 3,664 行与 9 张原图守恒并出图核验（`artifacts/stage-validation/20261130-build100-home-restore/primary-sim-home-restored.png`），隔离模拟器通过 582 项全量单测与 11 项首页/导航/手表核心 UI 回归；随后通过 `scripts/xfit-stage-validation.sh device`（Run ID `20261130-app-full-slimming-device100`）完成 Build 100 签名构建、不卸载覆盖安装、启动回读（`0.5.0 (100)`）与安装前后 25 表 3,664 行 + 9 图全字段 SHA256 守恒（`artifacts/stage-validation/20261130-app-full-slimming-device100/full-25table-conservation.json`）。

## 结果与遗留项

- 当前结论：全量瘦身与原训练首页视觉恢复版 **Build 100（`0.5.0 (100)`）** 已完成本地验证、主模拟器真实数据验证及真机不卸载覆盖安装，25 表 3,664 条记录与 9 张原图 100% 守恒。当前状态为 `真机待验收`（不标 `GO`）。
- 剩余门禁：`D09` 真人体验清单（`outputs/stage-validation/20261130-app-full-slimming-device100/真机人工测试清单.md`）需本人在真机自然体验后确认；`D07` 真机 XCTest 按既有规则未开启；按项目规则未自动执行 `git commit` 或 `git tag`。

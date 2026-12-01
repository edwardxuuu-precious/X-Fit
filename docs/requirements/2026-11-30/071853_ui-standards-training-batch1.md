# 需求：UI 风格规范固化与训练模块逐页优化（第一批）

- 需求 ID：`REQ-20261130-071853`
- 创建时间：`2026-11-30 07:18:53 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-11-30 07:18:53 +0800`
- 用户确认摘要：`2026-11-30 用户回复「全部按照你的建议来」，确认固化全 App UI 规范真源（C-01 取代 SprintPageHeader 旧条款），并按已验收 TR-07/TR-10/TR-14 基线统一训练核心模块 28 页（C-02 选 A，C-03 先做模块一），在隔离模拟器逐页截图核验并覆盖安装主预览模拟器预览。`
- 状态：`真机待验收`
- 关联需求：[全 App UI 规范、页面清单与首批原生样板](../2026-11-24/124210_ui-standards-samples.md)、[计划页面统一、替换组数与下肢训练编排](../2026-11-26/204318_plan-editor-lower-body.md)、[查看计划支持单场改期](../2026-11-26/204431_saved-plan-single-reschedule.md)、[训练中与查看计划的动作顺序入口](../2026-11-26/204512_workout-and-saved-plan-order.md)、[渐强App全量瘦身](071816_app-full-slimming.md)
- 目标版本/阶段：本地规范固化 + 训练模块 28 页隔离模拟器原生截图逐页核验 + 主预览模拟器安装预览

## 用户原始需求

> 你可以把现在左右页面都罗列出来吗，我想对整体的UI风格进行一个固化然后对其中的一些页面进行优化

> （引用：① 沿用已验收的 TR-07/TR-10/TR-14 极简白底 + 墨黑 + 克制荧光绿，把 5 个首页边距/页头、重复大图标页头、按钮与卡片圆角全部收口；）用这个可以，先优化训练相关的页面吧，我需要打开或者你截图出来，我一个一个核验

> 全部按照你的建议来

## 目标

- 固化全 App UI 规范真源：更新 [渐强 UI 规范](../../design/渐强%20UI%20规范.md)、[渐强 UI 页面清单](../../design/渐强%20UI%20页面清单.md)（补登 `TR-27`、`TR-28`，共 119 项）和 [AppTheme.swift](../../../FitnessApp/DesignSystem/AppTheme.swift)，以已验收的 `TR-07`、`TR-10`、`TR-14` 及 `TR-08` 为唯一视觉基准，锁定色彩、页头、边距（常规 `20pt` / 组表 `16pt`）、圆角（卡片 `16pt` / 主按钮 `15pt` / 次按钮与输入格 `14pt` / 标签 `10pt`）、容器与按钮组件。
- 统一优化模块一「训练核心链路」全部 28 页（3 页已验收基线保持不变，25 页完成视觉收口与统一）：
  - 重点改造（11 页）：`TR-01` 训练首页、`TR-02` 训练菜单、`TR-03` 训练日程、`TR-04` 选择月份、`TR-05` 临时加练、`TR-06` 调整训练日期、`TR-12` 当天训练编排、`TR-13` 单独调整、`TR-20` 添加有氧、`TR-21` 记录有氧、`TR-22` 有氧训练总结。
  - 细节对齐（10 页）：`TR-09` 调整剩余、`TR-15` 动作详情、`TR-16` 本次动作排序、`TR-17` 调整动作、`TR-18` 记录余力、`TR-19` 训练完成反馈、`TR-23` 安排跳绳、`TR-24` 记录跳绳、`TR-25` 跳绳记录、`TR-26` 骑行记录。
  - 已有对齐复核（4 页）：`TR-08` 编辑/确认计划、`TR-11` 选择有氧项目、`TR-27` 待练计划动作顺序、`TR-28` 已开始计划动作顺序。
- 交付逐页核验材料：在隔离模拟器为全部 28 页生成原生高清截图包供逐页审核，并将同版本覆盖安装至主预览模拟器（`iPhone 17`，保留手机真实数据副本）。

## 非目标与边界

- 不改训练业务逻辑、持久化模型、计划处方快照、已完成组记录、排序/改期/互换/撤销语义、Apple Watch 骑行关联及既有辅助功能标识。
- 本批不修改饮食（`NU-*`）、进展/身体/周期（`PR-*`/`BO-*`/`GO-*`）、工具/我的（`TO-*`/`ME-*`）及历史/周计划/动作库（`HI-*`/`CO-*`/`WK-*`/`EX-*`）页面代码；这些页面后续按批次沿同一固化规范推进。
- 不执行真机覆盖安装、Git commit 或 tag；待用户逐页核验并明确授权后再执行。
- 隔离测试模拟器仅用于全状态自动截图与 UI 回归，不污染主预览模拟器的真实手机数据副本，也不回写手机。

## 当前事实

- 已验收原生样板 `TR-07`（查看计划）、`TR-10`（互换两天：选日期 + 互换预览）、`TR-14`（进行中训练）及 11/26 统一后的 `TR-08`（编辑/确认计划）均采用纯白画布 + 原生 `.inline` 轻玻璃导航 + `1pt AppTheme.line` 描边/`AppTheme.surface` `16pt` 圆角卡 + 纯墨黑 `SprintPrimaryButtonStyle`，无重复 `SprintPageHeader`。
- 源码盘点确认训练模块 28 页中存在以下样式割裂：`TR-01` 边距 `23pt` + 124pt 倾斜绿块 `SprintTrainingEmblem` + 14 处 `EditorialPrimary`；`TR-05`/`TR-06`/`TR-20`/`TR-23`/`TR-25` 仍使用原生 `Form` 且部分带重复 `SprintPageHeader`；`TR-12`/`TR-13` 含旧 `SectionHeader`、`AppTheme.purple`、硬编码 `secondarySystemBackground` 与多种圆角；`TR-22`/`TR-26` 带重复 `SprintPageHeader` 且 `TR-22` 边距 `23pt`。
- 既有 UI 测试（`RedesignUITests`、`EditableTrainingPlanUITests`、`TrainingDateMenuUITests`、`TrainingExperienceUITests`、`WorkoutExerciseOrderUITests`、`AppleWatchCyclingUITests`、`TrainingNavigationSettingsUITests`）锁定了关键导航标题、按钮文案与 `accessibilityIdentifier`。
- 可用模拟器：`iPhone 17`（主预览）与 `XFit-Audit-Temp-iPhone17`（隔离测试）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | UI 规范真源、页面清单与主题组件收口 | P1 | STATIC | `渐强 UI 规范.md` 取代旧 `SprintPageHeader` 条款，`渐强 UI 页面清单.md` 补齐 `TR-27`/`TR-28`（共 119 项），`AppTheme.swift` 提供统一圆角常量、边框卡片、轻页头与表单分组组件。 |
| AC-02 | 训练模块 25 页视觉统一 | P1 | SIM-UI、原生截图 | 模块一全部非基线页面消除重复 `SprintPageHeader`、原生灰 `Form`、`EditorialPrimary` 绿块按钮、`AppTheme.purple`、硬编码灰底与杂乱边距/圆角，常规页 `20pt`、组表 `16pt`。 |
| AC-03 | 训练业务与数据零回归 | P0 | UNIT、SERVICE、SIM-UI | 既有训练单元测试、服务测试与 UI 回归测试全部通过，不破坏排序、改期、互换、实练录入、有氧/跳绳记录与手表骑行关联。 |
| AC-04 | 常规与大字号可用性 | P1 | SIM-UI | 核心信息和底部主操作在常规与大字号下可读、可滚、触控 ≥ 44×44pt。 |
| AC-05 | 逐页人工视觉核验与主模拟器预览 | P1 | MANUAL-REVIEW | 28 页全部产出隔离模拟器原生高清截图供用户逐页核验；主预览模拟器覆盖安装成功且原真实数据完整保留；仅用户确认通过的页面在清单标为 `已验收`。 |
| AC-06 | C-05 动感平衡风规范与主题徽章组件 | P1 | STATIC | `渐强 UI 规范.md` 升级至 C-05 动感平衡风，`AppTheme.swift` 提供 `SprintIconBadge`、`SprintActionButtonLabel` 与徽章版 `SprintContextHeader`，`TrainingExerciseOrderRow` 支持动作插图缩略图。 |
| AC-07 | 全模块动作图示补位与运动图标徽章覆盖 | P1 | SIM-UI、原生截图 | `TR-16`/`17`/`27`/`28` 补齐 `ExerciseArtworkView`；`TR-02`/`03`/`05`/`06`/`08b`/`11`/`12`/`18`/`20`/`21`/`22`/`23`/`24`/`25`/`26`/`29` 补齐运动徽章与卡片层次；隔离测试夹具使用真实标准动作 UUID 重拍 12 张三联画册且全量训练 UI 回归通过。 |
| AC-08 | 新版主预览模拟器与逐页人工核验 | P1 | MANUAL-REVIEW | 覆盖安装新版至主 `iPhone 17` 模拟器且手机真实数据完整保留；新版 12 张三联画册由用户逐页确认后才标 `已验收`。 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 旧版 [渐强 UI 规范](../../design/渐强%20UI%20规范.md) 将 `SprintPageHeader` 列为起点 vs 已验收样板无 56pt 绿块重复页头 | 规范真源与二级页/弹层页头 | 是否明确取代旧条款，二级页/弹层不再使用 `SprintPageHeader` 重复标题 | 确认取代旧条款；其中「二级页纯黑白无绿徽章」部分于 2026-12-01 由 C-05 升级取代 | 部分由 C-05 升级取代 |
| C-02 | `TR-01` 训练首页现有 124pt 倾斜绿块 `SprintTrainingEmblem` 与 `EditorialPrimary` 绿块按钮 vs 克制荧光绿极简基线 | 训练首页首屏风格与按钮统一 | 选 A（去大绿块倾斜徽标、收口 20pt 边距与纯墨黑主按钮）或选 B（保留大徽标） | 2026-11-30 13:38 在 [REQ-20261130-071816](071816_app-full-slimming.md)（`C-07` 选 A）中被用户取代：`TR-01` 训练首页已于 Build 100 恢复原大斜切荧光绿徽标、居中斜体大数字与深黑＋荧光绿操作栏，其余训练二级页优化继续保留 | 被 `REQ-20261130-071816` C-07 取代 |
| C-03 | 训练相关页面范围（模块一 28 页 vs 含历史/周计划/动作库 69 页） | 本批范围与逐页核验粒度 | 本批是否先只做模块一 28 页，核验后再推进后续批次 | 确认先做模块一 28 页 | 已确认 |
| C-04 | 并发需求 [REQ-20261130-071816 渐强App全量瘦身](071816_app-full-slimming.md) 与本需求同时写入同一工作区 | 共享文件合并、4 Tab 瘦身与 `TR-01` 真机反馈 | 先等待瘦身完成再基于瘦身后 4 Tab 新基线补齐剩余页并逐页截图核验 | 已解决：`071816` 按 C-06B 合并 9 个训练 UI 文件并按 C-07 恢复 `TR-01` 原动感视觉交付 Build 100；15:55 用户通知瘦身完成，现基于 4 Tab 基线补齐 `TR-12`/`TR-26`/`TR-29` 并出 28 页逐页原生截图供核验 | 已解决 |
| C-05 | 原 C-01「二级页极简纯黑白无绿徽章」vs 用户反馈「好多页面没有图示不好看」并选定「对齐 TR-01 的动感平衡风」 | 规范真源、全部二级页图标徽章与动作缩略图 | 是否以「动感平衡风（保留 `.inline` 导航无重复标题 + 荧光绿圆角运动徽章 + 全动作缩略图 + 摘要卡片）」取代原纯黑白二级页条款 | 2026-12-01 11:36 用户审阅 4 组前后对照效果图后明确回复「嗯 非常好」，确认按 C-05 全模块实施 | 已确认 |
| C-06 | 2026-11-30 19:12 并发 Build 101 验证进程（[160655](160655_post-slimming-core-bug-fixes.md) / [161409](161409_bug.md)）占用工作区 | 避免污染并发验证 | 是否等 Build 101 结束后再写代码 | 已解决：2026-12-01 10:19 Build 101 并发修复与验证已全部完成，工作区空闲 | 已解决 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/design/渐强 UI 规范.md`（按瘦身后 4 Tab + C-01 取代 + C-07 例外固化）、`docs/design/渐强 UI 页面清单.md`（按瘦身后 62 项现役页面更新，含模块一 28 项 `TR-01`~`TR-12`/`TR-14`~`TR-29`）、`FitnessApp/DesignSystem/AppTheme.swift`（新增圆角常量、`BorderedCardSurface`/`SoftCardSurface`、`SprintOutlineButtonStyle`、`SprintPrimaryLabel`、`SprintContextHeader`、`SprintFormSection`、`SprintFormDivider`） | 静态样式扫描与隔离模拟器编译 | 已完成 |
| AC-02 | `TrainingExerciseHeader.swift`（`20pt` 边距与日历小眉标）、`EditorialHomeViews.swift`（保留 `TR-01` Build 100 C-07 原动感首屏，恢复 `TR-26` 轻页头/描边卡/主次按钮，为 `EditorialRow` 增向后兼容 `showsDivider`）、`TrainingDateMenuView.swift`（`TR-02`/`TR-23`/`TR-24`/`TR-25`）、`ScheduleView.swift`（`TR-03`/`TR-04`/`TR-05`/`TR-06`）、`CardioWorkoutViews.swift`（`TR-20`/`TR-21`/`TR-22`）、`ScheduledPlanEditor.swift`（`TR-08`/`TR-11`/`TR-27`）、`ActivePlanRemainingEditor.swift`（`TR-09`/`TR-28`）、`ActiveWorkoutView.swift`（`TR-15`/`TR-16`/`TR-17`/`TR-18`）、`DailyWorkoutBuilderView.swift`（瘦身后精简版 `TR-12`）、`JumpRopeQuickEntrySheet.swift`（迁入模块一的 `TR-29`） | 静态样式扫描（11/12 文件 0 残留，`EditorialHomeViews.swift` 仅保留 C-07 `TR-01` 与本批范围外 `ME-02`）+ 33 张逐页原生截图 | 已完成（`TR-22`/`TR-29` 2 处自检微调已入码待并发会话收口后重拍） |
| AC-03、AC-04 | `FitnessAppUITests/TrainingNavigationSettingsUITests.swift`（新增受 `XFIT_CAPTURE_TRAINING_AUDIT=1` 开关门控的 `TrainingUIAcceptanceCaptureUITests` 5 组采集用例，默认零开销） | 18/18 训练 UI 回归 + 5/5 28 页原生截图采集全通 | 已验证 |
| AC-05 | 33 张原生高清截图包 + `training_ui_review.md` 逐页核验画册 + 主预览模拟器 `iPhone 17` 覆盖安装（保留手机真实数据） | 人工逐页视觉核验 | 待真人逐页核验 |
| AC-06 | `docs/design/渐强 UI 规范.md`（升级 C-05 动感平衡风）、`FitnessApp/DesignSystem/AppTheme.swift`（新增 `SprintIconBadge`、`SprintActionButtonStyle`、`SprintActionButtonLabel`、`SprintActionLinkLabel` 并升级 `SprintContextHeader` 荧光绿徽章）、`FitnessApp/Features/Workout/TrainingExerciseHeader.swift`（`TrainingRecordLayout` 荧光绿徽章 + 中文日期；`TrainingExerciseOrderRow` 补齐 `ExerciseArtworkView` 动作缩略图与圆角序号标） | 隔离模拟器编译与静态复核 | 已完成 |
| AC-07 | `ActiveWorkoutView.swift`（`TR-16`/`TR-17` 补齐 `ExerciseArtworkView`、`TR-17` 动感添加按钮与排序卡、`TR-18` RIR 仪表徽章与刻度提示）、`ScheduledPlanEditor.swift`（`TR-08b` 荧光绿徽章摘要卡与串联时长文案、`TR-11` 专属单车/椭圆机/跑步机徽章选项卡、`TR-27a/b` 补齐动作插图）、`ActivePlanRemainingEditor.swift`（`TR-09`/`TR-28` 徽章头与动作插图）、`CardioWorkoutViews.swift`（`TR-20` 实时运动徽章预览头与行图标、`TR-22` 徽章与中文日期）、`TrainingDateMenuView.swift`（`TR-02`/`TR-23`/`TR-25` 徽章升级）、`ScheduleView.swift`（`TR-03`/`TR-05`/`TR-06a/b` 运动徽章与行图标）、`DailyWorkoutBuilderView.swift`（`TR-12` 图标徽章、动作图边框与动感主按钮）、`JumpRopeQuickEntrySheet.swift`（`TR-29` 全高展开 + 徽章头与主按钮）、`SeedDataService.swift` / `TrainingPlanUITestFixture.swift` / `TrainingNavigationSettingsUITests.swift`（仅受 `--ui-testing-real-artwork-plan` 门控的标准 UUID 截图夹具，不改变线上匹配规则） | 45/45 训练 UI 回归全通 + 5/5 真实动作插图截图采集全通 + 12 张三联画册逐张目视复核 | 已验证 |
| AC-08 | 更新后 12 张三联整屏画册 `training_ui_review.md` + 主预览模拟器 `iPhone 17` 覆盖安装（保留手机真实数据） | 真人逐页核验 | 待真人逐页核验 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01、AC-02、AC-06 / 静态样式与编译 | 规范、主题徽章与模块一全部视图编译 0 错误，保留全部既有 `accessibilityIdentifier` | Build 101 基线上 `xcodebuild build-for-testing` 0 错误 | PASS | `/tmp/xfit-c05-build` | 线上 `ExerciseArtworkView` 精确匹配规则未放宽 |
| AC-03、AC-04、AC-07 / 隔离模拟器 UI 回归 | 全部训练核心 UI 回归通过（含大字号有氧替换、动作增删排序、改期、日期菜单、手表骑行） | 隔离模拟器全量 45 条训练 UI 回归最终 **45/45 PASS**（首轮 42/45，定位并修复 `TR-08b` 时长拼接与 `SeedDataService` 夹具隔离后复测 3/3 PASS） | PASS | `/tmp/xfit-c05-regression.xcresult`、`/tmp/xfit-c05-recheck.xcresult` | 独立测试模拟器均用后即删 |
| AC-07 / 真实动作插图 33 屏原生实拍 | 全部 28 页（33 张图）呈现 C-05 荧光绿徽章与真实动作插图，合成 12 张单屏三联拼图并逐张目视复核 | 5/5 `TrainingUIAcceptanceCaptureUITests` 全通，导出 32 张隔离实拍 + 1 张主预览真机数据图 = 33 张 PNG，合成 12 张三联拼图，12/12 逐张目视检查 0 裁切、0 假哑铃、0 错图标 | PASS | `/tmp/xfit-c05-capture.xcresult`、`/tmp/xfit-c05-capture04.xcresult`、`/tmp/xfit-c05-final2.xcresult`、`training_ui_review.md` | 补齐跨月边界处理（12月1日切上月） |
| AC-05、AC-08 / 主预览模拟器 | 覆盖安装至主 `iPhone 17` 模拟器并保留手机真实数据副本 | 覆盖安装至 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）并无测试参数正常启动，实拍确认手机真实数据（12月1日 `单车有氧 30 分钟` + 周四 `椭圆机 30 分钟`）完整保留 | PASS | `TR-01_主预览模拟器真实数据.png` | 手机只读，未清容器，未回写手机 |
| 真机覆盖安装（Build 102） | 按 `xfit-stage-validation.sh device` 备份、签名构建、覆盖安装（不卸载不清容器）并核对安装前后数据守恒 | `D00`/`D01`/`D02`/`D03`/`D04`/`D06A`/`D06B`/`D06C` 全绿：`Edward_iPhone` 版本回读确认 `0.5.0 (102)` 已覆盖安装，SQLite `quick_check = ok` 且 9 张核心表与餐食原图安装前后零减少（`ZWORKOUTSESSION 81→81`、`ZSETLOG 2034→2034`、`ZSCHEDULEDWORKOUT 114→114`、`ZMEALENTRY 40→40`、`ZBODYMEASUREMENT 22→22`）；`D05` 中 `install app` 已成功，但随后的自动 `launch` 因构建期间屏幕自动息屏锁屏报 `Locked`，由用户亮屏点开即可 | PASS（安装与守恒通过；自动拉起受锁屏阻断） | `outputs/stage-validation/build102-training-ui-install/summary.md`、`artifacts/stage-validation/build102-training-ui-install/device-audit/pre-install-to-post-install.txt` | `D07` 真机 XCTest 未授权（`NOT_RUN`）；未执行 `git commit`/`tag` |
| AC-05、AC-08 / 真人真机验收 | 用户在真机体验 Build 102「纯白 × 碳墨黑 × 极光亮绿 × 钛银灰」新配色与 28 页效果 | 已获用户确认画册配色并完成 Build 102 覆盖安装，等待真机上手最终验收 | BLOCKED_HUMAN | `training_ui_review.md`、`carbon_volt_showcase.md`、`outputs/stage-validation/build102-training-ui-install/真机人工测试清单.md` | 真机确认后再将页面清单更新为 `已验收` |

## 已执行动作

- 2026-11-30 07:18：完成全 App 页面盘点与训练模块 28 页样式诊断，建档并获用户确认（C-01/C-02/C-03）。
- 2026-11-30 15:55–16:28：待 `REQ-20261130-071816`（4 Tab 全量瘦身 + C-07 保留 `TR-01` 动感首屏）完成后，对齐 62 项页面清单并交付首版 28 页截图；随后根据用户反馈把 33 张竖屏大图重排为 12 张单屏三联拼图。
- 2026-11-30 19:18–2026-12-01 11:36：用户反馈「好多页面没有图示不好看」后，诊断出「隔离夹具未命中真实动作 UUID」与「13 页缺乏图标徽章/动作缩略图」两大根因；待并发 Build 101 验证（`160655` / `161409`）收口后，先出 4 类代表页真实动作插图前后对照效果图（`c05_style_preview.md`），获用户明确确认「嗯 非常好」（`C-05`）。
- 2026-12-01 11:37–12:46：落地 C-05「动感平衡风」规范、主题徽章与动作排序行组件及训练模块全部页面升级；跑通 **45/45** 训练 UI 回归与 **5/5** 真实动作插图截图采集（33 张新图），修复自检发现的 3 处收尾细节，重合成 12 张三联画册并刷新主预览模拟器 `iPhone 17`。
- 2026-12-01 13:04–15:26：按用户反馈彻底淘汰全 App 发虚浅黄绿（`#E8FAC2` / `.softLime` / `accent.opacity`），重构为 **Carbon & Volt（纯白 `#FFFFFF` × 碳墨黑 `#111518` × 极光亮绿 `#C5F442` × 冷钛灰 `#F4F6F8`）** 完整配色体系；升版本号至 **0.5.0 (102)**，隔离模拟器重跑回归与 33 张全量实拍并刷新主预览模拟器与画册（`carbon_volt_showcase.md` / `training_ui_review.md`）；获用户明确授权「可以的 同步到手机」后，经 `scripts/xfit-stage-validation.sh device` 完成安装前备份、SQLite 完整性校验、签名 Release Build 102 构建、覆盖安装至 `Edward_iPhone`（版本回读 `0.5.0 (102)`）及安装前后 9 张核心表与餐食照片零减少守恒核对。

## 结果与遗留项

- 当前结论：**Build `0.5.0 (102)` 已安全覆盖安装至 `Edward_iPhone`**，训练模块 28 页 C-05 动感平衡风＋全动作插图＋Carbon & Volt 新配色已就位，安装前后真机数据 100% 守恒（状态：`真机待验收`）。
- 遗留与后续：
  1. `D05` 中 `install app` 已成功且版本回读 `0.5.0 (102)`，仅自动拉起一步因构建期间屏幕锁屏受阻，用户解锁手机直接点开「渐强」即可；`D07` 真机 XCTest 未授权（`NOT_RUN`），`D09` 真机人工验收为 `BLOCKED_HUMAN`。
  2. 待你在真机上手确认无问题后，再把训练模块页面在 `docs/design/渐强 UI 页面清单.md` 标记为 `已验收`，并按你的节奏推进后续批次（饮食 / 进展与身体 / 历史与动作库 / 我的）以及 git commit/tag。

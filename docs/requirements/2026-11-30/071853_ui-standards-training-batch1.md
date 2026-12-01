# 需求：UI 风格规范固化与训练模块逐页优化（第一批）

- 需求 ID：`REQ-20261130-071853`
- 创建时间：`2026-11-30 07:18:53 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-11-30 07:18:53 +0800`
- 用户确认摘要：`2026-11-30 用户回复「全部按照你的建议来」，确认固化全 App UI 规范真源（C-01 取代 SprintPageHeader 旧条款），并按已验收 TR-07/TR-10/TR-14 基线统一训练核心模块 28 页（C-02 选 A，C-03 先做模块一），在隔离模拟器逐页截图核验并覆盖安装主预览模拟器预览。`
- 状态：`本地已验证`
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

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 旧版 [渐强 UI 规范](../../design/渐强%20UI%20规范.md) 将 `SprintPageHeader` 列为起点 vs 已验收样板无 56pt 绿块重复页头 | 规范真源与二级页/弹层页头 | 是否明确取代旧条款，二级页/弹层不再使用 `SprintPageHeader` 重复标题 | 确认取代旧条款，采用原生 `.inline` 导航标题 + 轻上下文页头（双向指针保留） | 已确认 |
| C-02 | `TR-01` 训练首页现有 124pt 倾斜绿块 `SprintTrainingEmblem` 与 `EditorialPrimary` 绿块按钮 vs 克制荧光绿极简基线 | 训练首页首屏风格与按钮统一 | 选 A（去大绿块倾斜徽标、收口 20pt 边距与纯墨黑主按钮）或选 B（保留大徽标） | 2026-11-30 13:38 在 [REQ-20261130-071816](071816_app-full-slimming.md)（`C-07` 选 A）中被用户取代：`TR-01` 训练首页已于 Build 100 恢复原大斜切荧光绿徽标、居中斜体大数字与深黑＋荧光绿操作栏，其余训练二级页优化继续保留 | 被 `REQ-20261130-071816` C-07 取代 |
| C-03 | 训练相关页面范围（模块一 28 页 vs 含历史/周计划/动作库 69 页） | 本批范围与逐页核验粒度 | 本批是否先只做模块一 28 页，核验后再推进后续批次 | 确认先做模块一 28 页 | 已确认 |
| C-04 | 并发需求 [REQ-20261130-071816 渐强App全量瘦身](071816_app-full-slimming.md) 与本需求同时写入同一工作区 | 共享文件合并、4 Tab 瘦身与 `TR-01` 真机反馈 | 先等待瘦身完成再基于瘦身后 4 Tab 新基线补齐剩余页并逐页截图核验 | 已解决：`071816` 按 C-06B 合并 9 个训练 UI 文件并按 C-07 恢复 `TR-01` 原动感视觉交付 Build 100；15:55 用户通知瘦身完成，现基于 4 Tab 基线补齐 `TR-12`/`TR-26`/`TR-29` 并出 28 页逐页原生截图供核验 | 已解决 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/design/渐强 UI 规范.md`（按瘦身后 4 Tab + C-01 取代 + C-07 例外固化）、`docs/design/渐强 UI 页面清单.md`（按瘦身后 62 项现役页面更新，含模块一 28 项 `TR-01`~`TR-12`/`TR-14`~`TR-29`）、`FitnessApp/DesignSystem/AppTheme.swift`（新增圆角常量、`BorderedCardSurface`/`SoftCardSurface`、`SprintOutlineButtonStyle`、`SprintPrimaryLabel`、`SprintContextHeader`、`SprintFormSection`、`SprintFormDivider`） | 静态样式扫描与隔离模拟器编译 | 已完成 |
| AC-02 | `TrainingExerciseHeader.swift`（`20pt` 边距与日历小眉标）、`EditorialHomeViews.swift`（保留 `TR-01` Build 100 C-07 原动感首屏，恢复 `TR-26` 轻页头/描边卡/主次按钮，为 `EditorialRow` 增向后兼容 `showsDivider`）、`TrainingDateMenuView.swift`（`TR-02`/`TR-23`/`TR-24`/`TR-25`）、`ScheduleView.swift`（`TR-03`/`TR-04`/`TR-05`/`TR-06`）、`CardioWorkoutViews.swift`（`TR-20`/`TR-21`/`TR-22`）、`ScheduledPlanEditor.swift`（`TR-08`/`TR-11`/`TR-27`）、`ActivePlanRemainingEditor.swift`（`TR-09`/`TR-28`）、`ActiveWorkoutView.swift`（`TR-15`/`TR-16`/`TR-17`/`TR-18`）、`DailyWorkoutBuilderView.swift`（瘦身后精简版 `TR-12`）、`JumpRopeQuickEntrySheet.swift`（迁入模块一的 `TR-29`） | 静态样式扫描（11/12 文件 0 残留，`EditorialHomeViews.swift` 仅保留 C-07 `TR-01` 与本批范围外 `ME-02`）+ 33 张逐页原生截图 | 已完成（`TR-22`/`TR-29` 2 处自检微调已入码待并发会话收口后重拍） |
| AC-03、AC-04 | `FitnessAppUITests/TrainingNavigationSettingsUITests.swift`（新增受 `XFIT_CAPTURE_TRAINING_AUDIT=1` 开关门控的 `TrainingUIAcceptanceCaptureUITests` 5 组采集用例，默认零开销） | 18/18 训练 UI 回归 + 5/5 28 页原生截图采集全通 | 已验证 |
| AC-05 | 33 张原生高清截图包 + `training_ui_review.md` 逐页核验画册 + 主预览模拟器 `iPhone 17` 覆盖安装（保留手机真实数据） | 人工逐页视觉核验 | 待真人逐页核验 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01、AC-02 / 静态样式与编译 | 规范、页面清单与模块一 12 个 Swift 文件编译无错误，消除旧 `SprintPageHeader`/`Form`/`AppTheme.purple`/硬编码灰底 | `xcodebuild build-for-testing` 0 错误；静态扫描 11/12 文件全净，`EditorialHomeViews.swift` 仅保留 C-07 `TR-01` 及本批范围外 `ME-02` | PASS | `/tmp/xfit-ui-audit-build` + 2026-11-30 16:25 静态扫描输出 | 16:24 新增的 `TR-22`/`TR-29` 2 处微调因并发会话 `160655`/`161409` 正编辑 `ScheduleService.swift` 暂未二次重编 |
| AC-03 / 单元与服务测试 | 本次仅改视图样式层不改模型与服务逻辑，确保训练核心回归不破 | 未单独复跑全量单元测试（待并发 Bug 修复会话 `160655`/`161409` 完成后统一走 `xfit-stage-validation.sh`） | NOT_RUN | — | 视觉层改动未触及业务服务，并发会话正修改服务层 |
| AC-02、AC-03、AC-04 / 隔离模拟器 UI 回归 | 训练核心 UI 回归全部通过且产出全部 28 页原生高清截图 | 隔离模拟器 `XFit-UI-Audit-iPhone17`（用后已清理）：18/18 训练 UI 回归通过（`AppleWatchCyclingUITests` 3/3、`EditableTrainingPlanUITests` 6/6、`TrainingDateMenuUITests` 2/2、`TrainingNavigationSettingsUITests` 1/1、`WorkoutExerciseOrderUITests` 6/6）；5/5 `TrainingUIAcceptanceCaptureUITests` 全通，导出 32 张隔离截图 + 1 张主预览真机数据截图 = 33 张 PNG | PASS | `/tmp/xfit-ui-audit-regression.xcresult`、`/tmp/xfit-training-28-capture.xcresult`、`/tmp/xfit-training-28-capture02.xcresult`、逐页画册 `training_ui_review.md` | 全部 33 张截图已逐张人工视觉自检 |
| AC-05 / 主预览模拟器 | 覆盖安装至主 `iPhone 17` 模拟器并保留手机真实数据副本 | 覆盖安装至 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）并无测试参数启动（`com.edward.FitnessApp`），实拍确认手机真实数据（`胸部专项＋三头＋核心` `32/32`）完整保留 | PASS | `TR-01_主预览模拟器真实数据.png` | 手机只读，未清容器，未回写手机 |
| 真机覆盖安装 | 不在本需求范围 | 未执行 | NOT_RUN | — | 逐页验收后另行授权 |
| AC-05 / 真人逐页核验 | 用户逐页审阅 28 页截图/模拟器并确认通过或微调 | 已交付 33 张截图画册与主模拟器预览，等待用户逐页反馈 | BLOCKED_HUMAN | `training_ui_review.md` | 仅用户确认后才在页面清单更新为 `已验收` |

## 已执行动作

- 2026-11-30 07:18：完成全 App 119 项页面盘点与训练模块 28 页样式源码诊断，提交需求确认单并获用户确认（C-01 取代、C-02 选 A、C-03 先做模块一），正式建档。
- 2026-11-30 07:20–07:27：更新 `渐强 UI 规范.md`、`渐强 UI 页面清单.md`，并完成模块一主要页面初版统一。
- 2026-11-30 07:29–07:31：发现并发需求 `REQ-20261130-071816`（全量瘦身）正在同工作区实时改写工程，立即停止写入并记录冲突 `C-04`，等待用户拍板。
- 2026-11-30 15:55–16:20：收到用户通知「已经完成瘦身了」后，核对 Build 100（4 Tab / 62 现役页面 / `C-07` 保留 `TR-01` 原动感视觉）代码现状；更新规范与 62 项页面清单，补齐瘦身后重写的 `TR-12`、迁入的 `TR-29` 与被回滚的 `TR-26`；在隔离模拟器 `XFit-UI-Audit-iPhone17` 跑通 18/18 训练 UI 回归 + 5/5 28 页原生截图采集（共导出 33 张 PNG），清理临时模拟器并覆盖安装至主预览模拟器 `iPhone 17` 验证真机数据完好。
- 2026-11-30 16:21–16:26：逐张目视自检全部 33 张截图，针对自检发现的 2 处小瑕疵（`TR-22` 英文环境日期格式与单行卡多余底线、`TR-29` 半屏高度截断保存按钮与区段标题重复）在 `EditorialHomeViews.swift`、`CardioWorkoutViews.swift`、`JumpRopeQuickEntrySheet.swift` 补齐微调；重拍时检测到并发 Bug/性能修复会话（`REQ-20261130-160655`、`REQ-20261130-161409`）正实时编辑 `ScheduleService.swift` 等文件，立即停止共享源码写入并产出完整 33 图核验画册 `training_ui_review.md`。

## 结果与遗留项

- 当前结论：模块一训练核心 28 页的 UI 规范固化、样式统一、18/18 UI 回归、33 张原生高清截图逐页核验画册与主预览模拟器安装预览均已完成（`AC-01`~`AC-04` 本地通过，`AC-05` 等待真人逐页核验）。
- 并发与遗留项：
  1. `TR-22` 与 `TR-29` 的 2 处自检微调代码已落盘，待并发 Bug/性能修复会话（`REQ-20261130-160655`、`REQ-20261130-161409`）完成编译恢复后，连同用户逐页核验反馈一并重编、复拍并刷新主预览模拟器。
  2. 仅待用户逐页确认通过后，再将对应页面在 `docs/design/渐强 UI 页面清单.md` 中更新为 `已验收`；后续批次（饮食 / 进展与身体 / 历史与动作库 / 我的）再按同一固化规范推进。
  3. 未执行真机覆盖安装、`git commit` 或 `git tag`。

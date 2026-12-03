# 需求：全 App 公共 UI 组件、6 级直体字体与去防御性文案大一统

- 需求 ID：`REQ-20261203-113512`
- 创建时间：`2026-12-03 11:35:12 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 11:35:12 +0800`
- 用户确认摘要：`用户于 2026-12-03 11:34 审阅含真实动作插图与雕塑解剖肌群图的 5 屏统一实景预览后回复「确认开干」：确认启动全 App 公共 UI 组件大一统（搜索框/4 级按钮/筛选胶囊/无框轻层卡/6 级直体等宽字体/动作库补真实插图/肌群图柔光雕塑舞台/6 项专门组件白名单/Debug 与 HTML 组件图鉴/静态守卫脚本）与全库防御性冗余文字清理；本轮先本地验证并更新主模拟器，不装真机、不提交代码。`
- 状态：`真机待验收`
- 关联需求：`REQ-20261202-073726`（`TR-06` 纯白无框调期月历）
- 目标版本/阶段：PeakEra `0.5.0`（Build `109`）已覆盖安装至 `Edward_iPhone`，待本人体验验收

## 用户原始需求

> 另外大部分的组件都应该固化下来我现在看到很多页面的搜索框啊，点击按钮啊都不一致
> 我不喜欢框限设计，公共组件在那里看啊
> 对公共组件要统一起来，除非有特殊要求的专门的组件单独设计与保存，其他都统一，现在就是太多太乱了，另外很多地方的防御性文字还是非常多，我希望去掉
> 直接向我展示统一后的应该啥样的，另外字体也要统一啊
> 这个不行，太建议了，有没有更加高级的，图二里面的为啥都没有展示icon，剩下的暂时没有大问题
> 确认开干

## 目标

1. **公共组件单一真源（[AppTheme.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/DesignSystem/AppTheme.swift)）与去框限升级**：
   - 将 `CardSurface`、`softCardSurface`、`borderedCardSurface`、`SprintFormSection`、`SprintOutlineButtonStyle` 与 `SprintIconBadge` 统一为纯白画布上的无框浅灰轻层（`#F4F6F8` / `#EAEFF3`），全面取消嵌套 `1pt` 灰线边框（仅卡片内部分隔线保留 `0.5pt AppTheme.line`）。
   - 建立统一无框胶囊搜索栏 `SprintSearchBar`（纯 SwiftUI，带非空一键清除）与 `SprintBufferedSearchBar`（底层保留 `UISearchBar` 的 `searchFields` 语义与中文 IME 300ms 防抖，外观与 `SprintSearchBar` 1:1 统一）。
   - 建立统一无框筛选胶囊 `SprintFilterChip`（未选 `#F4F6F8`、选中 `#C5F442` 实心无框）。
   - 固化 4 级无框按钮体系：`SprintPrimaryButtonStyle`、`SprintActionButtonStyle`、`SprintSecondaryButtonStyle`、`SprintDestructiveButtonStyle`，彻底移除系统 `.bordered` / `.borderedProminent`。
2. **6 级直体等宽字阶统一（`AppTheme.Typography`）**：
   - 统一直体 SF Pro / PingFang SC（`heroMetric` / `pageTitle` / `sectionTitle` / `body` / `bodyRegular` / `subheadline` / `caption`），数字强制 `.monospacedDigit()`，正文与辅助信息字号下限 `12pt`；清零二级页混用的 `.italic()`、`design: .rounded` 与 `.weight(.black)`（唯一显式登记例外为 `TR-01` 首页动感英雄区）。
3. **动作库真实动作插图与肌群图雕塑舞台升级**：
   - 在动作库 `PlanView.exerciseRow` 补齐 `ExerciseArtworkView` 精确映射缩略图（严格遵守 `AGENTS.md` 第 7 条 `UUID + 完整原名` 规则）。
   - 为 `MuscleSelectionView` 现有 `300×600` 矢量解剖图打造柔光雕塑舞台（径向柔光白灰底、石墨炭灰轮廓 + 亮绿荧光高亮）并接入 `SprintSearchBar` 与 `SprintFilterChip`。
4. **可视组件图鉴、专门组件白名单与静态门禁**：
   - 登记 6 项专门组件白名单 `DesignSystemSpecializedRegistry`（`TR-01`、`TR-06`、`TR-10`、`TR-14`、`ExerciseArtworkView`、`TrainingMuscleFigure`）。
   - 提供 App 内 `#if DEBUG` 设置页入口「UI 组件图鉴」（`DesignSystemGalleryView`）与仓库离线文档 [组件图鉴.html](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/design/%E7%BB%84%E4%BB%B6%E5%9B%BE%E9%89%B4.html)，同步更新 [渐强 UI 规范.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/design/%E6%B8%90%E5%BC%BA%20UI%20%E8%A7%84%E8%8C%83.md)。
   - 新增静态守卫脚本 [xfit-check-ui-components.py](file:///Users/edward/Documents/ChatGPT/Fitness%20App/scripts/xfit-check-ui-components.py) 阻断回退。
5. **去防御性冗余文案**：
   - 清理 13 个视图文件中的免责声明、数据留存承诺与系统自证式长句，保留真实阻塞报错与不可逆删除简短确认，并同步更新相关 UI 测试断言。

## 非目标与边界

- 不修改任何 SwiftData 模型结构、历史训练数据或 `Core/Models` 审计字符串。
- 保留 `TR-01` 首页动感英雄区、`TR-14` 进行中训练高频组表及 `ExercisePickerSheet` 中文 IME 防抖行为不退化。
- 本轮 **不** 覆盖安装到真机，**不** 执行 `git commit` / `git tag`。

## 当前事实

- `FitnessApp/` 共 91 份 Swift 文件及离线 [组件图鉴.html](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/design/%E7%BB%84%E4%BB%B6%E5%9B%BE%E9%89%B4.html) 已全部通过 [xfit-check-ui-components.py](file:///Users/edward/Documents/ChatGPT/Fitness%20App/scripts/xfit-check-ui-components.py) 静态检查（0 违规）。
- 主预览模拟器 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）保留 `2026-12-02 08:01` 手机真实数据快照，已覆盖安装最新签名 Debug 包并正常运行（无测试参数），`iPhone 17 Test` 已关闭。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 全 App 0 处 `.bordered` / `.borderedProminent`、0 处发虚浅黄绿、0 处 `AppTheme` 之外手写搜索栏、0 处未登记自定义 `ButtonStyle`、0 处白名单外字体漂移，且 `PlanView` 包含 `ExerciseArtworkView` | P0 | STATIC | `python3 scripts/xfit-check-ui-components.py` 退出码 0 |
| AC-02 | `PlanView` 动作库展示真实 `ExerciseArtworkView` 缩略图与统一搜索/筛选胶囊；`ExercisePickerSheet` 保留 `searchFields` 与中文 IME 防抖；`MuscleSelectionView` 展示柔光雕塑解剖舞台与无框胶囊；设置页 `#if DEBUG` 可打开 `UI 组件图鉴` | P0 | SIM-UI / VISUAL | 对应 UI 回归全通，原生真机数据截图逐张目视核验通过 |
| AC-03 | 13 个视图文件防御性冗余文字清理完毕，真实报错与核心功能流无退化 | P0 | UNIT / SIM-UI | `FitnessAppTests` 全量与 68 项覆盖 UI 用例全部通过 |
| AC-04 | 通用 `iPhoneOS` Release 构建（排除 `#if DEBUG` 图鉴）通过，主预览模拟器覆盖安装且保留真实手机快照 | P1 | GENERIC-BUILD / DEVICE-MANUAL | Release 构建 `** BUILD SUCCEEDED **`，主模拟器实时可体验 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 既有 5 处 UI 测试断言精确匹配被清理的防御性旧文案（`FitnessAppUITests.swift:2089,2342`、`TrainingDateMenuUITests.swift:413,429`、`TrainingExperienceUITests.swift:921,952,1442,1502`） vs 用户要求清除全 App 防御性文字 | 清理文案会导致旧断言失败 | 同步更新这些测试断言以验证干净文案与核心行为 | 用户于 2026-12-03 确认清理防御性文字并同步更新对应测试 | 已决并落码 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 / AC-02 | [AppTheme.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/DesignSystem/AppTheme.swift)（`Typography`、`danger`/`dangerSoft`、无框 `CardSurface`/`SprintFormSection`/`SprintIconBadge`、`SprintDestructiveButtonStyle`、`SprintFilterChip`、`SprintSearchBar`、`SprintBufferedSearchBar`、`DesignSystemSpecializedRegistry`、`#if DEBUG DesignSystemGalleryView`） | `xfit-check-ui-components.py` / `FitnessAppTests` | 已实现并本地验证 |
| AC-02 | [PlanView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Plan/PlanView.swift)（`SprintSearchBar`、`SprintFilterChip`、无框 `modePicker`、`exerciseRow` 补齐 `ExerciseArtworkView`、字体与去防御文案） | `FitnessAppUITests` 动作库与模板用例 | 已实现并本地验证 |
| AC-02 | [ExercisePickerSheet.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Exercises/ExercisePickerSheet.swift)（切换至 `SprintBufferedSearchBar`，删除重复 `BufferedExerciseSearchField`，清理防御文案） | `EditableTrainingPlanUITests` (11/11) | 已实现并本地验证 |
| AC-02 | [MuscleSelectionView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Exercises/MuscleSelectionView.swift)（柔光雕塑舞台、`SprintSearchBar`、`SprintFilterChip`、去掉冗余说明） | `RedesignUITests/testCoreMuscleSelection` | 已实现并本地验证 |
| AC-01 / AC-02 / AC-03 | [AppSettingsView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Settings/AppSettingsView.swift)（接入 `#if DEBUG UI 组件图鉴` + 清理防御文案）、[RootView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/App/RootView.swift) & [HistoryView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/History/HistoryView.swift)（清除 `.bordered`/`.borderedProminent` 与圆体）、[ProgressDashboard.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Progress/ProgressDashboard.swift)（直体等宽字阶 + 精简说明）、[ActiveWorkoutView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Workout/ActiveWorkoutView.swift)、[ScheduleView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Schedule/ScheduleView.swift)、[TrainingDateMenuView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Training/TrainingDateMenuView.swift)、[ScheduledPlanEditor.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Plan/ScheduledPlanEditor.swift)、[ExerciseExplanationView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Exercises/ExerciseExplanationView.swift)、[BodyMeasurementsView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Body/BodyMeasurementsView.swift)、[HistoricalWorkoutImportView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/History/HistoricalWorkoutImportView.swift)、[MealAssessmentCard.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Nutrition/MealAssessmentCard.swift)、[MealPhotoComposer.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Nutrition/MealPhotoComposer.swift)、[MealPhotoDetailView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Nutrition/MealPhotoDetailView.swift)、[MealWeekReviewView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Nutrition/MealWeekReviewView.swift)、[EditorialHomeViews.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/App/Shell/EditorialHomeViews.swift) | `ProgressDashboardUITests` / `MealPhotoUITests` / `RedesignUITests` / `TrainingExperienceUITests` | 已实现并本地验证 |
| AC-01 | [组件图鉴.html](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/design/%E7%BB%84%E4%BB%B6%E5%9B%BE%E9%89%B4.html)、[渐强 UI 规范.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/design/%E6%B8%90%E5%BC%BA%20UI%20%E8%A7%84%E8%8C%83.md)、[xfit-check-ui-components.py](file:///Users/edward/Documents/ChatGPT/Fitness%20App/scripts/xfit-check-ui-components.py) | `xfit-check-ui-components.py` | 已实现并本地验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 本地静态检查 | `xfit-check-ui-components.py` 与 `git diff --check` 退出码 0 | 91 份 Swift 文件 + 离线图鉴 0 违规；`git diff --check` 0 告警 | PASS | 2026-12-03 12:31 终版执行 | 0 `.bordered`、0 淡绿、0 手写搜索栏、0 字体漂移 |
| AC-03 / 单元/服务测试 | `FitnessAppTests` 全量通过 | 643 executed, 11 skipped, 0 failures (15.9s) | PASS | `/tmp/xfit-unit-test.log` | `iPhone 17 Test` |
| AC-02 / AC-03 / 模拟器 UI | 受影响全部 UI 套件通过 | 合计 68 项独立 UI 用例全通、0 failures（`TrainingDateMenuUITests` 24/24、`EditableTrainingPlanUITests` 11/11、`MealPhotoUITests` 9/9、`ProgressDashboardUITests` 7/0fail/1skip、`RedesignUITests` 11/11、`FitnessAppUITests` 3/3、`TrainingExperienceUITests` 3/3） | PASS | `/tmp/xfit-ui-batch1.log`、`/tmp/xfit-ui-batch2.log`、`/tmp/xfit-final-check.log` | 单模拟器独享运行 |
| AC-04 / 通用 iPhoneOS 构建 | `generic/platform=iOS` Release 构建成功 | `** BUILD SUCCEEDED **` | PASS | `/tmp/xfit-reschedule-cal-release`（2026-12-03 12:33 终版复核） | 验证 `#if DEBUG` 在 Release 下干净剥离 |
| AC-02 / AC-04 / 原生实拍与主模拟器 | 真实手机快照下抓取原生截图并逐张目视核验；主预览模拟器更新 | 9 张真实数据原生截图（调期移动/同日/互换/整月、动作库真实插图、动作选择搜索栏、雕塑肌群舞台、设置内组件图鉴上下屏、直体字阶进展页）全部目视核验通过；主预览模拟器 `iPhone 17` 已覆盖安装并运行 | PASS | `native-verification-shots/*.png` & `native-ui-unification-review.md` | 手机只读，0 真机写入 |
| AC-01..04 / 真机覆盖安装 | `Edward_iPhone` 覆盖安装 Build `109`（不卸载不清容器）并回读启动 | `D00–D05C` 全通：已装回读 `PeakEra 0.5.0 (109)` 并成功启动 | PASS | [summary.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261203-123825/summary.md) | 递增 `CURRENT_PROJECT_VERSION` `108 -> 109` |
| AC-01..04 / 活动 App Group 数据回读 | 安装前后 25 表完整性与记录/原图守恒 | `D01/D02/D06A/D06B/D06C` 全通：`tables=25->25, rows=3708->3749, photos=9->9`（零减少；启动后同步入 1 条 12/02 已完成训练） | PASS | [pre-install-to-post-install.txt](file:///Users/edward/Documents/ChatGPT/Fitness%20App/artifacts/stage-validation/20261203-123825/device-audit/pre-install-to-post-install.txt) | 完整安装前后只读备份已留存 |
| AC-01..04 / 真机自动化 | 未要求本次运行真机 XCTest | `D07 NOT_RUN` | NOT_RUN | - | 需要阶段固化时开启 `XFIT_ALLOW_DEVICE_TESTS=1` |
| AC-02 / AC-04 / 真人体验验收 | 本人在手机体验全 App 统一组件/字体/去防御文案并确认 | 待本人真机体验反馈 | BLOCKED_HUMAN | [真机人工测试清单.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261203-123825/%E7%9C%9F%E6%9C%BA%E4%BA%BA%E5%B7%A5%E6%B5%8B%E8%AF%95%E6%B8%85%E5%8D%95.md) | - |

## 已执行动作

- `2026-12-03 11:35–11:51`：完成 `AppTheme.swift` 公共组件与 6 级直体等宽字阶建设、动作库真实 `ExerciseArtworkView` 接入、`MuscleSelectionView` 柔光雕塑舞台改造、13 个视图文件去防御文案清理、离线 `组件图鉴.html`、UI 规范更新与 `xfit-check-ui-components.py` 静态守卫落地。
- `2026-12-03 11:51–12:34`：完成 643 项全量单测、68 项覆盖 UI 回归、2 轮 10 张真实手机快照原生实拍核验（含顺手打磨 `TR-06` 白底胶囊「改为互换」）、Generic Release 构建及主预览模拟器 `iPhone 17` 覆盖安装与正常启动。
- `2026-12-03 12:38–12:41`：获用户明确放行「可以安装到手机」后，递增 Build `109`，通过 `scripts/xfit-stage-validation.sh device` 完成安装前备份、真机签名 Release 构建、覆盖安装、版本与启动回读及安装前后 25 表与原图守恒核对（`D00–D06C` 全通）。

## 结果与遗留项

- 当前结论：**`真机待验收`**（`PeakEra 0.5.0 (109)` 已覆盖安装至 `Edward_iPhone` 并验证数据守恒）。
- 下一步：由本人在手机端实际体验；后续若有局部视觉微调或进入版本固化/Git 提交，按需求继续推进。

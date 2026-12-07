# PeakEra UI 页面清单

按 2026-11-30 全量瘦身后的 4 Tab iPhone App（Build 100 基线）正式入口登记，现役自有页面与独立弹层共 **62 项**（已剔除瘦身下线的工具 Tab、内置周教练、减脂 13 周周期、扩展动作库、器械拍照识别、术语审核、旧饮食/旧统计与 Share Extension）。单个界面的筛选、编辑模式与确认步骤列为同一项的状态，共用页面登记一次。[根导航](../../FitnessApp/App/RootView.swift) · [配套规范](PeakEra%20UI%20规范.md)

`已验收` 表示本人已确认该页视觉与交互。`待逐页核验` 表示本轮已完成风格收口并产出最新原生截图等待本人逐页确认。`模拟器已核对` / `源码已核对` 表示旧轮核对进度，留待后续批次统一。

## 模块一：训练（底栏 1，共 28 项）

源码：[EditorialHomeViews](../../FitnessApp/App/Shell/EditorialHomeViews.swift) · [ScheduleView](../../FitnessApp/Features/Schedule/ScheduleView.swift) · [TrainingDateMenuView](../../FitnessApp/Features/Training/TrainingDateMenuView.swift) · [EditorialSavedPlanView](../../FitnessApp/Features/Plan/EditorialSavedPlanView.swift) · [ScheduledPlanEditor](../../FitnessApp/Features/Plan/ScheduledPlanEditor.swift) · [DailyWorkoutBuilderView](../../FitnessApp/Features/DailyPlan/DailyWorkoutBuilderView.swift) · [ActiveWorkoutView](../../FitnessApp/Features/Workout/ActiveWorkoutView.swift) · [ActivePlanRemainingEditor](../../FitnessApp/Features/Workout/ActivePlanRemainingEditor.swift) · [CardioWorkoutViews](../../FitnessApp/Features/Workout/CardioWorkoutViews.swift) · [JumpRopeQuickEntrySheet](../../FitnessApp/Features/Workout/JumpRopeQuickEntrySheet.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| TR-01 | 训练首页 | 训练底栏。统一中文周历、按练次周进度条、破框雕塑主卡、完成态层级、底部双触感卡（添加运动 / 调整日程：改期、调入与互换）及同日多项（Build 114 已验收）。 | 已验收 |
| TR-02 | 训练菜单 | 首页所选日期或日历日期。按该日实际与计划分支显示。 | 待逐页核验 |
| TR-03 | 训练日程 / 训练安排 | 首页日历、我的训练日程或接下来条目。S1 连续打卡丝带两周/整月轻日历、对称轻玻璃顶栏、`3.5pt` 色条无图标轻卡及单条安排（PeakEra 全局 2.0，Build 116 已验收）。 | 已验收 |
| TR-04 | 选择月份 | 训练日程顶部月份切换。 | 待逐页核验 |
| TR-05 | 临时加练 | 训练日程「新增 → 从现有模板安排」。含模板和日期。 | 待逐页核验 |
| TR-06 | 调整训练日期 / 确认改期 | 首页过去待练、训练日程、当日菜单及查看计划「移动到其他日期」。 | 待逐页核验 |
| TR-07 | 查看计划 | 训练首页课次或日程。力量、有氧、跳绳、缺明细、展开与收起。 | 已验收 |
| TR-08 | 编辑计划 / 确认计划 | 查看计划的编辑或替换。力量、有氧、跳绳及确认计划。 | 待逐页核验 |
| TR-09 | 调整剩余 | 已开始力量查看计划的「调整剩余」。已完成组锁定、剩余目标和换动作。 | 待逐页核验 |
| TR-10 | 互换两天（选日期 + 互换预览） | 查看计划的更多菜单。当前课次、候选、无候选、确认互换、回退和失败。 | 已验收 |
| TR-11 | 选择有氧项目 | 编辑有氧计划或替换动作。 | 待逐页核验 |
| TR-12 | 手动安排力量训练 | 首页添加力量、日程自选动作编排、当日菜单查看与调整（动作参数复用 `EX-14 本次设置`）。 | 待逐页核验 |
| TR-14 | 进行中训练 | 首页开始或继续训练。动作行展开、数字输入、已完成组、加减组、备注、体感、休息、键盘和完成。 | 已验收 |
| TR-15 | 动作详情（实练内） | 实练动作右侧信息入口。计量口径、历史、计划、PR 测试组与动作说明。 | 待逐页核验 |
| TR-16 | 本次动作排序 | 实练右上更多操作或调整动作内「调整顺序」。支持拖动与上下移动。 | 待逐页核验 |
| TR-17 | 调整动作 | 实练进度下方。加动作、直达排序、可移除和受保护状态。 | 待逐页核验 |
| TR-18 | 记录余力（RIR） | 支持余力记录的实练组（PR 测试组）。 | 待逐页核验 |
| TR-19 | 训练完成反馈 | 实练确认完成后的自有全屏轻玻璃反馈卡。 | 待逐页核验 |
| TR-20 | 添加有氧 | 训练首页「添加当天运动 → 添加有氧运动」。项目、名称、时长和错误。 | 待逐页核验 |
| TR-21 | 记录有氧 / 修改有氧记录 | 当日有氧计划或有氧总结。新增、编辑、取消及实际时长/阻力。 | 待逐页核验 |
| TR-22 | 有氧训练总结 | 对应实际场次或进展历史入口。 | 待逐页核验 |
| TR-23 | 安排跳绳 / 调整跳绳 | 当日训练菜单「添加 → 跳绳」或管理安排编辑。 | 待逐页核验 |
| TR-24 | 记录跳绳 | 当日菜单的跳绳课次。次数、总组数、计时和未知值。 | 待逐页核验 |
| TR-25 | 跳绳记录 | 首页实际、当日菜单或日程实际跳绳条目详情。 | 待逐页核验 |
| TR-26 | 骑行记录（Apple Watch） | 训练首页的 Apple Watch 骑行卡片。独立、待比对手填、已关联。 | 待逐页核验 |
| TR-27 | 待练计划动作顺序 / 确认动作顺序 | 查看待练力量计划的「调整顺序」。调整与确认两步。 | 待逐页核验 |
| TR-28 | 已开始计划动作顺序 | 已开始力量计划查看计划的「调整顺序」。未开始可移动与已录锁定状态。 | 待逐页核验 |
| TR-29 | 跳绳快记补录 | 训练日程过去跳绳安排补录入口（瘦身后自原 `TO-03` 迁入）。 | 待逐页核验 |

## 模块二：训练历史（共 6 项）

源码：[HistoryView](../../FitnessApp/Features/History/HistoryView.swift) · [HistoricalWorkoutEntryView](../../FitnessApp/Features/History/HistoricalWorkoutEntryView.swift) · [HistoricalWorkoutImportView](../../FitnessApp/Features/History/HistoricalWorkoutImportView.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| HI-01 | 训练历史 | 我的历史、训练管理、进展更多。 | 模拟器已核对 |
| HI-02 | 原训练记录 | 首页实际、历史或指标来源。实际动作与组、缺记录状态。 | 模拟器已核对 |
| HI-03 | 编辑历史训练 | 原训练记录右上。 | 源码已核对 |
| HI-04 | 编辑辅助重量 | 原训练记录适用动作。 | 源码已核对 |
| HI-05 | 补录过去训练 / 补录完成情况 | 历史、CSV 导入页或旧日程力量补录。 | 源码已核对 |
| HI-06 | 导入历史训练（CSV） | 设置数据或训练历史。CSV 系统选择、页内预览和结果。 | 模拟器已核对 |

## 模块三：模板与动作库（共 9 项）

源码：[PlanView](../../FitnessApp/Features/Plan/PlanView.swift) · [ExerciseEditorView](../../FitnessApp/Features/Exercises/ExerciseEditorView.swift) · [ExercisePickerSheet](../../FitnessApp/Features/Exercises/ExercisePickerSheet.swift) · [ExerciseSetupSheet](../../FitnessApp/Features/Exercises/ExerciseSetupSheet.swift) · [ExerciseExplanationView](../../FitnessApp/Features/Exercises/ExerciseExplanationView.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| EX-01 | 训练管理 | 我的档案「动作」。 | 模拟器已核对 |
| EX-02 | 专项模板 | 训练管理。 | 源码已核对 |
| EX-03 | 个人动作库 | 训练管理。浏览、搜索、按肌群或器械筛选。 | 模拟器已核对 |
| EX-04 | 新建 / 编辑专项模板 | 专项模板。 | 源码已核对 |
| EX-05 | 新建 / 编辑动作 | 个人动作库或动作选择。 | 模拟器已核对 |
| EX-06 | 动作选择 | 训练添加和替换、计划、模板、手动编排、历史补录。 | 源码已核对 |
| EX-07 | 选择肌群 | 动作选择的筛选入口。 | 源码已核对 |
| EX-12 | 动作说明 | 计划、实练详情和动作选择。原文、个人说明及已保存处方/实际。 | 模拟器已核对 |
| EX-14 | 本次设置 | 动作选择、计划编辑或手动编排点击单动作。 | 模拟器已核对 |

## 模块四：饮食（底栏 2，共 7 项）

源码：[MealRecordingHomeView](../../FitnessApp/Features/Nutrition/MealRecordingHomeView.swift) · [MealPhotoComposer](../../FitnessApp/Features/Nutrition/MealPhotoComposer.swift) · [MealEditorView](../../FitnessApp/Features/Nutrition/MealEditorView.swift) · [MealPhotoDetailView](../../FitnessApp/Features/Nutrition/MealPhotoDetailView.swift) · [MealWeekReviewView](../../FitnessApp/Features/Nutrition/MealWeekReviewView.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| NU-01 | 饮食首页 | 饮食底栏。纯白轻灰 `L-A` 拍记卡（`#F4F6F8` 轻卡 + 墨黑拍照主按钮 + 纯白手动记录，已移出白名单）、中式年月切周与连续丝带、空周跳转、`3:4` 实拍证据时间轴与诚实提示（Build 121 已验收）。 | 已验收 |
| NU-02 | 选择饮食日期 | 饮食首页更多菜单。无框日期选择弹层（Build 121 已验收）。 | 已验收 |
| NU-03 | 拍照记录 / 追加餐食照片 | 饮食首页或餐食详情追加。拍照、相册补录、草稿时间与权限。 | 模拟器已核对 |
| NU-04 | 记录 / 编辑餐食 | 饮食首页手动记录或餐食详情编辑。 | 模拟器已核对 |
| NU-05 | 餐食详情 | 饮食首页或周回顾餐食条目。照片、无照片、待评估与评估版本。 | 源码已核对 |
| NU-08 | 餐食周回顾 | 饮食首页次级入口。覆盖、导入和查看明细。 | 源码已核对 |
| NU-09 | 确认整周评估 | 周回顾导入资料后预览。 | 源码已核对 |

## 模块五：进展与身体（底栏 3，共 7 项）

源码：[ProgressDashboard](../../FitnessApp/Features/Progress/ProgressDashboard.swift) · [BodyMeasurementsView](../../FitnessApp/Features/Body/BodyMeasurementsView.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| PR-01 | 进展首页 | 进展底栏。`P1-B` 暗房 3 阶极光亮绿肌群热力舞台、双层肌群/动作选择器、原始实绩兜底、时间窗筛选、时长取整与训练/身体双模式（Build 121 已验收）。 | 已验收 |
| PR-02 | 指标来源 | 进展各项指标点击弹层，适用时进入原记录（Build 121 已验收）。 | 已验收 |
| BO-01 | 身体数据 | 进展或我的档案「身体」。 | 模拟器已核对 |
| BO-02 | 全部身体记录 | 身体数据。 | 模拟器已核对 |
| BO-03 | 身体记录详情 | 身体数据近期或全部记录行。 | 源码已核对 |
| BO-04 | 记录体重 | 身体数据快记入口。 | 模拟器已核对 |
| BO-05 | 记录 / 编辑身体数据 | 身体数据或身体记录详情。 | 源码已核对 |

## 模块六：我的与全局状态（底栏 4 及全局，共 5 项）

源码：[EditorialHomeViews](../../FitnessApp/App/Shell/EditorialHomeViews.swift) · [AppSettingsView](../../FitnessApp/Features/Settings/AppSettingsView.swift) · [RootView](../../FitnessApp/App/RootView.swift)

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| ME-01 | 训练档案（我的首页） | 我的底栏。纯白轻灰 `L1 v3-A` 档案主卡（核心统计 + 16 周真实打卡热力矩阵）、历史/身体双卡与日程/动作/偏好/设置分组入口（Build 121 已验收）。 | 已验收 |
| ME-02 | 训练偏好 | 训练档案。留白杂志风规则册（当前生效标 + 指标栏 + 横向 `SprintFilterChip` 筛选 + 编号只读原文 + 编排方法折叠卡，Build 121 已验收）。 | 已验收 |
| ME-03 | 设置 | 训练档案。通用、数据备份/恢复、历史导入、Apple 健康与关于 PeakEra。 | 模拟器已核对 |
| GL-01 | 启动准备 / 载入失败 | App 根界面。 | 源码已核对 |
| GL-02 | 训练保存失败和重试横幅 | 全局顶部横幅或动作详情保存错误提示。 | 源码已核对 |

## 系统接入

相机、照片选择、JSON 和 CSV 文件选择、系统分享、通知、Apple 健康与骑行读取授权、外部链接和系统设置使用平台界面。

## 已验收样板证据（2026-11-24）

| 页面 | 验收状态 | 原生证据 |
|---|---|---|
| TR-10 选日期与确认互换 | 两屏、返回与数据定向回归通过。本人已确认 A 版原生样板。 | [选日期](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/swap-a-native/01-select-date.png) · [确认互换](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/swap-a-native/02-confirm-swap.png) |
| TR-07 查看计划与 TR-14 进行中训练 | 同一动作的两页展示、只读口径、实际输入和大字号键盘回归已通过。本人已确认原生样板。 | [查看计划](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/03-saved-plan-sample.png) · [进行中训练](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/04-active-workout-sample.png) |

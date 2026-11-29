# 渐强 UI 页面清单

按当前 iPhone App 的正式入口登记。单个界面的筛选、编辑模式与确认步骤列为同一项的状态，共用页面登记一次。日期、周期、权限及历史记录可以决定入口是否出现。 [根导航](../../FitnessApp/App/RootView.swift) · [配套规范](渐强%20UI%20规范.md)

`已验收` 表示本人已确认样板。`模拟器已核对` 表示已运行本轮对应入口或状态，见下方证据。`已统一，待模拟器` 表示实现已落地，仍需直接进入该页核对。`源码已核对` 表示已核对实现和入口，模拟器或设备验收待补。系统控件的接入见末尾。以下每行的 ID 用于截图和测试结果追踪。

## 训练

训练首页入口见 [EditorialHomeViews](../../FitnessApp/App/Shell/EditorialHomeViews.swift)。日程与跳绳入口见 [ScheduleView](../../FitnessApp/Features/Schedule/ScheduleView.swift) 和 [TrainingDateMenuView](../../FitnessApp/Features/Training/TrainingDateMenuView.swift)。

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| TR-01 | 训练首页 | 训练底栏。日期条、空日、待练、进行中、已记录、同日多项及跨日续练。 | 模拟器已核对 |
| TR-02 | 训练菜单 | 首页所选日期或日历日期。按该日实际与计划分支显示。 | 模拟器已核对 |
| TR-03 | 训练日程 | 首页日历、我的训练日程、周计划或训练安排链接。整月、限定周、单条训练安排。 | 模拟器已核对 |
| TR-04 | 选择月份 | 训练日程。 | 模拟器已核对 |
| TR-05 | 临时加练 | 训练日程添加。含模板和日期。 | 模拟器已核对 |
| TR-06 | 调整训练日期 | 待练课次管理。覆盖改期填写、确认改期与失败。 | 模拟器已核对 |
| TR-07 | 查看计划 | 训练首页对应课次或相关日程。力量、有氧、跳绳、缺明细、展开与收起。 | 已验收 |
| TR-08 | 编辑计划 | 查看计划的编辑或替换。力量、有氧、跳绳及确认计划。 | 力量编辑、确认和有氧替换已核对。 [定向验收](../requirements/2026-11-26/204318_plan-editor-lower-body.md#实现映射与分层验证) |
| TR-09 | 调整剩余 | 已开始的力量查看计划。已完成组锁定、剩余目标和换动作。 | 源码已核对 |
| TR-10 | 互换两天 | 查看计划的更多菜单。当前课次、候选、无候选、确认互换、回退和失败。 | 已验收 |
| TR-11 | 选择有氧项目 | 编辑有氧计划或替换动作。 | 模拟器已核对 |
| TR-12 | 当天训练编排 | 首页添加力量、我的今日编排、当日菜单或实练调整。草案、已安排、追加和编辑。 | 模拟器已核对 |
| TR-13 | 单独调整 | 当天训练编排的动作设置。 | 源码已核对 |
| TR-14 | 进行中训练 | 首页开始或继续训练。动作行展开、数字输入、已完成组、加减组、备注、体感、休息、键盘和完成。 | 已验收 |
| TR-15 | 动作详情 | 实练动作右侧信息入口。计量口径、历史、计划、余力或动作说明。 | 源码已核对 |
| TR-16 | 本次动作排序 | 实练更多操作。位置、移动、进入调整今日菜单。 | 源码已核对 |
| TR-17 | 调整动作 | 实练更多操作。加动作、可移除和受保护状态。 | 源码已核对 |
| TR-18 | 记录余力 | 支持余力记录的实练组。 | 源码已核对 |
| TR-19 | 训练完成反馈 | 实练确认完成后的自有全屏。 | 源码已核对 |
| TR-20 | 添加有氧 | 训练首页添加运动。项目、名称、时长和错误。 | 模拟器已核对 |
| TR-21 | 记录有氧 | 当日有氧计划或有氧总结。新增、编辑、取消及实际时长。 | 源码已核对 |
| TR-22 | 有氧训练总结 | 对应实际场次或进展的历史入口。 | 源码已核对 |
| TR-23 | 安排跳绳 | 当日训练菜单。新增与调整跳绳计划。 | 源码已核对 |
| TR-24 | 记录跳绳 | 当日菜单的跳绳课次。次数、计时和未知值。 | 源码已核对 |
| TR-25 | 跳绳记录 | 当日训练实际或日程实际条目。 | 源码已核对 |
| TR-26 | 骑行记录 | 训练首页的 Apple Watch 骑行。独立、待比对手填、已关联。 | 源码已核对 |

[查看计划](../../FitnessApp/Features/Plan/EditorialSavedPlanView.swift) · [编辑和互换](../../FitnessApp/Features/Plan/ScheduledPlanEditor.swift) · [当天编排](../../FitnessApp/Features/DailyPlan/DailyWorkoutBuilderView.swift) · [实练](../../FitnessApp/Features/Workout/ActiveWorkoutView.swift) · [有氧](../../FitnessApp/Features/Workout/CardioWorkoutViews.swift)

## 训练历史、总结与编排

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| HI-01 | 训练历史 | 我的历史、训练管理、进展更多。原记录与总结两种进入模式。 | 模拟器已核对 |
| HI-02 | 原训练记录 | 训练实际、历史、总结或指标来源。实际动作与组、缺记录状态。 | 模拟器已核对 |
| HI-03 | 编辑历史训练 | 原训练记录右上。 | 源码已核对 |
| HI-04 | 编辑辅助重量 | 原训练记录的适用动作。 | 源码已核对 |
| HI-05 | 补录过去训练 | 历史或 CSV 导入页，也可从旧日程进入补录完成情况。 | 源码已核对 |
| HI-06 | 导入历史训练 | 设置数据或训练历史。CSV 系统选择、页内预览和结果。 | 模拟器已核对 |
| CO-01 | 力量训练总结 | 进展历史、单场训练回顾或教练入口。 | 模拟器已核对 |
| CO-02 | 练后补充和次晨恢复 | 力量训练总结或下一次计划的反馈入口。 | 源码已核对 |
| CO-03 | 下一次计划 | 力量训练总结。生成、反馈缺失、草案和已确认。 | 模拟器已核对 |
| CO-04 | 选择训练日期 | 下一次计划的日期入口。 | 模拟器已核对 |
| CO-05 | 编辑单个动作 | 下一次计划动作行。 | 源码已核对 |
| CO-06 | 编辑单课 | 下一次计划的每日课次。 | 模拟器已核对 |
| CO-07 | 确认完整计划 | 下一次计划的保存前核对。 | 模拟器已核对 |
| CO-08 | 已确认版本 | 下一次计划的只读版本。 | 模拟器已核对 |
| WK-01 | 周计划 | 我的档案的周计划入口。已排课概览、生成设置、草案、最终核对、恢复请求、保存结果。 | 模拟器已核对 |
| WK-02 | 周计划按天编辑 | 周计划某一日。按课次来源进入对应编辑器。 | 源码已核对 |
| WK-03 | 处理本周问题 | 周计划问题入口。 | 模拟器已核对 |
| WK-04 | 选择要调整的一天 | 处理本周问题。 | 模拟器已核对 |
| WK-05 | 本周目标调整 | 周计划目标入口。 | 源码已核对 |
| WK-06 | 身体与反馈 | 周计划。可打开身体打卡或原单场训练反馈。 | 源码已核对 |
| WK-07 | 编排依据与版本 | 周计划编排依据。 | 源码已核对 |
| WK-08 | 草案与历史 | 周计划历史入口。 | 源码已核对 |
| WK-09 | 整周训练回顾 | 周计划回顾或历史版本。 | 模拟器已核对 |

[训练历史](../../FitnessApp/Features/History/HistoryView.swift) · [历史导入](../../FitnessApp/Features/History/HistoricalWorkoutImportView.swift) · [教练、总结和周计划](../../FitnessApp/Features/Training/TrainingCoachViews.swift)

## 模板和动作

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| EX-01 | 训练管理 | 我的档案的动作入口。 | 模拟器已核对 |
| EX-02 | 专项模板 | 训练管理。模板与动作管理共享今日编排入口。 | 源码已核对 |
| EX-03 | 个人动作库 | 训练管理。浏览、搜索、按肌群或器械筛选。 | 模拟器已核对 |
| EX-04 | 新建或编辑专项模板 | 专项模板。模板内可打开添加模板动作。 | 源码已核对 |
| EX-05 | 新建或编辑动作 | 个人动作库、动作选择或分享资料接收。 | 模拟器已核对 |
| EX-06 | 动作选择 | 训练添加和替换、计划、模板、历史补录。按入口显示可用范围。 | 源码已核对 |
| EX-07 | 选择肌群 | 动作选择的筛选入口。含正反面及列表。 | 源码已核对 |
| EX-08 | 扩展动作库 | 动作选择的扩展库入口。 | 模拟器已核对 |
| EX-09 | 扩展库动作详情 | 扩展动作库的动作行。 | 模拟器已核对 |
| EX-10 | 加入我的动作 | 扩展库动作详情。 | 模拟器已核对 |
| EX-11 | 来源与许可 | 扩展动作库。 | 模拟器已核对 |
| EX-12 | 动作说明 | 计划、实练详情和动作选择。原文、说明和适用的已保存处方或实际。 | 模拟器已核对 |
| EX-13 | 参考动作 | 动作说明的匹配参考。 | 源码已核对 |
| EX-14 | 本次设置 | 动作选择、器械识别或计划编辑。 | 模拟器已核对 |
| EX-15 | 拍照识别器械 | 支持识别的动作选择入口。拍照或照片、结果、不可用、下一步设置。 | 模拟器已核对 |
| EX-16 | 训练编排与导入 | 有活动周期时从训练管理进入。 | 模拟器已核对 |
| EX-17 | 导入前预览 | 训练编排。 | 模拟器已核对 |
| EX-18 | 确认加入日程 | 训练编排的已确认计划导入。 | 模拟器已核对 |

[训练管理与模板](../../FitnessApp/Features/Plan/PlanView.swift) · [动作选择](../../FitnessApp/Features/Exercises/ExercisePickerSheet.swift) · [扩展库及说明](../../FitnessApp/Features/Exercises/ExternalExerciseCatalogView.swift) · [周期训练编排](../../FitnessApp/Features/FatLoss/FatLossTrainingView.swift)

## 饮食

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| NU-01 | 饮食首页 | 饮食底栏。周、日、未来只读、空、已有照片或待评估。 | 模拟器已核对 |
| NU-02 | 选择饮食日期 | 饮食首页的日期按钮。 | 模拟器已核对 |
| NU-03 | 拍照记录 | 饮食首页或备餐概览，也由餐食详情追加。拍照、相册补录、追加照片、草稿时间与权限。 | 模拟器已核对 |
| NU-04 | 记录或编辑餐食 | 首页、备餐和详情入口。手动、外卖或加餐随入口显示。 | 模拟器已核对 |
| NU-05 | 餐食详情 | 首页、备餐或周回顾的记录。照片、无照片、待评估及评估版本。 | 源码已核对 |
| NU-06 | 饮食记录 | 全部餐食记录入口。切日、录入、目标。 | 源码已核对 |
| NU-07 | 每日营养目标 | 饮食记录。 | 源码已核对 |
| NU-08 | 餐食周回顾 | 饮食首页或备餐概览。覆盖、导入和查看明细。 | 源码已核对 |
| NU-09 | 确认整周评估 | 周回顾导入资料后的预览。 | 源码已核对 |
| NU-10 | 餐单与备餐概览 | 饮食首页更多。无周期时可到目标与周期。 | 模拟器已核对 |
| NU-11 | 备餐日期选择 | 备餐概览自己的日期入口。 | 源码已核对 |
| NU-12 | 餐单日历与食谱 | 活动周期的备餐入口。导航栏同名「餐单与备餐」。 | 源码已核对 |
| NU-13 | 餐食与反馈 | 餐单日历、备餐或周期单日详情。 | 源码已核对 |
| NU-14 | 博主与来源 | 餐单日历。 | 源码已核对 |
| NU-15 | 14 天餐单预览 | 备餐概览、餐单日历或备餐详情。 | 模拟器已核对 |
| NU-16 | 食谱详情 | 餐单、备餐、反馈或完整食谱入口。食材、步骤和份量。 | 模拟器已核对 |
| NU-17 | 明日或次日备餐 | 备餐概览及餐单日历。 | 模拟器已核对 |
| NU-18 | 份量说明 | 备餐内说明，可进入目标与健康档案。 | 模拟器已核对 |

[饮食首页](../../FitnessApp/Features/Nutrition/MealRecordingHomeView.swift) · [全部饮食记录](../../FitnessApp/Features/Nutrition/NutritionView.swift) · [周回顾](../../FitnessApp/Features/Nutrition/MealWeekReviewView.swift) · [备餐概览](../../FitnessApp/Features/Nutrition/NutritionHomeView.swift) · [餐单详情](../../FitnessApp/Features/FatLoss/FatLossMealsView.swift)

## 进展、身体与周期

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| PR-01 | 进展首页 | 进展底栏。训练与身体两种状态，有数据、空与未知。 | 模拟器已核对 |
| PR-02 | 指标来源 | 进展指标。当天、周执行、组数、动作、肌群、时长、体重、均重、腰围、体脂等，适用时进入原记录。 | 模拟器已核对 |
| PR-03 | 训练趋势 | 进展更多或周期入口。训练和身体趋势。 | 源码已核对 |
| PR-04 | 实际训练分布 | 进展肌群统计或目标页。 | 源码已核对 |
| BO-01 | 身体数据 | 进展、我的档案、目标页或训练趋势。 | 模拟器已核对 |
| BO-02 | 全部身体记录 | 身体数据。 | 模拟器已核对 |
| BO-03 | 身体记录详情 | 身体数据近期或全部记录。 | 源码已核对 |
| BO-04 | 记录体重 | 身体数据、工具或目标，含适用的日期操作。 | 模拟器已核对 |
| BO-05 | 记录或编辑身体数据 | 身体数据或身体记录详情。 | 源码已核对 |
| GO-01 | 目标与周期 | 进展或饮食备餐。启动引导、无周期和进行中。 | 模拟器已核对 |
| GO-02 | 目标与健康档案 | 目标与周期或份量说明。 | 源码已核对 |
| GO-03 | 调整目标 | 目标与健康档案或周复盘。 | 源码已核对 |
| GO-04 | 补充健康记录 | 目标与健康档案。 | 源码已核对 |
| GO-05 | 日常记录 | 活动周期的目标页、单日详情。 | 源码已核对 |
| GO-06 | 每周复盘 | 活动周期目标页。 | 模拟器已核对 |
| GO-07 | 完整周期记录 | 活动周期目标页。 | 模拟器已核对 |
| GO-08 | 周期单日详情 | 完整周期记录的某天。 | 模拟器已核对 |
| GO-09 | 今日体感或身体体感 | 目标页、周期单日、周计划身体与反馈。按日期显示。 | 模拟器已核对 |

[进展](../../FitnessApp/Features/Progress/ProgressDashboard.swift) · [身体数据](../../FitnessApp/Features/Body/BodyMeasurementsView.swift) · [目标与周期](../../FitnessApp/Features/Home/GoalHomeView.swift) · [周期日常和复盘](../../FitnessApp/Features/FatLoss/FatLossRecordViews.swift) · [完整周期记录](../../FitnessApp/Features/FatLoss/FatLossViews.swift)

## 工具、我的及全局状态

| ID | 页面或弹层 | 进入方式与适用状态 | 进度 |
|---|---|---|---|
| TO-01 | 记录工具首页 | 工具底栏。快速记录、最近操作、结果、Agent 对话和降级。 | 模拟器已核对 |
| TO-02 | 喝水 | 工具或备餐概览。 | 模拟器已核对 |
| TO-03 | 跳绳快记 | 工具、训练日程补录或周期单日。 | 源码已核对 |
| TO-04 | 久坐 | 工具。开始、结束和补录。 | 源码已核对 |
| TO-05 | 执行前确认 | 工具 Agent 产生待确认操作后。 | 模拟器已核对 |
| ME-01 | 训练档案 | 我的底栏。偏好、身体、历史、动作、周计划、日程和设置入口。 | 模拟器已核对 |
| ME-02 | 训练偏好 | 训练档案。生效版本、规则和待确认。 | 源码已核对 |
| ME-03 | 设置 | 我的档案。通用、数据、关于渐强、授权及备份导入确认。 | 模拟器已核对 |
| ME-04 | 周期导出 | 设置数据。导出及系统分享。 | 模拟器已核对 |
| ME-05 | 动作名称审核 | 设置数据。审核列表及筛选。 | 模拟器已核对 |
| ME-06 | 审核单项详情 | 动作名称审核的单行。方案、确认和撤销。 | 模拟器已核对 |
| GL-01 | 启动准备或载入失败 | App 根界面。 | 源码已核对 |
| GL-02 | 训练保存失败和重试 | 全局状态或动作详情中的保存错误。 | 源码已核对 |
| GL-03 | 接收分享资料 | 分享扩展回到 App。接收确认、延后、丢弃或进入动作编辑。 | 源码已核对 |

[工具](../../FitnessApp/Features/Profile/ProfileView.swift) · [训练档案](../../FitnessApp/App/Shell/EditorialHomeViews.swift) · [设置](../../FitnessApp/Features/Settings/AppSettingsView.swift) · [动作名称审核](../../FitnessApp/Features/Settings/ExerciseTerminologyReviewView.swift) · [分享扩展](../../XFitShareExtension/ShareViewController.swift)

## 系统接入

相机、照片选择、JSON 和 CSV 文件选择、系统分享、通知、Apple 健康与骑行读取授权、外部链接和系统设置使用平台界面。把触发、取消、拒绝与返回列入相应页面的验收。App 发起的删除、放弃、备份导入、异常、权限说明等标准系统确认随对应页面验证。

## 样板验收记录

| 页面 | 验收状态 | 原生证据 |
|---|---|---|
| TR-10 选日期与确认互换 | 两屏、返回与数据定向回归通过。本人已确认 A 版原生样板。 | [选日期](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/swap-a-native/01-select-date.png) · [确认互换](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/swap-a-native/02-confirm-swap.png) |
| TR-07 查看计划与 TR-14 进行中训练 | 同一动作的两页展示、只读口径、实际输入和大字号键盘回归已通过。本人已确认原生样板。 | [查看计划](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/03-saved-plan-sample.png) · [进行中训练](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/04-active-workout-sample.png) |

样板由 Xcode 27.2 构建，在独立 iPhone 17、iOS 26.5 模拟器使用隔离测试数据。普通样板和大字补证见[原生证据索引](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-sample-verification.json)。


## 全页面核对首轮

- 样板验收后逐项对照了 117 个清单条目。62 项已有本轮模拟器路径证据。已验收的三条清单记录对应两组样板。
- 模拟器核对只覆盖测试实际进入的状态。系统相机、授权、真实数据与未覆盖的分支另行核对。本轮路径测试在隔离的 iPhone 17 与 iPhone SE（第 3 代）模拟器执行，系统为 iOS 26.5。

| 范围 | 本轮实际验证 | 证据 |
|---|---|---|
| 主要入口与选择 | 五个底栏入口、饮食日期更换与回本周、普通与最大字号；工具喝水取消与撤销 | [首轮结果](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-Verified.xcresult) |
| 训练与动作 | 添加有氧、确认改期、改期撤销、动作库搜索与许可、个人动作归属、训练导入与核验、整周回顾 | [首轮结果](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-Verified.xcresult) · [添加有氧](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/add-cardio.png) |
| 饮食、身体与进展 | 餐单导入需确认、空身体记录、指标来源、首屏人体图与数据入口、最大字号手动填营养后取消 | [首轮结果](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-Verified.xcresult) · [补测](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-Additional.xcresult) · [空身体记录](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/body-history-empty.png) · [指标来源](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/progress-source.png) |
| 最后核对 | 紧凑改期确认与最大字号保存撤销、日历选定日期后进入原单日详情、周计划问题择日、有氧项目替换 | [最后核对](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-FinalChecks.xcresult) · [改期复跑](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-Reschedule.xcresult) · [确认改期](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/reschedule-confirm.png) · [周期记录选中日期](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/cycle-history-selected.png) |
| 次级入口与窄屏复验 | 日期入口移到草案摘要下方，取消与选定通过。训练管理的小屏滚动、单课编辑、历史导入入口、动作审核、周复盘留存、最大字号食谱与互换均有运行证据。 | [常规路径](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-SecondaryStandard.xcresult) · [窄屏路径](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-SecondaryNarrow.xcresult) · [常规复跑](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-SecondaryFinalStandard.xcresult) · [窄屏复跑](/private/tmp/xfit-ui-rollout.CPbMQe/Rollout-SecondaryFinalNarrow.xcresult) · [选择训练日期](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/coach-plan-date-picker.png) · [窄屏最大字号互换](/Users/edward/.codex/visualizations/2026/11/24/01a20bca-276a-72b2-801c-87fff7ad9dd1/ui-rollout-native/swap-confirm-narrow-large.png) |

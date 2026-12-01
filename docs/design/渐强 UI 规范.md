# 渐强 UI 规范

2026-11-24 确立初版基线；**2026-11-30 结合全量瘦身 4 Tab 新基线与 Build 100 真机反馈（C-07），并于 2026-12-01 按用户确认的 C-05「动感平衡风」升级固化为全 App 唯一视觉标准**（见 [REQ-20261130-071853](../requirements/2026-11-30/071853_ui-standards-training-batch1.md)、[REQ-20261130-071816](../requirements/2026-11-30/071816_app-full-slimming.md)）。全量现役页面范围见 [渐强 UI 页面清单](渐强%20UI%20页面清单.md)（瘦身后共 62 项）。

沿用已确认的**极简白底、墨黑、动感荧光绿徽章、真实动作插图与原生轻玻璃**。主导航为 **4 项底栏**：训练、饮食、进展、我的。`TR-01`（训练首页）保持 Build 100 确认的动感首屏视觉；二级页与弹层以「**动感平衡风**」为唯一基准——保留原生 `.inline` 导航栏（不堆砌重复大字页头），统一引入荧光绿圆角运动图标徽章（`SprintIconBadge`）、全动作列表插图缩略图（`ExerciseArtworkView`）与清晰的卡片层次。[疾速极简](../requirements/2026-10-18/175709_sprint-full-app.md) · [轻玻璃](../requirements/2026-11-02/113601_workout-light-glass.md)

## 基础样式由主题定义

| 项目 | 固化规则 |
|---|---|
| 色彩 | **「纯白 × 碳墨黑 × 极光亮绿 × 钛银灰」（Carbon & Volt）**：纯白画布 `AppTheme.background`（`#FFFFFF`）；深碳墨黑 `AppTheme.ink`（`#111518`）用于正文、标题、主按钮与高对比深色徽章/日期块；冷岩灰 `AppTheme.secondaryText`（`#5E6670`）用于辅助说明；冷钛灰 `AppTheme.surface`（`#F4F6F8`）、钛银底 `AppTheme.elevatedSurface`（`#EAEFF3`）与 `1pt` 冷灰描边 `AppTheme.line`（`#E2E7EC`）构成全部中性容器。**保留极光亮绿 `AppTheme.accent`（`#C5F442`）作为唯一高饱和品牌色**（底栏选中胶囊、`TR-01` 首屏徽标、二级页主视觉 `SprintIconBadge(tone: .lime)`、主按钮亮绿标、深碳黑徽章内高亮图标/星期、完成勾章）。**全面禁用发虚浅黄绿（原 `#E8FAC2`）**，所有日期块、互换圆标与高对比次级功能徽章改用「深碳黑 `#111518` 底 + 亮绿/纯白前景」或「冷钛灰 `#F4F6F8` + 细描边」。禁止引入 `AppTheme.purple` 或硬编码系统灰。语义辅助色：完成深翠绿 `#0D7A52`、警示琥珀橙 `AppTheme.orange`（`#D95D16`）、危险红 `#DC2626`。 |
| 字体 | 按信息层级使用系统动态字阶（标题 `.title2.bold()` / `.title.bold()`、分区 `.subheadline.weight(.semibold)`、正文 `.body` / `.subheadline`、辅助 `.caption`）。组表与日期数字使用 `.monospacedDigit()`，长标题可换行。 |
| 间距 | 常规页、列表、表单与弹层统一取 `AppTheme.pageMargin`（`20pt`）横向边距、分区间距 `20–24pt`。高密度训练动作列表与组表统一取 `AppTheme.trainingPageMargin`（`16pt`）。背景和滚动区服从安全区。 |
| 圆角 | 卡片与分组容器 `AppTheme.cardCornerRadius`（`16pt`）；主操作按钮 `AppTheme.primaryButtonCornerRadius`（`15pt`，最小高 `54pt`）；次操作按钮与输入格 `AppTheme.secondaryButtonCornerRadius`（`14pt`，最小高 `48pt`）；日期签与小徽标 `AppTheme.chipCornerRadius`（`10pt`）或 `Capsule`。 |
| 触控 | 独立操作触控区域至少 `44 × 44pt`。图标按钮附可访问名称，整行操作连同行尾提示一起可点。按压、禁用、选中和失败有可感知反馈。 |
| 材质 | 内容层使用白底和实色表面（白底 + `1pt AppTheme.line` 描边，或 `AppTheme.surface` 浅底 + 可选 `1pt AppTheme.line` 描边）。浮动底栏与 iOS 26 导航控件采用原生轻玻璃。旧系统使用材质回退，减少透明度或增强对比时提供实色表面。 |

主题代码位于 [AppTheme.swift](../../FitnessApp/DesignSystem/AppTheme.swift)。旧修饰器 `editorialPage()` 与 `legacyTrainingScreen()` 均转发至 `sprintPage()`。[主题入口](../../FitnessApp/App/Shell/EditorialHomeViews.swift)

## 页面形态与共用组件

> **已取代旧条款（2026-11-30 / 2026-12-01）**：① 旧版规范将 `SprintPageHeader` 列为二级页起点，已由 [REQ-20261130-071853](../requirements/2026-11-30/071853_ui-standards-training-batch1.md)（C-01）取代，二级页与弹层禁止再堆砌重复大字 `SprintPageHeader`；② 旧版 5 Tab 导航已由 [REQ-20261130-071816](../requirements/2026-11-30/071816_app-full-slimming.md) 收口为 4 Tab；③ `071853` 原 C-02A（去除训练首页大绿块徽标）已由 `071816` C-07 真机 Build 100 决定取代，`TR-01` 保留动感视觉；④ `071853` 原 C-01「二级页纯黑白无绿徽章」条款已于 2026-12-01 由 **C-05「动感平衡风」** 升级取代：继续保留 `.inline` 导航无重复标题，但全模块补齐 `SprintIconBadge` 荧光绿圆角运动徽章与全动作列表 `ExerciseArtworkView` 缩略图。

| 页面形态 | 固化规则 |
|---|---|
| 四个首页 | 清晰页面标题、当前上下文与首要入口。`TR-01` 训练首页保留动感首屏徽标与深黑＋荧光绿操作栏；饮食、进展、我的按各自清晰层级收口边距与控件风格。四项底栏显示选中项；系统键盘打开时隐藏底栏，收起后恢复原标签与输入状态。[键盘和导航规则](../requirements/2026-11-13/113148_exercise-icons-keyboard-navigation.md) |
| 页头与导航 | 二级页与弹层统一原生 `.navigationBarTitleDisplayMode(.inline)` 与 iOS 26 轻玻璃导航按钮（返回/取消/完成/更多）。上下文页头统一使用 `SprintContextHeader`（上方小号日期/类别 + 粗体标题 + 右侧 `48pt` 圆角荧光绿运动徽章 `SprintIconBadge(tone: .lime)`）。 |
| 动作列表与排序 | 凡列出训练动作的页面（查看、编辑、调整剩余、手动编排、进行中、动作详情、调整动作、动作排序）均通过 `ExerciseArtworkView` 渲染精确映射动作缩略图（严守 `UUID + 完整原名` 规则，不以相近图冒充）。 |
| 列表与选择 | 使用 `ScrollView` + 白底 `1pt line` 描边分组卡或独立选项卡，每项配语义图标徽章（选中项用 `SprintIconBadge(tone: .lime)` + 墨黑描边，未选配 `AppTheme.surface` 浅灰徽章）与简洁说明，整行可点。 |
| 表单与录入 | 取代外观割裂的原生灰色 `Form`，统一使用 `ScrollView` + 顶部实时运动徽章预览头（适用时）+ `SprintFormSection`（带行首轻量图标）+ 标准系统键盘与日期控件。需要原生拖拽排序手柄的页面（如 `TR-12`、`TR-16`）可保留 `List` 并统一纯白底、`AppTheme.surface`/`AppTheme.background` 行背景与 `AppTheme.line` 分隔线。 |
| 详情与图表 | 页头使用 `SprintContextHeader` 描述当前记录，核心指标与来源卡片采用 `16pt` 圆角浅底或描边卡，单位、未知和待确认状态明确。 |
| 主 / 次操作 | 二级页与弹层主操作统一使用 `SprintPrimaryButtonStyle`（纯墨黑、`15pt` 圆角、`54pt` 高；需要强化引导时内嵌 `SprintActionButtonLabel` 左侧荧光绿图标徽章＋右侧箭头，呼应 `TR-01`）。次操作统一使用 `SprintSecondaryButtonStyle`（浅灰底 `14pt`）或 `SprintOutlineButtonStyle`（白底 `1pt line` 描边 `14pt`，同 `TR-14` 加减组/备注键）。 |
| 确认弹层 | 顶部原生导航给当前任务、返回与关闭；预览在 `16pt` 浅底或描边卡内逐项列出变化，底部紧跟范围说明与 `SprintPrimaryButtonStyle` 确认按钮。长内容可滚动，主操作位于安全区。 |
| 空态、错误和待确认 | 状态文字解释当前信息和可用操作，重要反馈同时用文字与符号表达。无记录、无数值和待确认沿用原业务含义。 |
| 系统界面 | 相机、照片、JSON/CSV 文件选择、系统分享、通知与 Apple 健康授权沿用原生界面。接入页面验收触发、取消、拒绝、返回和权限状态。 |

## 基准样板（选择、确认、查看计划与进行中训练）

| 样板 | 规则 |
|---|---|
| 选日期（`TR-10`） | 当前课次使用 `softCardSurface()` 浅底描边卡和 `accentSoft` 日期签；候选列表放入白底 `1pt line` 描边卡，按日期对齐、整行可点、内部轻分隔线。大字号纵向排版，空候选独立说明。 |
| 确认互换（`TR-10`） | 同一弹层内推入原生预览。常规字号使用可展开小弹层，两天在同一张浅底描边卡内并排，中间使用 `accentSoft` 互换标记；大字号纵排。确认按钮使用 `SprintPrimaryButtonStyle` 紧随范围说明。 |
| 查看计划（`TR-07`）与编辑/确认计划（`TR-08`） | 复用训练动作图、动作行、组号和列定义；数值只读或按编辑态清晰区分。确认态先列变更卡，完整计划可展开。 |
| 进行中训练（`TR-14`） | 复用同一动作行、数字格几何和组号；编辑格浅灰底、完成圈清晰区分、`+ 加组`/`− 减组`/`备注` 采用白底描边键。核对键盘、已有输入、完成状态与原训练逻辑。 |

[互换规则](../requirements/2026-11-18/094016_editable-training-plans.md) · [查看计划组表规则](../requirements/2026-11-23/143041_saved-plan-training-rows.md) · [共用训练组表](../../FitnessApp/Features/Workout/TrainingExerciseHeader.swift)

## 每条页面记录都要有进入方式和证据

1. 新增或改动自有页面时，在 [渐强 UI 页面清单](渐强%20UI%20页面清单.md) 登记 ID、入口、页面形态和验收状态。
2. 源码优先复用 `AppTheme.swift` 共用常量与视图组件；任何例外尺寸、圆角或配色须有明确业务原因。
3. 在隔离模拟器核对适用状态并产出原生截图；逐页核验通过并经本人确认后，方可将该页标记为 `已验收`。
4. 记录运行版本、设备、入口、状态、截图和验收结果。模拟器结果、主预览模拟器与真机人工体验分开登记。

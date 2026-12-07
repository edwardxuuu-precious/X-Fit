# PeakEra UI 规范

> 2026-12-03 品牌说明：App 对外显示名已更新为 **PeakEra**（2026-12-02 曾暂定为 Upcrest，2026-12-03 定稿更名为 PeakEra），图标沿用 Carbon & Volt **Kinetic Stack**（见 [REQ-20261202-081524](../requirements/2026-12-02/081524_upcrest-kinetic-stack-brand.md)）；本文件与页面清单已于 2026-12-07 经用户确认正式由原「渐强 UI 规范 / 页面清单」更名为 `PeakEra UI 规范.md` / `PeakEra UI 页面清单.md`，并同步更新全部相对链接（替代原保留旧文件名条款，见 [REQ-20261207-075103](../requirements/2026-12-07/075103_peakera-design-docs-rename.md)）。

2026-11-24 确立初版基线；2026-11-30 结合全量瘦身 4 Tab 新基线，2026-12-03 统一无框轻层与 6 级直体等宽字阶，**2026-12-06 经用户明确确认并正式升级为「PeakEra 全局 2.0 · 静奢碳黑 × 极光亮绿（Quiet Carbon & Volt）」**（见 [REQ-20261206-140321](../requirements/2026-12-06/140321_peakera-2-0-tr-03-s1.md)），正式替代 2026-12-01 旧版「二级页统一加 48pt 亮绿图标盒」与「白底 1pt line 描边卡」条款。全量现役页面范围见 [PeakEra UI 页面清单](PeakEra%20UI%20页面清单.md)（瘦身后共 62 项）。

沿用已确认的**纯白高留白画布、碳墨黑、`<2%` 单焦点极光亮绿、严格零线框、动作页真实插图与原生轻玻璃**。主导航为 **4 项底栏**：训练、饮食、进展、我的。`TR-01`（训练首页）保持 Build 114 已验收视觉；日程/历史/模板等清单页以 `TR-03 S1`（连续打卡丝带＋对称轻玻璃顶栏＋`3.5pt` 极细色条轻卡）为基准；动作计划/执行/动作库继续保留真实动作图示 `ExerciseArtworkView`。[疾速极简](../requirements/2026-10-18/175709_sprint-full-app.md) · [轻玻璃](../requirements/2026-11-02/113601_workout-light-glass.md) · [全局 2.0 沉淀](../requirements/2026-12-06/140321_peakera-2-0-tr-03-s1.md)

## 基础样式由主题定义

| 项目 | 固化规则 |
|---|---|
| 色彩 | **「纯白 × 碳墨黑 × 极光亮绿 × 钛银灰」（Quiet Carbon & Volt 纯 5 色主体系）**：纯白画布 `AppTheme.background`（`#FFFFFF`）；深碳墨黑 `AppTheme.ink`（`#111518`）用于正文、标题、主按钮、力量色条与部分完成进度环；冷岩灰 `AppTheme.secondaryText`（`#5E6670`）用于辅助说明；冷钛灰 `AppTheme.surface`（`#F4F6F8`）、连续打卡丝带 `AppTheme.streakRibbon`（`#EFF2F5`）、分区呼吸线 `AppTheme.breathingDivider`（`#EEF1F4`）与 `0.5pt` 内部分隔线 `AppTheme.line`（`#E2E7EC`）构成全部中性容器。**极光亮绿 `AppTheme.accent`（`#C5F442`）严格控制在单屏 `<2%`，一屏只允许 1 个当前焦点（如日历今日圆标或筛选选中胶囊）＋底栏当前 Tab，退出二级页大图标盒与列表重复高亮**。**全面禁用发虚浅黄绿（原 `#E8FAC2` / `#EFFFD0`）与橄榄绿第三色**。语义辅助色：完成深翠绿 `AppTheme.completedGreen`（`#0D7A52`，仅用于完成勾、已完成极细色条与状态字）、危险红 `AppTheme.danger`（`#DC2626`）与柔和危险底 `AppTheme.dangerSoft`。 |
| 字体 | 统一采用 `AppTheme.Typography` **6 级直体等宽字阶**（SF Pro / PingFang SC，非斜体、非圆体、无 `.weight(.black)`）：L1 `heroMetric`（`.title` Bold 等宽数字）、L2 `pageTitle`（`.title2` Bold）、L3 `sectionTitle`（`.headline` Semibold）、L4 `body`/`bodyRegular`（`.subheadline` Semibold/Regular）、L5 `subheadline`（`.footnote` Medium）、L6 `caption`（`.caption` Medium 等宽数字，下限 `12pt`）。唯一显式登记的斜体动感例外为 `TR-01` 训练首页英雄区。 |
| 间距 | 常规页、列表、表单与弹层统一取 `AppTheme.pageMargin`（`20pt`）横向边距、分区间距 `20–24pt`。高密度训练动作列表与组表统一取 `AppTheme.trainingPageMargin`（`16pt`）。背景和滚动区服从安全区。 |
| 圆角 | **三档统一收口（2026-12-06 固化）**：英雄/大容器卡 `AppTheme.heroCardCornerRadius`（`24pt`）；标准列表/功能轻卡 `AppTheme.standardCardCornerRadius`（`20pt`）；主操作按钮 `AppTheme.primaryButtonCornerRadius`（`16pt`，最小高 `54pt`）；旧轻层兼容值 `16pt` / 次操作 `14pt` 逐步向三档收口；搜索栏与筛选标签统一 `Capsule` 无框胶囊。 |
| 触控 | 独立操作触控区域至少 `44 × 44pt`。图标按钮附可访问名称，整行操作连同行尾提示一起可点。按压、禁用、选中和失败有可感知反馈。 |
| 材质与零线框 | **2026-12-06 升级固化（[REQ-20261206-140321](../requirements/2026-12-06/140321_peakera-2-0-tr-03-s1.md)）**：严格零线框，全面废除白底 `1pt` 卡片描边与框套框。纯白画布上中性容器统一使用 `AppTheme.surface`（`#F4F6F8`）无框实色轻层，仅大分区边界或高密度组表内部保留 `0.5pt` 极淡分隔线。顶部导航栏按钮与浮动底栏采用对称的原生轻玻璃，禁止在同一顶栏混拼玻璃键、浅灰胶囊与实心黑圆。 |
| 图形三层分工 | ① **清单/日程/历史页**（`TR-03`、`HI-01`、`EX-02`）：无图标，统一 `PeakAccentRowCard`（`3.5pt` 极细竖色条＋2 行字＋行尾 `PeakStatusMark`）；② **动作计划/执行/动作库页**（`TR-07`、`TR-12`、`TR-14`、`EX-03`）：保留精确映射真实动作图示 `ExerciseArtworkView`；③ **操作入口与导航键**（`<`、`+`、双列触感卡）：保留极简功能符号。 |
| 去防御性文案 | 界面禁用免责声明、数据留存承诺、系统自证式长句（如“历史记录仍会完整保留”“不自动上传”“仅交换这两堂课”）；仅保留真正阻断操作的错误提示与不可逆删除的简短确认。 |

主题与公共组件单一真源位于 [AppTheme.swift](../../FitnessApp/DesignSystem/AppTheme.swift)，离线可视目录见 [组件图鉴.html](组件图鉴.html)，App 内 `#if DEBUG` 设置页提供「UI 组件图鉴」（`DesignSystemGalleryView`），静态门禁脚本见 [xfit-check-ui-components.py](../../scripts/xfit-check-ui-components.py)。旧修饰器 `editorialPage()` 与 `legacyTrainingScreen()` 均转发至 `sprintPage()`。[主题入口](../../FitnessApp/App/Shell/EditorialHomeViews.swift)

## 公共组件统一与专门组件白名单（2026-12-06 全局 2.0 升级）

- **全局 2.0 六大核心组件（`Peak*`，[REQ-20261206-140321](../requirements/2026-12-06/140321_peakera-2-0-tr-03-s1.md)）**：
  - `PeakEditorialHeader`：大字杂志感上下文页头（如 `12月 2026 ∨`＋右侧紧凑进度 `4 / 10 练`）；存在大字页头时导航栏居中留白，左右保持对称轻玻璃按钮。
  - `PeakCalendarStrip`：统一日历内核（支持两周/整月切换、同一行 `>=2` 连续当月已练日 `#EFF2F5` 浅灰丝带、2 色圆点、今日唯一 `#C5F442` 圆标、底部拖拽条＋`0.5pt` 呼吸线与左右滑切月）。
  - `PeakAccentRowCard`：`20pt` 无框轻卡＋左侧 `3.5pt` 极细竖色条（已完成翠绿 / 力量碳黑 / 有氧冷灰 / 跳过淡灰）＋最多 2 行文字＋行尾 `PeakStatusMark`。
  - `PeakStatusMark`：全局 6 态行尾微符号（完成裸翠绿 `✓`、部分完成碳墨进度环、进行中 `▶`、待练 `›`、已跳过 `⏭`、无明细 `doc`）。
  - `PeakSectionEyebrow`：统一 `13pt Semibold` 分区眉标，与内容轴垂直对齐。
  - `PeakTactileActionCard`：底部双列 `20pt` 无框触感行动卡标准组件。
- **统一搜索栏**：全 App 仅允许使用 `SprintSearchBar`（纯 SwiftUI）与 `SprintBufferedSearchBar`（底层 `UISearchBar`，保留中文 IME 防抖与 `searchFields` 语义），统一外观为纯 `#F4F6F8` 无框胶囊（最小高 `44pt` + 放大镜 + 非空清除键），禁止在页面内手写搜索框。
- **统一筛选胶囊**：统一使用 `SprintFilterChip`（未选 `#F4F6F8` 无框、选中 `#C5F442` 实心无框），覆盖动作库大/小肌群筛选与肌群图选择页。
- **统一 4 级无框按钮**：`SprintPrimaryButtonStyle`（碳墨黑 `54pt`）、`SprintActionButtonStyle`（碳墨黑 + 左侧亮绿标 `54pt`）、`SprintSecondaryButtonStyle`（冷钛灰 `48pt`）、`SprintDestructiveButtonStyle`（柔红底 + `#DC2626` `48pt`）。全面禁用系统 `.bordered` / `.borderedProminent`。
- **专门组件登记白名单（`DesignSystemSpecializedRegistry`，共 7 项）**：`TR-01`（训练首页动感英雄区）、`TR-06`（日程感知纯白无框调期月历）、`TR-10`（互换双列结果卡）、`TR-14`（进行中训练高频组表）、`PR-01`（进展动能数据舞台：单屏至多 1 张哑光碳黑 `#111518` 舞台卡，承载暗房 3 阶极光亮绿肌群热力图与体重趋势曲线，见 [REQ-20261206-202339](../requirements/2026-12-06/202339_pr-01-p1-b.md)）、`ExerciseArtworkView`（UUID+原名精确动作图示，含动作库全列表）、`TrainingMuscleFigure`（300×600 解剖肌群互动图）。（原 `NU-01` 碳黑拍记舞台已于 2026-12-07 回归纯白轻灰规范并移出白名单，见 [REQ-20261207-103947](../requirements/2026-12-07/103947_nu-01-light-capture-deck.md)。）交互轻卡按压阻尼统一复用 `AppTheme.swift` 公共 `PeakTactileCardButtonStyle`。未登记于白名单的页面禁止自建私有 `ButtonStyle` 或异构控件。

## 页面形态与共用组件

> **已取代旧条款（2026-11-30 / 2026-12-01 / 2026-12-06）**：① 旧版规范将 `SprintPageHeader` 列为二级页起点，已由 [REQ-20261130-071853](../requirements/2026-11-30/071853_ui-standards-training-batch1.md)（C-01）取代；② 旧版 5 Tab 导航已由 [REQ-20261130-071816](../requirements/2026-11-30/071816_app-full-slimming.md) 收口为 4 Tab；③ **2026-12-06 由 [REQ-20261206-140321](../requirements/2026-12-06/140321_peakera-2-0-tr-03-s1.md) 经用户明确同意正式取代**：废除 2026-12-01 旧条款「二级页统一加 `48pt` 亮绿 `SprintIconBadge`」及「白底 `1pt line` 描边卡」，统一升级为 **PeakEra 全局 2.0（零线框无描边＋`<2%` 单焦点亮绿＋图形三层分工＋`Peak*` 六大核心组件）**。

| 页面形态 | 固化规则 |
|---|---|
| 四个首页 | 清晰页面标题、当前上下文与首要入口。`TR-01` 训练首页保留 Build 114 已验收的碳黑＋亮绿视觉与底部双列触感卡；饮食、进展、我的按全局 2.0 收口边距与无框轻层。四项底栏显示选中项；系统键盘打开时隐藏底栏，收起后恢复原标签与输入状态。[键盘和导航规则](../requirements/2026-11-13/113148_exercise-icons-keyboard-navigation.md) |
| 页头与导航 | 二级页与弹层统一原生 `.navigationBarTitleDisplayMode(.inline)` 与对称的 iOS 26 原生轻玻璃导航按钮；需要大字上下文时使用 `PeakEditorialHeader` 并将导航居中标题留白，避免双标题打架。 |
| 动作列表与排序 | 凡列出训练动作的页面（查看、编辑、调整剩余、手动编排、进行中、动作详情、调整动作、动作排序）均通过 `ExerciseArtworkView` 渲染精确映射动作缩略图（严守 `UUID + 完整原名` 规则，不以相近图冒充）。 |
| 日程 / 历史 / 清单页 | 严格零线框，优先复用 `PeakCalendarStrip` + `PeakSectionEyebrow` + `PeakAccentRowCard`（`20pt` 无框浅灰轻卡 + `3.5pt` 极细色条 + 2 行字 + 行尾 `PeakStatusMark`），整页垂直对齐轴不超过 2 条，不堆砌杂乱小图标。 |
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

1. 新增或改动自有页面时，在 [PeakEra UI 页面清单](PeakEra%20UI%20页面清单.md) 登记 ID、入口、页面形态和验收状态。
2. 源码优先复用 `AppTheme.swift` 共用常量与视图组件；任何例外尺寸、圆角或配色须有明确业务原因。
3. 在隔离模拟器核对适用状态并产出原生截图；逐页核验通过并经本人确认后，方可将该页标记为 `已验收`。
4. 记录运行版本、设备、入口、状态、截图和验收结果。模拟器结果、主预览模拟器与真机人工体验分开登记。

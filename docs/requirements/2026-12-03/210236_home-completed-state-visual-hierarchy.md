# 需求：训练首页已完成状态视觉层级与项目图标统一

- 需求 ID：`REQ-20261203-210236`
- 创建时间：`2026-12-03 21:02:36 +0800`
- 来源：用户直接请求（附 12 月 3 日训练首页真机截图）
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 21:00:56 +0800`（真机覆盖安装与 `C-04` 选 A 于 `2026-12-03 21:35 / 21:43` 明确授权）
- 用户确认摘要：`用户于 2026-12-03 21:00 确认方案 A（A1 深翠实底＋当天项目真实 icon＋完成圆章＋满格进度条＋纯白降阶查看记录次按钮）、满额「已完成」与未满组琥珀「已记录」，并一并统一多场卡片、单场英雄区与日期条完成勾；审阅原生实拍后于 21:35 授权覆盖安装手机，并于 21:43 就 C-04 确认选 A（基于 HEAD 96ca5a6 纯净隔离交付 Build 111，不带入并发未完成需求 REQ-20261203-210531），不提交 Git。`
- 状态：`真机待验收`
- 关联需求：[同日多场运动首页与独立记录](../2026-11-16/180331_same-day-workouts-home.md)、[首页日期标记按训练结束状态显示](../2026-11-23/115239_home-date-finished-marker.md)、[全 App 公共 UI 组件、6 级直体字体与去防御性文案大一统](113512_ui-components-typography-and-copy-unification.md)
- 目标版本/阶段：PeakEra `0.5.0`（Build `111`）已纯净隔离覆盖安装至 `Edward_iPhone`，待本人体验验收（未提交 Git）

## 用户原始需求

> 这里的已完成很不直观啊
>
> 方案A可以但是方案A的那个icon怎么不显示
>
> icon要用今天的训练项目的icon啊，用已完成，一并统一
>
> 满意 可以安装
>
> A

## 目标

- 在 `TR-01` 训练首页彻底拉开「待开始 / 进行中」与「已完成 / 部分完成」的视觉层级，让用户在 0.2 秒内分辨未完成与已完成项。
- **使用当天训练项目的真实运动 icon**：多场卡片与单场英雄区均精确解析对应训练项目图标（修复 `.session` 原硬编码 `"dumbbell"` 导致下肢等训练未取项目图标的问题，以及 `hero` 中 `cardio?.symbolName` 优先级）；待开始的有氧「记录有氧」主按钮同步改用当天有氧项目 icon，去掉易误导成已完成的 `✓`。
- **方案 A（A1）完成态视觉统一**：
  - 满额完成（满组力量、有氧、跳绳、已确认 Apple Watch 骑行）：右上角 48pt 与单场 124pt 徽标切换为深翠绿 `AppTheme.completedGreen`（`#0D7A52`）实底＋纯白当天项目图标＋墨黑亮绿对勾小圆章；状态胶囊用浅翠语义底＋深翠粗体「已完成」；力量组数下增满格深翠细进度条与 `100%`；卡片底部「查看记录」降阶为纯白无框次按钮（配 32pt 浅翠勾选图标块）。
  - 部分完成（未满组如 `17 / 20`）：徽标与角标用琥珀橙 `AppTheme.orange`（`#D95D16`），保留「已记录」状态胶囊与按比例着色的进度条及百分比，不与满额完成混淆；最大辅助字号下组数自动双行防折。
  - 待开始卡片状态胶囊改纯白 `#FFFFFF` 底，修复原 `#F4F6F8` 胶囊在同色卡片内隐身问题；「查看计划」披露箭头改为后置标准顺序。
  - 顶部连续日期条（`TrainingDateTile`）已结束训练日 `checkmark.circle.fill` 统一着色为深翠绿 `AppTheme.completedGreen`。（**已于 2026-12-03 22:47 被 [REQ-20261203-224822](224822_tr01.md) 按用户决定 `C-01=A` 取代为纯碳墨黑 `#111518`；本需求其余已完成/部分完成卡片与徽标视觉保留**）

## 非目标与边界

- 不修改 SwiftData 模型、历史训练记录、完成统计口径、多场排序规则、`TrainingDayFeedback` 文本逻辑与既有 `accessibilityIdentifier`。
- 不违反 Carbon & Volt 配色与组件守卫（0 禁用浅黄绿、0 新增未登记 `ButtonStyle`、0 嵌套灰框线）。
- 真机安装严守 `C-04` 选 A 边界：基于 `HEAD 96ca5a6` 纯净隔离仅带入 `EditorialHomeViews.swift` 与 Build `111`，不卸载、不清容器、不带入并发未完成需求 `REQ-20261203-210531`，不执行 `git commit` / `git tag`。

## 当前事实

- `Edward_iPhone`（`00008150-001E49912122401C`）已完成 PeakEra `0.5.0 (111)` 纯净覆盖安装与自动启动回读，安装前后 25 张核心表与 9 张原图 `100%` 守恒（`tables=25->25, rows=3809->3809, photos=9->9`）；主工作区 `project.yml` 与 `FitnessApp.xcodeproj/project.pbxproj` 已同步递增至 `111`。
- 主预览模拟器 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）保留真实手机数据副本并正常运行本版；独立测试模拟器 `iPhone 17 Test` 已关机，隔离构建临时 worktree 已清理。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 静态规范门禁通过（0 禁用色、0 违规按钮样式、0 字体漂移） | P0 | STATIC | `python3 scripts/xfit-check-ui-components.py` 与 `git diff --check` 退出码 0 |
| AC-02 | 双场（待开始+满额已完成）、部分完成（17/20）、有氧/跳绳/手表骑行、单场英雄区与日期条视觉层级清晰，全部使用当天对应项目真实 icon，常规与大字号无裁切且触控 ≥ 44pt | P0 | SIM-UI / VISUAL | 隔离模拟器原生实拍逐张目视核验通过 |
| AC-03 | 单元测试与首页相关全量 UI 回归通过（`RedesignUITests:193` 同步为「已完成」，部分完成与手表计数断言全通） | P0 | UNIT / SIM-UI | `FitnessAppTests` 全量与目标 UI 套件 0 failures |
| AC-04 | 通用 `iPhoneOS` Release 构建通过，主预览模拟器覆盖安装且保留手机真实数据快照 | P1 | GENERIC-BUILD / SIM-DATA | Release `** BUILD SUCCEEDED **`，主预览模拟器正常无参启动并实拍核验 |
| AC-05 | 纯净隔离 Build `111` 覆盖安装至 `Edward_iPhone`（不卸载不清容器）、版本与启动回读成功、安装前后 25 表与原图零减少 | P0 | DEVICE-INSTALL / DEVICE-DATA | `D00–D06C` 全通，回读 `PeakEra 0.5.0 (111)`，`tables=25->25, rows=3809->3809, photos=9->9` |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 已完成卡片形态（A1 深翠实底 / A2 钛银 / A3 亮绿 / B 紧凑条） | `TR-01` 多场卡片与项目 icon 识别 | 选择视觉形态与图标画法 | 选方案 A（A1），且必须使用当天训练项目真实 icon | 已决并落码 |
| C-02 | 满额完成改「已完成」vs `RedesignUITests:193` 断言 `staticTexts["已记录"]` | 满组完成文案与既有 UI 测试 | 满额是否统一改为「已完成」并更新该断言，未满组保留「已记录」 | 确认用「已完成」，同步更新满额断言并保留未满组「已记录」 | 已决并落码 |
| C-03 | 改动范围（仅多场卡片 vs 多场＋单场已完成英雄区＋日期条深翠勾） | `TR-01` 全页一致性 | 是否一并统一单场英雄区与日期条 | 确认一并统一 | 已决并落码 |
| C-04 | 手机现装 `0.5.0 (110)` 覆盖升级 `111` vs 工作区并发未完成需求 [REQ-20261203-210531](210531_assisted-dip-artwork-and-machine-assistance.md)（状态 `开发中`，明确「本轮不装真机」，含 `TrainingModels.swift`、`ExerciseCatalogService.swift` 今日快照启动迁移与新配图改动） | 真机交付版本范围与真机数据库迁移边界 | 选 A（推荐：基于 `HEAD 96ca5a6` 隔离纯净构建仅含本次 `EditorialHomeViews.swift` 的 Build `111` 覆盖安装，不带入 `210531`）或选 B（先补全 `210531` 验证后合并装入 Build `111`） | 用户于 `2026-12-03 21:43` 明确选 A | 已决并执行 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 / AC-02 | [EditorialHomeViews.swift](../../../FitnessApp/App/Shell/EditorialHomeViews.swift)（`HomeCompletionVisualState`、`HomeWorkoutBadge`、`HomeCompletionProgressBar`、`EditorialCompletedAction`、`SprintTrainingEmblem` 完成态、`TrainingDateTile` 深翠勾、`entryCompletionMetric` 大字号防折、`dayEntryCard`/`watchRideCard`/`actualLink`/`hero` 项目图标与状态层级） | `xfit-check-ui-components.py` / 隔离模拟器与主预览模拟器原生实拍 | 已实现并交付真机 |
| AC-03 | [RedesignUITests.swift](../../../FitnessAppUITests/RedesignUITests.swift)（L193 满额完成断言同步为「已完成」） | `FitnessAppTests`（650 项） / 25 项首页 UI 回归 | 已验证 |
| AC-05 | [project.yml](../../../project.yml)、[project.pbxproj](../../../FitnessApp.xcodeproj/project.pbxproj)（`CURRENT_PROJECT_VERSION: 110 -> 111`） | `scripts/xfit-stage-validation.sh device`（Run ID `20261203-home-completed-build111`） | 已覆盖安装至真机 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 本地静态检查 | `xfit-check-ui-components.py` 与 `git diff --check` 退出码 0 | 92 份 Swift 文件 + 离线图鉴 0 违规；`git diff --check` 0 告警（隔离 worktree 亦复核通过） | PASS | 2026-12-03 21:16 / 21:44 复核 | 0 `.bordered`、0 禁用色、0 未登记 `ButtonStyle`、0 字体漂移 |
| AC-03 / 单元/服务测试 | `FitnessAppTests` 全量通过 | 650 executed, 11 skipped, 0 failures (16.64s) | PASS | `/tmp/xfit-home-completed-unit.log` | 隔离 `iPhone 17 Test` |
| AC-02 / AC-03 / 模拟器 UI 与原生实拍 | 首页全状态 UI 回归通过 + 逐张原生截图目视核验 | 两轮共 25 项独立首页 UI 用例全通、0 failures（`RedesignUITests` 11/11、`AppleWatchCyclingUITests` 3/3、`CardioWorkoutUITests` 6/6、`TrainingDateMenuUITests` 3/3、`TrainingCoachUITests` 1/1、`TrainingExperienceUITests` 1/1）；首轮目视发现大字号 `17 / 20` 折行，改为双行防折排版后复测并目视核验通过 | PASS | `/tmp/xfit-home-completed-ui.log`、`/tmp/xfit-home-completed-ui2.log`、`/tmp/xfit-home-completed-shots2/` | 独立测试模拟器用毕已关机 |
| AC-04 / 通用 iPhoneOS 构建 | `generic/platform=iOS` Release 无签名构建通过 | `** BUILD SUCCEEDED **` | PASS | `/tmp/xfit-home-completed-release.log` | `CODE_SIGNING_ALLOWED=NO` |
| AC-04 / 主预览模拟器 | 覆盖安装且保留手机真实数据副本 | 覆盖安装至 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）并无测试参数启动，实拍确认 12/03 真实双场与日期条深翠勾完整清晰 | PASS | 会话实拍 `primary-sim-home-verified.png` | 手机只读，未清容器，未回写手机 |
| AC-05 / 真机覆盖安装与启动回读 | `Edward_iPhone` 纯净隔离覆盖安装 Build `111`（不卸载不清容器）并自动启动回读 | `D00–D05C` 全通：签名与 entitlements 校验通过，覆盖安装后回读 `PeakEra 0.5.0 (111)` 并成功自动拉起 | PASS | [summary.md](../../../outputs/stage-validation/20261203-home-completed-build111/summary.md)、[D05B.log](../../../artifacts/stage-validation/20261203-home-completed-build111/D05B.log)、[D05C.log](../../../artifacts/stage-validation/20261203-home-completed-build111/D05C.log) | 隔离 worktree 仅含 `EditorialHomeViews.swift` + Build `111` |
| AC-05 / 活动 App Group 数据回读 | 安装前后全库 25 表 WAL 完整性与记录/原图守恒 | `D01/D02/D06A/D06B/D06C` 全通：`tables=25->25, rows=3809->3809, photos=9->9`（25 张表逐表零增减，无并发迁移副作用） | PASS | [pre-install-to-post-install.txt](../../../artifacts/stage-validation/20261203-home-completed-build111/device-audit/pre-install-to-post-install.txt)、[D06C.log](../../../artifacts/stage-validation/20261203-home-completed-build111/D06C.log) | 安装前后完整只读备份已留存 |
| 真机自动化 | 未授权本次运行真机 XCTest | `D07 NOT_RUN` | NOT_RUN | [summary.md](../../../outputs/stage-validation/20261203-home-completed-build111/summary.md) | 需要阶段固化时开启 `XFIT_ALLOW_DEVICE_TESTS=1` |
| 真人体验验收 | 本人在真机自然体验并确认 | 待本人真机上手反馈 | BLOCKED_HUMAN | [真机人工测试清单.md](../../../outputs/stage-validation/20261203-home-completed-build111/%E7%9C%9F%E6%9C%BA%E4%BA%BA%E5%B7%A5%E6%B5%8B%E8%AF%95%E6%B8%85%E5%8D%95.md) | 不由脚本代填，不标 `GO` |

## 已执行动作

- `2026-12-03 18:41–20:58`：完成只读代码/测试核查与两轮交互对比 HTML 预览（先对现状 vs 方案 A/B，再细化方案 A 图标画法与显式 SVG 尺寸）。
- `2026-12-03 21:02–21:25`：获用户确认后建档 `REQ-20261203-210236`，在 `EditorialHomeViews.swift` 完成全页完成态视觉与项目图标统一，同步 `RedesignUITests.swift:193`；跑通静态守卫、650 项全量单测、25 项隔离模拟器首页 UI 回归（含目视发现并修复大字号组数折行）、通用 Release 构建与主预览模拟器真实数据覆盖预览。
- `2026-12-03 21:35–21:48`：获用户授权装机并就并发冲突 `C-04` 选 A 后，从 `HEAD 96ca5a6` 建纯净隔离 worktree（仅合入 `EditorialHomeViews.swift` 并升至 Build `111`），经 `scripts/xfit-stage-validation.sh device` 完成安装前备份、签名 Release 构建、不卸载覆盖安装、版本回读（`PeakEra 0.5.0 (111)`）、自动拉起与安装前后 25 表 3809 条记录＋9 张原图逐表守恒核对；随后清理临时 worktree 并同步主工作区版本号至 `111`。

## 结果与遗留项

- 当前结论：**`真机待验收`**（PeakEra `0.5.0 (111)` 已纯净覆盖安装并自动启动至 `Edward_iPhone`，25 表 3809 行与 9 张原图 100% 守恒，未带入并发未完成需求 `REQ-20261203-210531`）。
- 下一步：直接在手机上体验新版训练首页即可；待你真机体验确认后，如要更新验收状态或统一做 `git commit`，随时告诉我。

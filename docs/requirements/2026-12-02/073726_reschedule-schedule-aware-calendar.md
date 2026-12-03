# 需求：调整训练日期内联日程感知月历优化（纯白无框极简终版）

- 需求 ID：`REQ-20261202-073726`
- 创建时间：`2026-12-02 07:37:26 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 11:34:00 +0800`（首轮确认 `2026-12-02 07:37`；二轮确认方向 3 v2 `2026-12-03 08:08`；终轮确认纯白无框零底色极简版 `2026-12-03 11:34`「确认开干」）
- 用户确认摘要：`用户审阅 2026-12-03 方向 3 v2 原生实拍后提出「不喜欢框限设计、去掉字后各种背景色、清理防御性文字」；审阅纯白无框候选方案及 5 屏统一实景预览后明确拍板「这个看起来舒服多了可以就按照这个来吧」「确认开干」。本轮先本地验证并更新主模拟器，不装真机、不提交代码。`
- 状态：`真机待验收`
- 关联需求：`REQ-20261201-204729`（手机端改期 12/03 椭圆机与 12/02 骑行）、`REQ-20261203-113512`（全 App 公共 UI 组件、字体与去防御文案统一）
- 目标版本/阶段：PeakEra `0.5.0`（Build `109`）已覆盖安装至 `Edward_iPhone`，待本人体验验收

## 用户原始需求

> 这个移动很不直观啊，我都不知道能移动去哪里，哪天是有安排具体是干啥的看不见啊，需要先优化这个
> 方向3这个比较合适，但是看起来有点儿奇怪，又出现那个淡绿色了，应该完全替代掉了才对啊，另外就是还需要围绕这个方向继续优化
> 我不喜欢框限设计
> 都不好看，而且里面的字还带了好多不同的背景色太奇怪了
> 这个看起来舒服多了可以就按照这个来吧……确认开干

## 目标

- 将「调整训练日期」（`TR-06` / `RescheduleWorkoutView`）精修为**纯白无框极简终版**：
  1. **纯白画布 + 零嵌套灰框**：移除日历外框、格子描边与快捷胶囊行，顶部仅保留课次摘要与右上角「整月 / 两周」原生轻玻璃切换。
  2. **零文字底色 + 单一视觉焦点**：仅选中目标日使用 `36×36` 极光亮绿实心圆（`#C5F442`），原日期使用 `1.5pt` 细碳黑空心圆（`移出`），其余日期纯裸字 + `4pt` 圆点（`•综合` 碳墨、`•单车` 橄榄绿、`胸✓` 深翠绿 `#0D7A52`、留白空档）；全面清零淡黄绿与彩色字底块。
  3. **底部无框双栏对照卡 + 独立白底胶囊「改为互换」**：单卡 `#F4F6F8` 无描边展示左右变化（`12/3 空档 → 12/5 椭圆机` 或 `12/3 上肢综合 ⇄ 12/4 椭圆机`），同日可互换时右上角提供清晰白底胶囊 `⇄ 改为互换 / 改同日` 切换，正文与预览页均彻底清零防御性说明文案。

## 非目标与边界

- 本轮 **不** 覆盖安装到真机，**不** 执行 `git commit` / `git tag`，**不** 写入 `REQ-20261201-204729` 的手机训练计划包。
- 保留 4 处既有调用方兼容签名，不削弱双力量冲突校验、跨月改期与撤销闭环。

## 当前事实

- 主预览模拟器 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`）保留 `2026-12-02 08:01` 手机真实数据只读快照，已覆盖安装最新签名 Debug 构建（PID 70114，无测试参数正常启动），0 真机写入。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 两周聚焦窗口跨月保留完整周一–周日（含 `11/30 胸✓`），正确识别力量/有氧/完成/冲突与单课可互换对象 | P0 | UNIT / SIM-UI | `TrainingDateMenuTests` 19/19 通过 |
| AC-02 | 纯白无框、零淡黄绿、零文字彩色底块、单一亮绿选中圆、白底胶囊「改为互换」与无框双栏对照卡一屏完整呈现，零防御性文案 | P0 | SIM-UI / DEVICE-MANUAL | 原生真机快照截图（移入空档/同日2项/互换态/展开整月）逐张目视核验通过 |
| AC-03 | 两周/整月切换、跨月改期、取消、预览确认、撤销、力量冲突拦截与 `AccessibilityXXXL` 无回归 | P0 | SIM-UI / UNIT | `FitnessAppTests` 与 `TrainingDateMenuUITests` 全量通过 |
| AC-04 | 通用 `iPhoneOS` Release 构建通过，主预览模拟器真机快照更新完毕待用户评审 | P1 | GENERIC-BUILD / DEVICE-MANUAL | Release 构建 `** BUILD SUCCEEDED **`，主模拟器已更新运行 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 方向 3 v2 网格线/彩色字底块/说明文字 vs 用户「去框限、去文字底色、去防御性文案」偏好 | 视觉复杂度偏高 | 是否改用纯白无框单一亮绿圆方案 | 2026-12-03 用户审阅候选稿后明确拍板「就按照这个来吧」「确认开干」 | 已决并落码 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | [TrainingSchedulePresentation.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Training/Presentation/TrainingSchedulePresentation.swift#L497-L945) | [TrainingDateMenuTests.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessAppTests/TrainingDateMenuTests.swift#L410-L583) | 已实现并本地验证 |
| AC-02 / AC-03 | [ScheduleView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Schedule/ScheduleView.swift#L920-L1665)（纯白无框 `RescheduleWorkoutView`、单一亮绿圆选中态、裸字+圆点、白底胶囊 `⇄ 改为互换`、无框双栏对照卡、去防御性文案）；[EditorialSavedPlanView.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Features/Plan/EditorialSavedPlanView.swift#L147-L160) | [TrainingDateMenuUITests.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessAppUITests/TrainingDateMenuUITests.swift) | 已实现并本地验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01..03 / 本地静态检查 | `xfit-check-ui-components.py` 与 `git diff --check` 退出码 0 | 91 份 Swift + 图鉴 0 违规，`git diff --check` 0 告警 | PASS | 2026-12-03 12:31 终版执行 | 含 `ScheduleView.swift` 最终胶囊微调 |
| AC-01 / AC-03 / 单元/服务测试 | `FitnessAppTests` 全量通过 | 643 executed, 11 skipped, 0 failures；终版微调后复验 `TrainingDateMenuTests` 19/19 通过 | PASS | `/tmp/xfit-unit-test.log` & `/tmp/xfit-final-check.log` | `iPhone 17 Test` |
| AC-02 / AC-03 / 模拟器 UI | `TrainingDateMenuUITests` 24/24 全量通过 | 24/24 全部通过，0 failures；终版微调后复验 `testPlanManagementUsesDateMenuAndPreservesPlansAcrossCancelUndoAndReschedule` 通过 | PASS | `/tmp/xfit-ui-batch1.log`、`/tmp/xfit-ui-batch2.log`、`/tmp/xfit-final-check.log` | 含 `AccessibilityXXXL` 与互换/撤销/冲突 |
| AC-04 / 通用 iPhoneOS 构建 | `generic/platform=iOS` Release 构建成功 | `** BUILD SUCCEEDED **` | PASS | `/tmp/xfit-reschedule-cal-release`（2026-12-03 12:33 终版复核） | `CODE_SIGNING_ALLOWED=NO` |
| AC-02 / AC-04 / 原生实拍与主模拟器 | 真实手机快照下逐张目视核验原生截图并更新主预览模拟器 | 4 张 `TR-06` 真机数据实拍（移入空档、同日2项、互换态、展开整月）目视全部达标；主预览模拟器 `iPhone 17` 已覆盖安装并运行 | PASS | `native-verification-shots/01*.png` & `native-ui-unification-review.md` | 手机只读，0 真机写入 |
| AC-01..04 / 真机覆盖安装 | `Edward_iPhone` 覆盖安装 Build `109`（不卸载不清容器）并回读启动 | `D00–D05C` 全通：已装回读 `PeakEra 0.5.0 (109)` 并成功启动 | PASS | [summary.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261203-123825/summary.md) | 递增 `CURRENT_PROJECT_VERSION` `108 -> 109` |
| AC-01..04 / 活动 App Group 数据回读 | 安装前后 25 表完整性与记录/原图守恒 | `D01/D02/D06A/D06B/D06C` 全通：`tables=25->25, rows=3708->3749, photos=9->9`（零减少；启动后同步入 1 条 12/02 已完成训练） | PASS | [pre-install-to-post-install.txt](file:///Users/edward/Documents/ChatGPT/Fitness%20App/artifacts/stage-validation/20261203-123825/device-audit/pre-install-to-post-install.txt) | 完整安装前后只读备份已留存 |
| AC-01..04 / 真机自动化 | 未要求本次运行真机 XCTest | `D07 NOT_RUN` | NOT_RUN | - | 需要阶段固化时开启 `XFIT_ALLOW_DEVICE_TESTS=1` |
| AC-02 / AC-04 / 真人体验验收 | 本人在手机体验新版 `TR-06` 调期并确认 | 待本人真机体验反馈 | BLOCKED_HUMAN | [真机人工测试清单.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261203-123825/%E7%9C%9F%E6%9C%BA%E4%BA%BA%E5%B7%A5%E6%B5%8B%E8%AF%95%E6%B8%85%E5%8D%95.md) | - |

## 已执行动作

- `2026-12-02 07:37–22:14`：首版整月网格与 3 方向对比迭代，根除淡绿形成方向 3 v2。
- `2026-12-03 08:09–11:34`：根据用户「去框限、去文字底色、去防御文案」反馈完成纯白无框极简版候选评审并获最终确认。
- `2026-12-03 11:35–12:34`：完成 `RescheduleWorkoutView` 纯白无框重写（及审图后将「改为互换」打磨为独立白底胶囊）、全量单测、24/24 UI 回归、Generic Release 构建、真实数据原生截图核验与主预览模拟器更新。
- `2026-12-03 12:38–12:41`：获用户明确放行「可以安装到手机」后，递增 Build `109`，通过 `scripts/xfit-stage-validation.sh device` 完成安装前备份、真机签名 Release 构建、覆盖安装、版本与启动回读及安装前后 25 表与原图守恒核对（`D00–D06C` 全通）。

## 结果与遗留项

- 当前结论：**`真机待验收`**（`PeakEra 0.5.0 (109)` 已覆盖安装至 `Edward_iPhone` 并验证数据守恒）。
- 遗留项：待本人在手机端体验确认；可用新版日历推进 `REQ-20261201-204729` 的 12/03 椭圆机与 12/02 骑行改期。

# 需求：NU-01 饮食首页拍记卡改为纯白轻灰（L-A）并移出白名单

- 需求 ID：`REQ-20261207-103947`
- 创建时间：`2026-12-07 10:39:47 +0800`
- 来源：用户直接请求（统一 4 Tab 纯白轻灰风格）
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-07 10:39:21 +0800`
- 用户确认摘要：`用户于 2026-12-07 10:39 明确确认将 NU-01 饮食首页碳黑拍记卡改为 L-A 纯白轻灰卡（#F4F6F8 24pt + TR-01 同款 #111518 拍照主按钮配无描边 #C5F442 相机芯片 + #FFFFFF 手动记录次按钮），同步替代 REQ-20261206-224517 C-01 条款并将 NU-01 移出 DesignSystemSpecializedRegistry 白名单（8->7）；仅更新主预览模拟器，不提交、不覆盖真机`
- 状态：`已验收`
- 关联需求：部分取代 [REQ-20261206-224517](../2026-12-06/224517_nu-01-n1.md)（替代 `C-01` 碳黑拍记舞台与白名单登记条款，保留其余周历、时间轴、诚实提示与无障碍契约）；对齐 [REQ-20261207-075102](075102_me-01-l1-v3a-me-02-v3.md)（`ME-01` 纯白轻灰）与 [REQ-20261206-140321](../2026-12-06/140321_peakera-2-0-tr-03-s1.md)（PeakEra 全局 2.0）
- 目标版本/阶段：0.5.0 本地预览（待真机验收与统一固化）

## 用户原始需求

> 顺手把 NU-01 饮食首页的碳黑主卡也改成纯白轻灰配色
> （审阅 `Before / L-A / L-B` 三屏对比后选定：`确认改 L-A：轻灰卡 + 墨黑拍照主按钮（对齐 TR-01），同步替代 C-01 并移出白名单`。）

## 目标

- 仅将 `MealRecordingHomeView.swift` 顶部拍记卡由哑光碳黑 `#111518` 改为 `L-A` 纯白轻灰风格（`AppTheme.surface` `#F4F6F8` `24pt` 无框轻卡、`AppTheme.ink` KPI、`AppTheme.line` `0.5pt` 分隔线、`AppTheme.background` 状态胶囊——仅 `assessedCount > 0` 且非未来态点亮 `#0D7A52` `completedGreen` 绿点、`AppTheme.ink` `拍照记录` 主按钮配无描边 `AppTheme.accent` 相机芯片、`AppTheme.background` `手动记录` 次按钮、`AppTheme.elevatedSurface` 未来只读提示条）。
- 将私有视图类型名 `MealCarbon*` 整理为 `MealCapture*` / `MealCameraActionButton` / `MealManualActionButton`，并拆出 `MealCaptureStatusPill`、`MealFutureReadOnlyNotice` 保持类型树扁平。
- 将 `NU-01` 移出 `AppTheme.swift` `DesignSystemSpecializedRegistry`（`8 → 7` 项）与 `docs/design/PeakEra UI 规范.md` 白名单说明（全 App 仅 `PR-01` 保留暗房肌群舞台），并在 `REQ-20261206-224517` 补齐双向替代指针。

## 非目标与边界

- 不修改周历轻卡、`< 年月 >` 与左右滑切周、空周跳转、`3:4` 实拍时间轴、诚实提示句（`未记录只表示没有餐食记录，不代表没有吃。`）、`NU-02` 日期弹层、数据逻辑或 `饮食-*` 无障碍 ID。
- 不执行 `git commit`、`git tag`、推送远端或覆盖真机。

## 当前事实

- 改动前 `NU-01` 为 `REQ-20261206-224517` 实现的 `N1` 碳黑拍记舞台（仅安装于主预览模拟器 `iPhone 17`，尚未覆盖真机）。
- `DesignSystemSpecializedRegistry.entries.count` 由 `DesignSystemGalleryView` 动态读取，无硬编码数量断言。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `L-A` 纯白轻灰落地 + 移出白名单 + 0 静态违规 | P0 | STATIC | 100% 复用 `AppTheme` 常量，`DesignSystemSpecializedRegistry` 减至 7 项，`xfit-check-ui-components.py` 0 违规，双向指针完整。 |
| AC-02 | 饮食纯逻辑单测零退化 | P0 | UNIT | `MealRecordingBehaviorTests` `15/15` 全通过。 |
| AC-03 | 饮食全套 UI 与最大辅助字号（`XXXL`）零退化 | P0 | SIM-UI | `MealPhotoUITests` `9/9` + `TrainingNavigationSettingsUITests` `2/2`（含未来禁用与 `XXXL`）全通过，四态原生截图目检清晰无截断。 |
| AC-04 | Release `.dSYM` 符号扁平 | P0 | GENERIC-BUILD | 无签名 iPhoneOS Release 编译通过，`NU-01` 相关 mangled 符号 `< 2,500B` 且 `FQOy < 15`。 |
| AC-05 | 主预览模拟器保数据覆盖安装 | P1 | SIM-DATA | 签名 Debug 覆盖安装 `iPhone 17` 并正常启动存活，`25` 业务表 / `3,848` 行 / `9` 原图零减少，`quick_check = ok`。 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次纯白轻灰 `L-A` 拍记卡 vs [REQ-20261206-224517](../2026-12-06/224517_nu-01-n1.md) `C-01` 碳黑舞台与白名单登记条款 | `MealRecordingHomeView.swift`、`AppTheme.swift`、`PeakEra UI 规范.md` | 是否替代 `C-01` 碳黑条款并将 `NU-01` 移出白名单 | 2026-12-07 10:39 用户明确确认替代并移出白名单，保留双向指针 | 已决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01~AC-04 | `FitnessApp/Features/Nutrition/MealRecordingHomeView.swift`（`MealCaptureDeck`、`MealCaptureStatusPill`、`MealFutureReadOnlyNotice`、`MealCaptureKPIStrip`、`MealCaptureActionButtons`、`MealCameraActionButton`、`MealManualActionButton`） | `MealRecordingBehaviorTests`、`MealPhotoUITests`、`TrainingNavigationSettingsUITests`、Release `.dSYM` | 已完成 |
| AC-01, C-01 | `FitnessApp/DesignSystem/AppTheme.swift`（`DesignSystemSpecializedRegistry` `8 → 7`）、`docs/design/PeakEra UI 规范.md`、`docs/requirements/2026-12-06/224517_nu-01-n1.md` | `xfit-check-ui-components.py` + 文档核对 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 静态组件门禁 | 0 违规 | `93 Swift files + catalog checked; 0 violations` | PASS | `python3 scripts/xfit-check-ui-components.py` | 零自定义 RGB / 描边 |
| AC-02 / 单元测试 | `MealRecordingBehaviorTests` 全通过 | `15/15 PASS`（`0.073s`） | PASS | `task-1003.log` | 隔离模拟器 `iPhone 17 Test` |
| AC-03 / 模拟器 UI | `11/11` 通过 + 截图目检 | 初轮 `MealPhotoUITests` `7/9`（2 项因 Mac 休眠 `Timed out while synthesizing event`）、`TrainingNavigationSettingsUITests` `2/2`（含 `XXXL`）；唤醒后复跑该 2 项 `2/2 PASS`（`10.2s` / `12.9s`），合计 **`11/11 PASS`**；四态原生实拍目检通过 | PASS | `task-1003.log`、`task-1023.log`、`nu01-live/nu01_light_live_4up.png` | `iPhone 17 Test` 测后已关机 |
| AC-04 / 通用 iPhoneOS Release | 构建成功且符号扁平 | `** BUILD SUCCEEDED **`；`888` 个符号，`max_len = 1,266B`（`< 2,500B`），`max_FQOy = 14`（`< 15`），`0` 违规 | PASS | `task-1023.log` | 符合 `REQ-20261206-153320` |
| AC-05 / 主预览模拟器保数据 | 覆盖安装启动且数据守恒 | 签名 Debug 覆盖安装 `iPhone 17`（`PID 41923` 存活）；安装前后均为 `quick_check=ok`，`tables=25`，`rows=3848`，`photos=9` | PASS | `task-1034.log` | 手机快照 `2026-12-06 20:44` |
| 真机覆盖安装 / 启动 / 数据守恒 | Build `0.5.0 (121)` 保数据覆盖安装 | `D00–D06C` 全通过；回读 `PeakEra 0.5.0 (121)`，`launched_pid=45525 alive=True new_crashes=[]`；`COMPARE OK: tables=25->25 rows=3889->3889 photos=9->9` | PASS | `outputs/stage-validation/20261207-build121-pr01-nu01l-me01/summary.md` | 不卸载、不清容器 |
| 真机自动化（`D07`） | 未授权真机 XCTest | 未执行 | NOT_RUN | — | 需 `XFIT_ALLOW_DEVICE_TESTS=1` |
| 真人体验验收（`D09`） | 真机上手确认 | `2026-12-07 14:40` 用户回复「可以收口 git commit and push main」通过验收 | PASS | 用户确认记录 | `PeakEra UI 页面清单.md` `NU-01/NU-02` 已更新为 `已验收` |

## 已执行动作

- `2026-12-07 08:23–08:26`：只读核查 `MealCarbonCaptureDeck` 与白名单，输出 `Before / L-A / L-B` 严格 `844pt` 三屏对照图与需求确认单。
- `2026-12-07 10:39–10:41`：获确认后建档，完成 `MealRecordingHomeView.swift` `L-A` 改造、`AppTheme.swift` 白名单移除（`8 → 7`）、`PeakEra UI 规范.md` 更新与 `224517` `C-01` 双向替代标记。
- `2026-12-07 10:41–11:24`：通过静态检查、`MealRecordingBehaviorTests`（`15/15`）、`MealPhotoUITests`（`7/9` + 唤醒复跑 `2/2` = `9/9`）、`TrainingNavigationSettingsUITests`（`2/2` 含 `XXXL`）、原生四态截图像素复核及无签名 Release `.dSYM` 审计（`888` 符号、`max_len=1,266B`、`max_FQOy=14`）。
- `2026-12-07 11:24–11:25`：关闭 `iPhone 17 Test`；签名 Debug 覆盖安装主预览模拟器 `iPhone 17` 并正常启动（`PID 41923`）；核验安装前后数据库守恒（`25->25` 业务表、`3,848->3,848` 行、`9->9` 原图，`quick_check=ok`）；生成 `nu01_light_live_4up.png` 并清理 `/tmp/xfit-nu01l-*`。

## 结果与遗留项

- 当前结论：**`已验收`**（已随 `PeakEra 0.5.0 (121)` 覆盖安装至 `Edward_iPhone`，`D00–D06C` 全通过，2026-12-07 14:40 用户确认收口提交推送 `main`；4 个一级底栏中 `TR-01`、`NU-01`、`ME-01` 全部统一为纯白轻灰体系，仅 `PR-01` 保留暗房肌群热力舞台）。
- 备注：`D07` 真机 XCTest 本次未授权保持 `NOT_RUN`。

# 需求：修复旧合并有氧快照单车图标错显

- 需求 ID：`REQ-20261201-165453`
- 创建时间：`2026-12-01 16:54:53 +0800`
- 最后更新：`2026-12-02 07:29:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 16:54:41 +0800`
- 用户确认摘要：`用户明确回复“确认”，按需求确认单修复旧合并有氧快照（单车／椭圆机）在标题明确为单车时的图标消歧问题，不篡改历史快照，执行静态检查、全量单元测试与通用iPhoneOS Release构建。`
- 状态：`真机待验收`
- 关联需求：`REQ-20261201-131338`（[131338_requirement.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/131338_requirement.md)）、`REQ-20261201-214621`（[214621_requirement.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/214621_requirement.md)）、统一合入计划 [0.5.0 (106) 阶段固化测试计划](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md)
- 目标版本/阶段：`0.5.0 (106)`（已合并覆盖安装至 `Edward_iPhone`）

## 用户原始需求

> - `骑单车咋是这个icon`（附 2026-11-27「固定单车连续骑行」已完成卡片截图，图标显示椭圆机 `figure.elliptical`）
> - `好的 要修复`
> - `确认`

## 目标

- 修复 `CardioWorkoutPresentation.plan(_:)` 与 `CardioWorkoutPresentation.actual(_:exercises:logs:)` 的图标解析逻辑：
  - 当冻结快照的动作名或器械属于旧合并项（同时包含「单车/骑行」与「椭圆机」，例如 `轻松单车／椭圆机`、`单车或椭圆机`）时，优先依据 `templateName` 中明确且唯一的运动类型消歧（户外骑行 → `figure.outdoor.cycle`，单车/骑行且不含椭圆机 → `figure.indoor.cycle`，椭圆机且不含单车/骑行 → `figure.elliptical`）；
  - 当 `templateName` 自身同样同时含两者或为泛称（如 `单车／椭圆机 · Zone 2`、`稳定有氧 · 40分钟`）时，保持原有兜底行为不变。
- 让训练首页主卡片、有氧总结/记录弹窗、查看计划页以及 `HomeAppleWatchCycling` 室内单车匹配统一获得正确图标与室内骑行分类。

## 非目标与边界

- 不修改数据库中的任何历史快照与记录（保留 `SessionExercise`、`ScheduledWorkout.planSnapshot`、`SetLog` 及已归档动作 `B14AEC6E` 原样）。
- 不改变「单段有氧」资格判定口径（`CardioWorkoutPresentation.symbol(...) != nil` 及 `plan`/`actual` 非空语义不变）。
- 不改动独立动作（`单车有氧`、`椭圆机`、`户外骑行` 等）既有图标映射，不调整 `ScheduleView` 紧凑列表图标映射。
- 本次默认不执行 `git commit`、`git tag` 或真机覆盖安装。

## 当前事实

- 主模拟器真机数据副本 `default.store` 只读复核：
  - `2026-11-27` 已完成记录 `templateName = "固定单车连续骑行 · 30分钟"`，其冻结 `SessionExercise` 与 `planSnapshot` 均指向已归档合并动作 `B14AEC6E-5425-444A-A00E-82DFE44C54EA`（`exerciseName = "轻松单车／椭圆机"`，`equipment = "单车或椭圆机"`）。
  - 同库中 `2026-11-25` 计划 `椭圆机连续训练 · 30分钟` 也挂接同合并快照；`2026-11-05` 为 `单车／椭圆机 · Zone 2`；`2026-12-01` 的 `单车有氧 · 30分钟` 快照动作名已为 `单车有氧`。
- 代码复核：`CardioWorkoutPresentation.plan` / `actual` 的 `title` 来自 `templateName`，但原实现仅将快照的 `exerciseName` / `equipment` 传给 `symbol(...)`；`symbol(...)` 先判断 `contains("椭圆机")` 再判断 `contains("单车") || contains("骑行")`，导致合并快照一律落到 `figure.elliptical`。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 合并快照（`轻松单车／椭圆机` / `单车或椭圆机`）搭配明确单车标题（如 `固定单车连续骑行 · 30分钟`）时，`CardioWorkoutPresentation.actual` 与 `plan` 均返回 `figure.indoor.cycle`，且不改动快照内容 | P0 | UNIT / SERVICE | `symbolName == "figure.indoor.cycle"`，快照 JSON/字段零变化 |
| AC-02 | 合并快照搭配明确椭圆机标题（如 `椭圆机连续训练 · 30分钟`）仍返回 `figure.elliptical`；标题同时含双器械或泛称时保持原兜底且不丢失有氧资格；独立动作行为不变 | P0 | UNIT / SERVICE | 全部回归单测通过 |
| AC-03 | `HomeAppleWatchCycling` 能将合并快照 + `固定单车连续骑行` 的已完成记录正确识别为 `.indoor` 并参与 Apple Watch 室内骑行匹配 | P1 | UNIT / SERVICE | 匹配单测通过 |
| AC-04 | 本地静态检查、全量 Swift 单元测试、通用 `iPhoneOS` Release 构建全绿 | P0 | STATIC / UNIT / GENERIC-BUILD | 0 失败 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| - | 未发现（与 `REQ-20261201-131338` 保留历史快照边界及现有单测契约一致） | - | - | 用户已明确回复“确认” | 已检查 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01, AC-02 | `FitnessApp/Features/Workout/Services/CardioWorkoutService.swift`（L37–L91：`isCombinedBikeElliptical` / `unambiguousSymbol` / `resolvedSymbol` 接入 `plan` 与 `actual`） | `FitnessAppTests/TrainingDateMenuTests.swift`（L187：`testLegacyCombinedCardioSnapshotDisambiguatesSymbolFromTitleWithoutMutatingSnapshot`） | 已完成 |
| AC-03 | `FitnessApp/Features/Workout/Services/CardioWorkoutService.swift`（下游 `HomeAppleWatchCycling.swift` 自动拿到 `figure.indoor.cycle`） | `FitnessAppTests/AppleWatchCyclingSyncTests.swift`（L186：`testHomeMatchingRecognizesLegacyCombinedSnapshotTitledIndoorCycling`） | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-04 / 本地静态检查/构建 | 本次改动文件 `git diff --check` 无错误 | 退出码 `0`，无空白/冲突标记错误 | PASS | `git diff --check -- FitnessApp/Features/Workout/Services/CardioWorkoutService.swift FitnessAppTests/TrainingDateMenuTests.swift FitnessAppTests/AppleWatchCyclingSyncTests.swift` | 仅检查本需求改动文件，未触碰同仓并行改动 |
| AC-01~04 / 单元/服务测试 | 独立模拟器全量 `FitnessAppTests` 全绿 | **623 tests executed, 11 skipped, 0 failures**（`** TEST SUCCEEDED **`）；新增两项回归单测均通过（各 `0.004s`） | PASS | `/tmp/xfit-cardio-icon-test.log`（`iPhone 17 Test` `EBCB2217-DCC8-4432-9298-4E6A81366362`，`2026-12-01 17:15`） | 主预览模拟器 `iPhone 17` 全程未触碰 |
| AC-__ / 模拟器 UI | 真机真实数据快照下 11/27 首页与训练总结页均显示室内单车图标 | 独立临时模拟器加载 `2026-12-01 16:49` 真机快照实测，11/27「固定单车连续骑行」主卡片与「训练总结」页均已显示 `figure.indoor.cycle`，临时模拟器与临时脚本已清理；主预览模拟器 `iPhone 17` 同步更新为修复后带 App Group 权限的构建并恢复 `16:49` 真机快照 | PASS | `fixed_nov27_cycling_home.png`、`fixed_nov27_cycling_summary.png` | 数据快照时间 `2026-12-01 16:49`（Build 103 手机只读备份） |
| AC-04 / 通用 iPhoneOS 构建 | 无签名 `generic/platform=iOS` Release 构建成功 | `** BUILD SUCCEEDED **`（退出码 `0`） | PASS | `/tmp/xfit-cardio-icon-rel-r2.log`（`xcodebuild build -jobs 4 -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO`，`2026-12-01 19:30`） | 无编译错误 |
| AC-04 / 真机覆盖安装（`D00–D06C`、`D07C`） | 覆盖安装 `0.5.0 (106)` 并回读版本 | 已随统一发布 `0.5.0 (106)`（Run ID `20261202-unified-phone106`）完成真机安全覆盖安装与版本回读；`07:28` 实机 `devicectl` 复核当前已装 `渐强 0.5.0 (106)`，且 `06:57` 后源码零新增改动 | PASS | `docs/releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md`、`artifacts/stage-validation/20261202-unified-phone106/device-final-app-readback.json` | 禁止卸载或清容器 |
| AC-01~04 / 真机自动化（`D07A` / `D07B`） | 真机全量单测全绿；真机 UI 按规则记录 | `D07A` 真机全量单测 `642 executed, 16 skipped, 0 failures`（`PASS`）；`D07B` 真机 UI 显式置 `XFIT_ALLOW_DEVICE_UI_TESTS=0` 记 `BLOCKED_ENV` | PASS (单测) / BLOCKED_ENV (UI) | `artifacts/stage-validation/20261202-unified-phone106/D07A.log`、`outputs/stage-validation/20261202-unified-phone106/summary.md` | 不冒充真机 UI PASS |
| AC-01~04 / 活动 App Group 数据回读（`D08A–C`） | 安装前到测试后核心数据 100% 守恒 | 独立复核 `post-tests/default.store`：`PRAGMA quick_check = ok`，核心计数 `81/510/2034/114/206/40` 与 9 张餐食原图 100% 守恒 | PASS | `artifacts/stage-validation/20261202-unified-phone106/device-data/post-tests/default.store` | 只读复核 |
| AC-__ / 真人体验验收（`D09`） | 本人在真机打开 11/27 卡片与训练总结核对图标 | 待本人在手机查看并填写清单 | BLOCKED_HUMAN | `outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md` | 待真人确认 |

## 已执行动作

- `2026-12-01 16:54`：用户确认需求单，创建正式需求档案 `REQ-20261201-165453`。
- `2026-12-01 16:56`：在 `CardioWorkoutService.swift` 新增 `isCombinedBikeElliptical`、`unambiguousSymbol`、`resolvedSymbol`，接入 `CardioWorkoutPresentation.plan` 与 `actual`，保持有氧资格与历史快照零修改。
- `2026-12-01 16:57`：在 `TrainingDateMenuTests.swift` 与 `AppleWatchCyclingSyncTests.swift` 补充 2 项回归单元测试，覆盖 AC-01~03 全部场景。
- `2026-12-01 17:15`：独立测试模拟器（`iPhone 17 Test`）全量 `FitnessAppTests` 通过（623 executed, 11 skipped, 0 failures）。
- `2026-12-01 19:30`：服务重启后清理残留编译进程，重新执行通用 `iPhoneOS` Release 无签名构建并验证通过（`** BUILD SUCCEEDED **`），同步复核本需求 3 个文件 `git diff --check` 通过。
- `2026-12-02 07:28`：实机 `devicectl` 与 `20261202-unified-phone106` 实库复核确认本需求已包含在 `0.5.0 (106)` 并完成真机安全覆盖安装与 `D07A` 全量真机单测（`06:57` 后 `FitnessApp/` 零新改动），状态更新为 **`真机待验收`**。

## 结果与遗留项

- **当前结论**：`真机待验收`（已随 `0.5.0 (106)` 覆盖安装至 `Edward_iPhone` 并通过 `D00–D06C`、`D07A`、`D07C`、`D08A–C`）。
- **剩余门禁**：`D07B`（真机 UI）为 `BLOCKED_ENV`；`D09`（真机人工体验验收）为 `BLOCKED_HUMAN`，待你在手机上实际查看 11/27 图标后确认；未执行 `git commit / push`。

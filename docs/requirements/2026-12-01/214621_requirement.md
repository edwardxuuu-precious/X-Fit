# 需求：室内单车统一更名为室内单车骑行

- 需求 ID：`REQ-20261201-214621`
- 创建时间：`2026-12-01 21:46:21 +0800`
- 最后更新：`2026-12-02 07:29:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 21:46:02 +0800`
- 用户确认摘要：`用户明确回复“确认”，全面将室内单车统一更名为「室内单车骑行」（取代旧规则「单车有氧」），更新偏好/Skill/App动作定义/编辑预设/配图与说明目录，并按白名单执行启动幂等迁移直接更新真实库中明确室内单车的历史与当前记录标题，最后完成本地测试、Release构建与11/27界面截图核对。`
- 状态：`真机待验收`
- 关联需求：
  - 取代旧室内单车命名（`单车有氧`）与 11/27 历史标题不可改边界：[REQ-20261130-071545](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/071545_cardio-natural-naming-phone98.md)、[REQ-20261201-131338](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/131338_requirement.md)
  - 前置图标修复：[REQ-20261201-165453](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/165453_requirement.md)
  - 统一合入计划：[0.5.0 (106) 阶段固化测试计划](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md)
- 目标版本/阶段：`0.5.0 (106)`（已合并覆盖安装至 `Edward_iPhone`）

## 用户原始需求

> - `这个名字怎么还没换，就叫室内单车骑行就好了`
> - 决策回答：
>   - `A1: 全部统一为「室内单车骑行」（取代旧规则「单车有氧」：同步更新 App 动作名/预设/配图与说明/展示层、训练偏好与 Coach Skill，保留旧别名兼容）`
>   - `A2: 直接修改数据库里 11/27 等历史记录的原始标题字段（需后续真机写库并突破「不改历史原文」旧边界）`
> - `确认`

## 目标

1. 在 `docs/training/用户训练偏好.md` 追加 `CARDIO-NAMING-PREF-20261201-01`，明确取代 `CARDIO-NAMING-PREF-20261130-01` 中的 `单车有氧`，同步更新 `~/.agents/skills/xfit-training-coach/SKILL.md` 与 `~/.codex/skills/xfit-training-coach/SKILL.md`，并在 `REQ-20261130-071545` 与 `REQ-20261201-131338` 中保留双向取代指针。
2. 更新 App 动作定义（`ExerciseCatalogService`）、编辑页有氧预设与图标/副标题解析（`ScheduledPlanEditService`、`ScheduledPlanEditor`），以及配图与说明目录（`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json`），将室内单车标准名称统一为 `室内单车骑行` 并保留 `单车有氧` / `固定单车连续骑行` 旧别名兼容。
3. 在 `ExerciseCatalogService` 新增严格按真实 UUID 白名单与 compare-and-swap 保护执行的启动幂等迁移（进行中训练自动延后；并在 `ConfirmedTrainingPlanService` 新增受控 `"rename"` 审计调整类型以完整保留所有已确认日程的 SHA-256 加密审计链），更新：
   - 活跃动作 `A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11`：`单车有氧` → `室内单车骑行`
   - 已完成场次 `WorkoutSession`（2 条）：`2026-11-27`（`2F285FCD`）与 `2026-10-20`（`2FFB2917`），及对应 `SessionExercise`（`48E8DFD6`、`E20089F2`）
   - 日程 `ScheduledWorkout`（5 条）：`AE8A04C4`、`A576E59B`、`772C5937`、`311D5B5E`、`84EACD86`（同步更新 `templateName`、`planSnapshot[0].exerciseName` 并追加 `"rename"` 审计记录）
   - 一次性模板 `WorkoutTemplate`（5 条）：`0CE4AD73`、`E496FD8A`、`ACED3921`、`E0868209`、`FD9D94A8`
4. 完成本地静态检查、全量单元测试、通用 `iPhoneOS` Release 构建，并更新主预览模拟器与截取 11/27 修复后界面核对。

## 非目标与边界

- 不改动 `2026-11-16 户外骑行`、`2026-11-05 单车／椭圆机 · Zone 2`、`2026-10-14 轻松单车／椭圆机`、`恢复单车／椭圆机 · 抵达日 / 轻松活动`、归档动作 `B14AEC6E` 本身的名称与归档状态。
- 不改动任何历史记录的时长、Level、组次、日期、状态、UUID 与单日/周计划加密审计链；不修改 `SeedDataService.swift`。
- 不改动 `椭圆机`、`跳绳`、`跑步机爬坡`、`户外骑行` 名称。
- 未获额外授权前不执行真机覆盖安装或 `git commit / push`。

## 当前事实

- 基于 `2026-12-01 16:49` Build 103 手机只读备份及主预览模拟器实库回读复核：
  - 启动迁移后 `PRAGMA quick_check = ok`，核心表行数零丢失（`81` 场 / `510` 动作 / `2034` 组 / `114` 日程 / `206` 动作定义 / `40` 餐）。
  - 活跃动作 `A91B4C2E` 已更新为 `室内单车骑行`；`2026-11-27`、`2026-10-20`、`2026-12-02`（顺延后 `AE8A04C4`）、`2026-12-01(skipped)`、`2026-11-20(skipped)` 全部更新为 `室内单车骑行` 前缀；`户外骑行`、`单车／椭圆机 · Zone 2`、`轻松单车／椭圆机` 等非白名单项 0 误改。
  - `ConfirmedTrainingPlanService` 新增 `"rename"` 审计调整类型（仅允许变更 `title` 与 `exercises[i].exerciseName`），真实手机快照回放测试验证所有 `ConfirmedDailyTrainingPlanService.readback` 加密校验全部通过。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 偏好文档、Coach Skill（`.agents` 与 `.codex`）及旧需求双向指针更新为 `室内单车骑行` | P0 | STATIC / DOC | 新规则 `CARDIO-NAMING-PREF-20261201-01` 与双向指针齐全 |
| AC-02 | `ExerciseArtworkCatalog.json` 与 `ExerciseTechniqueCatalog.json` 对 `A91B4C2E` 与 `B14AEC6E` 下的 `室内单车骑行` 精确命中配图与说明，且旧别名仍兼容；`ScheduledPlanEditor` 正确识别 `室内单车骑行` 为室内单车图标与副标题 | P0 | UNIT / SERVICE | 配图、说明、编辑预设与图标单测全绿 |
| AC-03 | 启动幂等迁移将 `A91B4C2E` 与白名单内 2 场 `WorkoutSession` / 2 条 `SessionExercise` / 5 条 `ScheduledWorkout` / 5 条 `WorkoutTemplate` 精准改名为 `室内单车骑行`，完整保留加密审计链、重复执行幂等、进行中训练延后、历史数值与 `户外骑行` / `单车／椭圆机` 零误改、未来用户编辑不被覆盖 | P0 | UNIT / SERVICE | 迁移幂等、审计链回放与守恒单测全绿 |
| AC-04 | 静态检查、全量 Swift 单元测试、通用 `iPhoneOS` Release 构建通过；主预览模拟器与独立截图验证 11/27 主卡片、训练总结页与 12/02「接下来」均显示 `室内单车骑行` + 室内单车图标 | P0 | STATIC / UNIT / SIM-UI / GENERIC-BUILD | 全部 `PASS`，提供修复后截图 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 旧规则 `CARDIO-NAMING-PREF-20261130-01`（`单车有氧`）vs 新要求 `室内单车骑行` | 偏好、Skill、App 活跃动作、编辑预设与配图/说明 | 是否以 `室内单车骑行` 全面取代 `单车有氧` | 用户明确选择全部统一为 `室内单车骑行` 并取代旧规则，保留旧别名与双向指针 | 已决定并实施 |
| C-02 | 既有「不改历史记录原文」边界 vs 直接改写 11/27 等历史标题 | `WorkoutSession` / `SessionExercise` / `ScheduledWorkout` / `WorkoutTemplate` 原始标题字段 | 仅展示层映射还是直接修改数据库标题 | 用户明确选择直接修改数据库里 11/27 等明确室内单车历史记录标题（保留数值、日期、UUID、加密审计链与双器械/户外记录不变） | 已决定并实施 |
| C-03 | 并行需求 `REQ-20261201-165355` / `REQ-20261201-204729` 引用 `AE8A04C4` 及合成夹具 | 启动迁移与并行测试兼容 | 如何避免影响合成测试夹具与并行纠偏审计链 | 采用严格真实 UUID 白名单 + compare-and-swap + `ConfirmedTrainingPlanService` `"rename"` 审计调整，保留 `AE8A04C4` UUID 与审计链，不修改 `SeedDataService.swift` | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/training/用户训练偏好.md`（追加 `CARDIO-NAMING-PREF-20261201-01`）、`~/.agents/skills/xfit-training-coach/SKILL.md`、`~/.codex/skills/xfit-training-coach/SKILL.md`、`docs/requirements/2026-11-30/071545_cardio-natural-naming-phone98.md`、`docs/requirements/2026-12-01/131338_requirement.md` | 文档与指针复核 | 已完成 |
| AC-02 | `FitnessApp/Resources/ExerciseArtworkCatalog.json`、`FitnessApp/Resources/ExerciseTechniqueCatalog.json`、`FitnessApp/Features/Plan/ScheduledPlanEditService.swift`、`FitnessApp/Features/Plan/ScheduledPlanEditor.swift` | `ScheduledPlanEditTests.testNaturalCardioNamesResolveChoicesArtworkAndTechniqueGuides`、`RegressionFixTests.testApprovedBatch2ArtworksAndTechniqueGuidesResolveExactIdentities`、`TrainingDateMenuTests` | 已完成 |
| AC-03 | `FitnessApp/Features/Exercises/Services/ExerciseCatalogService.swift`、`FitnessApp/Features/Training/Services/ConfirmedTrainingPlanService.swift`（新增 `"rename"` 受控审计调整） | `RegressionFixTests.testConfirmedIndoorBikeRenameMigrationUpdatesAllowlistIdempotentlyAndPreservesOthers`、`testConfirmedDuplicateAndCardioSplitMigrationIsIdempotentAndPreservesHistory`、`testReconcileConfirmedEarlyBackSession20261201OnIsolatedRealPhoneSnapshotCopy` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01, AC-04 / 本地静态检查 | 全部改动文件 `git diff --check` 与 JSON 校验通过 | `DIFF_CHECK_OK`，两份目录 JSON 解析有效；`.agents` 与 `.codex` Skill 第 20 行一致生效 | PASS | `git diff --check` + Python `json.load` | 未触碰并行任务文件 |
| AC-02~04 / 单元/服务测试 | 独立测试模拟器全量 `FitnessAppTests` 全绿 | **642 tests executed, 11 skipped, 0 failures**（`** TEST SUCCEEDED **`），含真实手机快照加密审计链回放测试（`0.386s` PASS）与新增白名单迁移/防覆盖回归单测 | PASS | `/tmp/xfit-rename-unit5.log`（`iPhone 17 Test` `EBCB2217-DCC8-4432-9298-4E6A81366362`，`2026-12-01 22:01`） | 测后已关闭测试模拟器 |
| AC-04 / 模拟器 UI 与实库回读 | 主预览模拟器覆盖安装并实库验证迁移，11/27 首页、训练总结与 12/02 预告均显示 `室内单车骑行` + 单车图标 | 主预览模拟器 `iPhone 17` 实库 `quick_check = ok`，核心计数 100% 守恒（`81/510/2034/114/206/40`），11/27 首页、训练总结与 12/02「接下来」截图均准确显示 `室内单车骑行` + `figure.indoor.cycle` | PASS | `renamed_nov27_home.png`、`renamed_nov27_summary.png`、`renamed_today_home.png` | 基于 `2026-12-01 16:49` 手机只读快照；临时测试代码已清理还原 |
| AC-04 / 通用 iPhoneOS 构建 | 无签名 `generic/platform=iOS` Release 构建成功 | `** BUILD SUCCEEDED **`（退出码 `0`） | PASS | `/tmp/xfit-rename-rel.log`（`2026-12-01 22:10`） | 无编译错误 |
| AC-03, AC-04 / 真机覆盖安装（`D00–D06C`、`D07C`） | 覆盖安装 `0.5.0 (106)` 并回读版本 | 已随统一发布 `0.5.0 (106)`（Run ID `20261202-unified-phone106`）完成真机安全覆盖安装与拉起回读；`07:28` 实机 `devicectl` 复核当前已装 `渐强 0.5.0 (106)`，且 `06:57` 后源码零新增改动 | PASS | `docs/releases/0.5.0/2026-12-01-unified-phone106/阶段固化测试计划.md`、`artifacts/stage-validation/20261202-unified-phone106/device-final-app-readback.json` | 禁止卸载或清容器 |
| AC-02~04 / 真机自动化（`D07A` / `D07B`） | 真机全量单测全绿；真机 UI 按规则记录 | `D07A` 真机全量单测 `642 executed, 16 skipped, 0 failures`（`PASS`）；`D07B` 真机 UI 显式置 `XFIT_ALLOW_DEVICE_UI_TESTS=0` 记 `BLOCKED_ENV` | PASS (单测) / BLOCKED_ENV (UI) | `artifacts/stage-validation/20261202-unified-phone106/D07A.log`、`outputs/stage-validation/20261202-unified-phone106/summary.md` | 不冒充真机 UI PASS |
| AC-03 / 活动 App Group 数据回读（`D08A–C`） | 安装后真机实库白名单迁移生效且全表 100% 守恒 | 独立只读复核 `post-tests/default.store`：`PRAGMA quick_check = ok`，核心计数 `81/510/2034/114/206/40` 与 9 张餐食原图 100% 守恒；实库已确认 `A91B4C2E` 为 `室内单车骑行`，`11/27`（`Level 12`）、`10/20`（`Level 10`）、`12/02`、`12/01(skipped)`、`11/20(skipped)` 均已改名为 `室内单车骑行`，`户外骑行` 与 `单车／椭圆机` 0 误改 | PASS | `artifacts/stage-validation/20261202-unified-phone106/device-data/post-tests/default.store` | 逐表只读核验 |
| AC-__ / 真人体验验收（`D09`） | 本人在真机打开确认 11/27、10/20、12/02 与编辑预设均为「室内单车骑行」 | 待本人手机实际查看并填写清单 | BLOCKED_HUMAN | `outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md` | 待真人确认 |

## 已执行动作

- `2026-12-01 21:46`：用户确认需求单，创建正式需求档案 `REQ-20261201-214621`，并在 `REQ-20261130-071545`、`REQ-20261201-131338`、`docs/training/用户训练偏好.md` 与本机 `xfit-training-coach` Skill 写入取代规则与双向指针。
- `2026-12-01 21:48 – 22:00`：更新配图与说明目录、`ScheduledPlanEditService`、`ScheduledPlanEditor`（修复「骑行」误判户外图标/副标题）、`ExerciseCatalogService`（严格 UUID 白名单 + compare-and-swap 幂等迁移）与 `ConfirmedTrainingPlanService`（新增受控 `"rename"` 审计调整类型以完整保留已确认日程 SHA-256 校验链），同步更新并新增单元测试。
- `2026-12-01 22:01`：独立测试模拟器 `iPhone 17 Test` 全量 `FitnessAppTests` 通过（**642 executed, 11 skipped, 0 failures**，含真实手机快照回放验证）。
- `2026-12-01 22:02 – 22:04`：覆盖安装至主预览模拟器 `iPhone 17` 验证实库迁移与数据守恒（`quick_check = ok`），并截取 11/27 首页、训练总结及今日首页（含 12/02 预告）更新后截图。
- `2026-12-01 22:10`：通用 `iPhoneOS` Release 无签名构建通过（`** BUILD SUCCEEDED **`），最终 `git diff --check` 通过。
- `2026-12-02 07:28`：实机 `devicectl` 与 `20261202-unified-phone106` `post-tests/default.store` 逐表只读复核确认本需求已包含在 `0.5.0 (106)` 并完成真机安全覆盖安装、`D07A` 全量真机单测及白名单迁移落盘（`06:57` 后 `FitnessApp/` 零新改动），无需重复覆盖安装；状态更新为 **`真机待验收`**。

## 结果与遗留项

- **当前结论**：`真机待验收`（已随 `0.5.0 (106)` 覆盖安装至 `Edward_iPhone` 并通过 `D00–D06C`、`D07A`、`D07C`、`D08A–C`，真机实库回读确认全部白名单记录已更新为 `室内单车骑行` 且全表 100% 守恒）。
- **剩余门禁**：`D07B`（真机 UI）为 `BLOCKED_ENV`；`D09`（真机人工体验验收）为 `BLOCKED_HUMAN`，待你在手机打开确认后验收；未执行 `git commit / push`。

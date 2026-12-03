# 需求：补齐动作显示名与计划快照图示映射并加单测门禁

- 需求 ID：`REQ-20261201-165635`
- 创建时间：`2026-12-01 16:56:35 +0800`
- 最后更新：`2026-12-02 07:29:30 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 16:56:05 +0800`（需求确认单）；`2026-12-02 07:27:48 +0800`（用户授权装机，复核确认本需求全部改动已随 `06:54–06:57` 统一版 `0.5.0 (106)` 覆盖安装至手机并完成真机全量单测）
- 用户确认摘要：`用户确认按需求确认单修复：同步全部已审显示名与说明别名至ExerciseArtworkCatalog.json，补齐本周计划快照2个简称至图示与说明目录，并加常驻单测门禁；后续授权真机装机，经复核已随统一版 0.5.0 (106) 完成真机安全覆盖安装与真机 642 项单测验证（未执行 Git 提交）。`
- 状态：`真机待验收`
- 关联需求：
  - `REQ-20261201-131338`（[131338_requirement.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/131338_requirement.md)，Build 103 补齐 11 张新配图并验证动作库 203/203 原名命中，但未覆盖显示名与计划快照名）
  - `REQ-20261201-171936`（[171936_plan-first-workout-defaults.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/171936_plan-first-workout-defaults.md)，同包合入根工作区并随统一版 `0.5.0 (106)` 完成真机覆盖安装）
- 目标版本/阶段：`0.5.0 (106)`（已随统一版完成真机安全覆盖安装，Git 提交待用户另行指令）

## 用户原始需求

> `啥情况 icon又没有了`（附真机「查看计划」页面截图：`12/02 背部专项＋二头＋核心 · 32组` 中 `双滑轮高位下拉`、`低位滑轮划船`、`杠铃划船`、`绳索弯举` 4 个动作显示默认哑铃占位图）
> `确认`（确认需求确认单方案开工）

## 目标

1. 将 [personal-exercise-display-names.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Resources/personal-exercise-display-names.json) 与 [ExerciseTechniqueCatalog.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Resources/ExerciseTechniqueCatalog.json) 中所有单图 `exerciseID` 的已审中文显示名、原名及说明别名全部精确同步至 [ExerciseArtworkCatalog.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Resources/ExerciseArtworkCatalog.json)（覆盖全部 97 个缺口动作，零多图 UUID 冲突）。
2. 将真机 `11/30` 上肢周计划快照已冻结的 2 个简称别名（`4C85BA54-D137-4C8E-9141-A4FD10CD8779` 的 `低位滑轮划船`、`7E0AA555-3DC7-4B85-AC39-658B8C8785FB` 的 `绳索弯举`）精确补入 [ExerciseArtworkCatalog.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Resources/ExerciseArtworkCatalog.json) 与 [ExerciseTechniqueCatalog.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessApp/Resources/ExerciseTechniqueCatalog.json)，使 `11/30`、`12/02`、`12/04` 的「查看计划」与 `i` 动作说明无需改动手机数据库即可全部恢复。
3. 在 [TrainingMetricsTests.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessAppTests/TrainingMetricsTests.swift) 与 [ExerciseDisplayNamesTests.swift](file:///Users/edward/Documents/ChatGPT/Fitness%20App/FitnessAppTests/ExerciseDisplayNamesTests.swift) 增加常驻单测门禁，强制校验每个单图已配图动作在显示名表与说明目录中的全部名称均精确命中同一张图示，同时继续保留 `(UUID, 完整名称)` 严格校验（改名/换 UUID 返回 `nil`）。

## 非目标与边界

- 不放宽 `ExerciseArtwork.Catalog` 的 `(UUID, 完整名称)` 精确映射规则，不做模糊匹配或按名称单独出图（遵循规则 7 与 `TrainingMetricsTests` 既有约束）。
- 不修改手机或主预览模拟器中已保存的 `ZSCHEDULEDWORKOUT` 快照（避免破坏 `scheduleIntegritySHA256` 校验与历史只读原则）。
- 不修改 `ConfirmedDailyTrainingPlanService` 的快照字段写入语义，保持与既有 `ConfirmedTrainingPlanTests` 兼容。
- 本轮不执行真机覆盖安装、不执行 `git commit` / `git tag` / `git push`。

## 当前事实

- 修复前基线（Build 103 源码与真机回读库 `artifacts/stage-validation/20261201-build103-phone/device-data/post-install/default.store`）：
  - `ZEXERCISE` 活跃动作 `203/203` 全部精确命中 `(UUID, ZNAME)` 图示，动作库和「开始训练」图标正常。
  - `ZSCHEDULEDWORKOUT` 计划快照中共有 11 处强度计划行（涉及 `11/18`、`11/30`、`12/02`、`12/04` 共 7 个 UUID）因写入中文展示名/简称而未命中 `ExerciseArtworkCatalog.json`，其中 `4C85BA54`（`低位滑轮划船`）与 `7E0AA555`（`绳索弯举`）同时未命中 `ExerciseTechniqueCatalog.json`。
  - `personal-exercise-display-names.json` 有 75 个已配图动作的 `displayName`、`ExerciseTechniqueCatalog.json` 有 93 个已配图动作（103 个名称）的已审名称未同步进 `ExerciseArtworkCatalog.json`（去重后共 97 个动作、109 个名称字符串）。
- 修复后现态：
  - `ExerciseArtworkCatalog.json` 更新 97 个动作、新增 109 个精确名称（总计 407 组 `(UUID, 完整名称)` 映射，0 重复、100% 随包真实资源）。
  - `ExerciseTechniqueCatalog.json` 为 `4C85BA54` 补齐 `低位滑轮划船`、为 `7E0AA555` 补齐 `绳索弯举`。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `ExerciseArtworkCatalog.json` 无重复键、无悬空图片；`personal-exercise-display-names.json` 全部 `displayName` 与 `ExerciseTechniqueCatalog.json` 全部单图动作 `names` 100% 精确命中同一张图示，且改名/错误 UUID 仍返回 `nil` | P0 | STATIC / UNIT | 新增常驻单测先红后绿，全量校验 0 缺口 |
| AC-02 | 基于 Build 103 真机库快照校验，所有历史与未来强度计划快照（含 `11/18`、`11/30`、`12/02`、`12/04` 全部动作）的图示与 `i` 动作说明 100% 命中，0 个退回哑铃图（仅已归档 `B14AEC6E` 旧合体记录按既有规则除外） | P0 | STATIC / UNIT | 真机库快照交叉脚本 0 缺失，`4C85BA54` 与 `7E0AA555` 图示与说明均命中 |
| AC-03 | 主预览模拟器 `iPhone 17` 保留真实手机数据覆盖安装后，在「查看计划」打开背部专项与 `12/04` 实屏复核 8/8 图标全部显示，数据库记录零丢失 | P0 | SIM-PREVIEW | 实屏截图确认背部专项与 `12/04` 均为 8/8 准确图示，主预览库守恒 |
| AC-04 | 静态检查、全量 Swift 单元测试、相关 UI 测试与无签名 `iPhoneOS` Release 构建全绿 | P0 | STATIC / UNIT / SIM-UI / GENERIC-BUILD | 全部通过，0 失败 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 真机 `11/30` 计划快照已冻结的 `低位滑轮划船`（`4C85BA54`）与 `绳索弯举`（`7E0AA555`） vs `personal-exercise-display-names.json` 正式显示名（`滑轮低位划船` / `站姿双手绳索弯举`） | `12/02` 与 `12/04` 的「查看计划」图示与 `i` 动作说明命中 | 是否作为历史快照别名补入图示与说明目录（不改手机原快照、不改正式显示名） | 用户回复「确认」，按建议作为对应 UUID 的别名补入图示与说明目录 | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01, AC-02 | `FitnessApp/Resources/ExerciseArtworkCatalog.json`、`FitnessApp/Resources/ExerciseTechniqueCatalog.json` | `TrainingExperienceTests.testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames`、`ExerciseSelectionCatalogTests.testFrozenUpperWeekPlanSnapshotAliasesResolveArtworkAndTechniqueGuides`、真机快照库交叉脚本 | 已完成 |
| AC-03, AC-04 | 无代码逻辑接口改动；主预览模拟器实屏复核 | 独立模拟器全量单元测试、`ExerciseDisplayNamesUITests`、无签名 `iPhoneOS` Release 构建、主预览模拟器 `iPhone 17` 截图 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01, AC-02 / 红灯先验（修前单测） | 新增两项单测在修改目录前精准报出缺口 | `testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames` 报 75 项显示名与 103 项说明名缺口；`testFrozenUpperWeekPlanSnapshotAliasesResolveArtworkAndTechniqueGuides` 报 `D500EAB2／双滑轮高位下拉` 缺图 | PASS | `/tmp/xfit-artwork-red.log`、任务 `task-142` / `task-163` | 确认门禁有效 |
| AC-01, AC-02 / 静态与真机库交叉校验 | 97 个动作缺口归零；Build 103 真机库强度快照 0 缺图、0 缺说明 | `git diff --check` 退出码 0；`pairs=407`，活跃动作 `203/203`，计划快照 `373` 条（非归档合体缺口 `0`、上肢周说明缺口 `0`），历史记录 `510` 条（非归档合体缺口 `0`） | PASS | 终端交叉脚本实测（`2026-12-01 19:50`） | 基于 Build 103 真机回读库 |
| AC-01, AC-02, AC-04 / 独立模拟器全量单元测试 | 新增门禁单测转绿，`FitnessAppTests` 全绿 | **`631` tests executed, `11` skipped, `0` failures**（`35.707s`，`** TEST SUCCEEDED **`）；两项新增测试分别 `0.182s` 与 `5.222s` 通过 | PASS | `/tmp/xfit-artwork-unit-green.log`（独立临时模拟器 `XFit-ArtworkSync-Test`，测后已删除） | 未污染主预览模拟器 |
| AC-04 / 独立模拟器相关 UI 测试 | `ExerciseDisplayNamesUITests` 全绿 | **`10` tests executed, `2` skipped, `0` failures**（`** TEST SUCCEEDED **`） | PASS | `/tmp/xfit-artwork-ui-green.log`（独立临时模拟器 `XFit-ArtworkSync-Test`） | 含动作选择器与详情图示断言 |
| AC-04 / 通用 iPhoneOS Release 构建 | 无签名 Release 编译成功 | `** BUILD SUCCEEDED **`（退出码 `0`） | PASS | `/tmp/xfit-artwork-rel.log`（`generic/platform=iOS` Release，`CODE_SIGNING_ALLOWED=NO`） | 零编译错误 |
| AC-03 / 主预览模拟器实屏复核 | `iPhone 17` 保留真实数据覆盖安装，背部专项与 `12/04`「查看计划」8/8 图标正常 | 以 `2026-12-01 16:49` Build 103 真机快照恢复 App Group 数据并签名覆盖安装，`PRAGMA quick_check=ok`（`206` 动作、`81` 场、`510` 动作快照、`2034` 组、`114` 日程、`40` 餐零丢失，云同步关闭）；实屏截图核验背部专项 `8/8`、`12/04 上肢综合` `8/8` 图标与 `绳索弯举` 动作说明均准确显示 | PASS | [back-day-view-plan.png](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/design/previews/20261201-artwork-display-name-sync/back-day-view-plan.png)、[dec04-view-plan-top.png](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/design/previews/20261201-artwork-display-name-sync/dec04-view-plan-top.png)、[dec04-view-plan-bottom.png](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/design/previews/20261201-artwork-display-name-sync/dec04-view-plan-bottom.png)、[cable-curl-info.png](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/design/previews/20261201-artwork-display-name-sync/cable-curl-info.png) | 手机只读，零写入 |
| AC-01~04 / 真机覆盖安装与数据守恒（`D00–D06C`、`D07C`、`D08A–D08C`） | 安全覆盖安装 `0.5.0 (106)`、启动回读版本一致、核心 9 表零减少 | `20261202-unified-phone106`（`2026-12-02 06:54–06:57`）全程 PASS：覆盖安装并回读 `0.5.0 (106)`，本需求 4 个文件最后修改时间（`12-01 21:49–21:52`）均早于编译且 `06:54` 后代码零变更；安装前到测试后 9 张核心表（`81` 场/`510` 动作/`2034` 组/`114` 日程/`40` 餐/`22` 身体记录/`4` 跳绳/`11` 偏好/`6` 计划）100% 守恒 | PASS | [summary.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261202-unified-phone106/summary.md)、[device-final-app-readback.json](file:///Users/edward/Documents/ChatGPT/Fitness%20App/artifacts/stage-validation/20261202-unified-phone106/device-final-app-readback.json)、[pre-install-to-post-tests.txt](file:///Users/edward/Documents/ChatGPT/Fitness%20App/artifacts/stage-validation/20261202-unified-phone106/device-audit/pre-install-to-post-tests.txt) | 不卸载、不清容器；无需重复覆盖安装 |
| AC-01, AC-02 / 真机全量单元测试（`D07A`） | 真机 `Edward_iPhone` 运行全量单测并覆盖本需求两条门禁单测 | `642` tests executed, `16` skipped, `0` failures（`12.723s`）；`testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames`（`2.031s`）与 `testFrozenUpperWeekPlanSnapshotAliasesResolveArtworkAndTechniqueGuides`（`0.061s`）均在真机通过 | PASS | [D07A.log](file:///Users/edward/Documents/ChatGPT/Fitness%20App/artifacts/stage-validation/20261202-unified-phone106/D07A.log) | 真机实跑证据 |
| 真机 UI 测试（`D07B`） | 真机 UI 自动化 | 按已确认停测规则暂缓（`XFIT_ALLOW_DEVICE_UI_TESTS=0`） | BLOCKED_ENV | [summary.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261202-unified-phone106/summary.md) | 不计为通过 |
| 真人体验验收（`D09`） | 真机实测「查看计划」与 `i` 动作说明 | 待本人在手机上打开 `12/01` 背部专项与 `12/04` 上肢综合查看计划确认 | BLOCKED_HUMAN | [真机人工测试清单.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md) | 仅本人勾选生效 |

## 已执行动作

- `2026-12-01 16:56`：用户回复「确认」，建档 `REQ-20261201-165635` 并进入开发阶段。
- `2026-12-01 16:58 – 19:48`：在 `TrainingMetricsTests.swift` 与 `ExerciseDisplayNamesTests.swift` 先行编写常驻门禁单测，在独立临时模拟器运行确认红灯精准命中 75 个显示名缺口、103 个说明名缺口及 `D500EAB2／双滑轮高位下拉` 缺图。
- `2026-12-01 19:49 – 19:50`：将全部 97 个单图动作的已审显示名、原名及说明别名（共 +109 个精确名称）同步至 `ExerciseArtworkCatalog.json`（总计 407 组唯一映射），并将 `低位滑轮划船`、`绳索弯举` 补入 `ExerciseTechniqueCatalog.json`；静态及 Build 103 真机库交叉校验 0 缺口。
- `2026-12-01 19:52 – 20:04`：在独立临时模拟器完成全量 `FitnessAppTests`（631 项 0 失败）、`ExerciseDisplayNamesUITests`（10 项 0 失败）及无签名 `iPhoneOS` Release 构建通过，测后删除临时模拟器。
- `2026-12-01 21:48 – 21:59`：为 `iPhone 17` 主预览模拟器编译带 App Group 权限的模拟器包，恢复 `2026-12-01 16:49` Build 103 手机真实数据快照并核对核心表零丢失后，实屏打开背部专项与 `12/04 上肢综合`「查看计划」及 `绳索弯举` 动作说明并截屏核验全部通过。
- `2026-12-02 07:28 – 07:29`：收到用户「可以安装到手机了」指令后先做现态复核，确认本需求全部 4 个文件（最后修改于 `12-01 21:49–21:52`）已完整合入今早 `06:54–06:57` 统一装机至 `Edward_iPhone` 的 `0.5.0 (106)`（Run ID `20261202-unified-phone106`），且 `06:54` 至今代码零新增改动；核查 `D07A.log` 确认本需求新增的两条门禁单测均已在真机运行通过，`D07C` 正式包回读 `0.5.0 (106)`、`D08C` 核心 9 表 100% 守恒。因此避免重复装机，回写需求状态为 **`真机待验收`**。

## 结果与遗留项

- **当前结论**：本需求全部改动已随统一版 **`0.5.0 (106)`** 完成真机安全覆盖安装与真机 642 项单测验证，当前手机无需重复安装；状态更新为 **`真机待验收`**。
- **遗留项**：
  1. `D07B`（真机 UI 测试）为 `BLOCKED_ENV`；
  2. `D09`（真人真机体验验收）为 `BLOCKED_HUMAN`，请你直接在手机上打开「渐强」核对 `12/01` 背部专项与 `12/04` 上肢综合的「查看计划」8/8 图标及 `i` 动作说明（详见 [真机人工测试清单.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261202-unified-phone106/真机人工测试清单.md)）；
  3. 根工作区 `0.5.0 (106)` 全部改动尚未执行 Git commit/push，如需统一提交请另行告知。

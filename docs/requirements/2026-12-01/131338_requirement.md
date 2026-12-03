# 需求：动作配图补齐与重名动作收敛

- 需求 ID：`REQ-20261201-131338`
- 创建时间：`2026-12-01 13:13:38 +0800`
- 最后更新：`2026-12-01 16:50:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 13:13:15 +0800`（需求确认单）；`2026-12-01 15:24:27 +0800`（12 张配图逐张核对终确：除 `#02` 外其余 11 张全部通过，`#02 轻松单车／椭圆机` 拆分为两个独立动作并归档原合体动作）；`2026-12-01 16:40:53 +0800` & `16:44:45 +0800`（授权与 `REQ-20261130-071853` 合并打包 Build 103 真机覆盖安装并 `git commit && push main`）
- 用户确认摘要：`用户确认开始并完成配图视觉核对：A1 绳索反向飞鸟新画准确配图并取消隐藏；A2 轻松单车／椭圆机（B14AEC6E）不保留合体动作，拆分为独立活跃动作「单车有氧」与「椭圆机」并归档 B14AEC6E；B1 引体向上迁模板至主记录 4FD39257 并归档空壳 C633E59A；B2 跳绳统一按次数计量（保留 7833AE55 并将部位更新为心肺，归档 0CF14BFA 保留历史 9–10 月过期秒数模板不篡改）；C 组 10 个缺图动作全保留，全部 10 张新配图核对通过并入库、补齐说明与哑铃器械口径；与 REQ-20261130-071853 合并升至 0.5.0 (103) 完成真机安全覆盖安装与推送。`
- 状态：`真机待验收`
- 关联需求：
  - `REQ-20261130-160655`（[160655_post-slimming-core-bug-fixes.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/160655_post-slimming-core-bug-fixes.md)，C-02 明确将常用缺图/重名收敛拆为本独立需求）
  - `REQ-20261130-071853`（[071853_ui-standards-training-batch1.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-11-30/071853_ui-standards-training-batch1.md)，同包整合发布 `0.5.0 (103)`）
  - `REQ-20261201-214621`（[214621_requirement.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/docs/requirements/2026-12-01/214621_requirement.md)，后续经用户明确确认取代本需求中独立室内单车名称 `单车有氧` → `室内单车骑行`，并授权白名单迁移明确室内单车的历史标题）
- 目标版本/阶段：`0.5.0 (103)`（已合并提交并完成真机覆盖安装）

## 用户原始需求

> - `没有不练的`（10 个缺图活跃动作全部保留，不归档）
> - `确认`（A1 绳索反向飞鸟 `67518BD0` 新画准确配图并取消隐藏）
> - `跳绳全部就用次数来计`（B2 跳绳统一按次数计量）
> - `C里面全部按照推荐先画，做好后给我核对`
> - `确认开始`（确认需求确认单）
> - `应该没有这个动作了呀，这个就是两个动作，要拆开的，不要单独保留这个动作，其他动作都是对的`（附 `#02 轻松单车／椭圆机` 截图，确认拆分为独立单车与椭圆机，其余 11 张配图全部通过）

## 目标

1. **A1 绳索反向飞鸟（`67518BD0-1C2E-464C-8753-EB48E62581DB`）**：按已确认做法「站姿双臂交叉反向飞鸟」入库统一风格 `384×384` HEIC 离线配图（`ExerciseArtwork-standing-dual-arm-crossed-cable-reverse-fly`），更新 `ExerciseArtworkCatalog.json`，移除 `ExerciseTechniqueCatalog.json` 中的 `hidesArtwork: true`，同步更新单测与 UI 测试。
2. **A2 拆分「轻松单车／椭圆机」（`B14AEC6E-5425-444A-A00E-82DFE44C54EA`）**：
   - 不保留合体活跃动作，不入库 `#02` 双器械合图；
   - 启动幂等迁移新增两个独立活跃动作：`单车有氧`（`A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11`，心肺 / 固定单车 / `second`，精确映射现有 `stationary-bicycle` 配图与独立单车说明）和 `椭圆机`（`E42C8A9F-3B51-4D72-8E19-6A4F9C2D7B22`，心肺 / 椭圆机 / `second`，精确映射现有 `elliptical` 配图与独立椭圆机说明），并归档 `B14AEC6E`（保留历史快照、旧计划与 `B14AEC6E` 历史按名映射）；
   - `ScheduledPlanEditService` 兼容编辑既有仍携带 `B14AEC6E` 快照的计划日程，打开编辑时自动解析至新的独立 `单车有氧` / `椭圆机`。
3. **B1 引体向上去重（`4FD39257` vs `C633E59A`）**：启动幂等迁移将空壳 `C633E59A` 挂接的模板引用迁至主记录 `4FD39257`，并归档 `C633E59A`（不硬删、不篡改历史）。
4. **B2 跳绳统一按次数计量（`7833AE55` vs `0CF14BFA`）**：启动幂等迁移保留 `7833AE55`（`跳绳`，`count` 按次数）为唯一活跃跳绳并将部位由「其他」改为「心肺」；归档按秒的 `0CF14BFA`（0 场真实训练），保留其 8 个 9–10 月过期一次性模板的原秒数不篡改。
5. **C 10 个缺图活跃动作全保留并补齐配图与说明**：将全部 10 张核对通过的 `384×384` HEIC 配图入库 `Assets.xcassets`，按真机库完整 UUID 与完整原名写入 `ExerciseArtworkCatalog.json`，在 `ExerciseTechniqueCatalog.json` 补齐 10 项详细说明并移出 `unresolvedPersonal`，并在启动迁移中为 `哑铃上摇`（`D3ECDF2D`）、`弓步提膝推举`（`D8CAD651`）、`转体火箭推`（`CE264CE5`）补齐 `"哑铃"` 器械口径。

## 非目标与边界

- 不归档 C 组 10 个动作中的任何一个。
- 不修改已完成训练的历史快照（`SessionExercise`、`SetLog`）或历史跳绳数值，不篡改 9–10 月旧按秒一次性模板的秒数，不篡改已完成/已签发有氧计划的摘要。
- 不触碰工作区中其他并行 UI 规范任务修改的文件；未获用户明确授权前不执行 `git commit`、`git tag` 或真机覆盖安装。

## 当前事实

- 基于 `2026-12-01` 真机库快照（原 `204` 活跃动作）模拟迁移后验证：
  - 活跃动作共 `203` 个（原 `204` 减归档 `C633E59A`、`0CF14BFA`、`B14AEC6E` 共 `3` 条，加拆分独立 `单车有氧`、`椭圆机` 共 `2` 条）；
  - **`203/203` 全部精确命中 `(UUID, 完整原名)` 离线配图（0 缺图、0 隐藏、0 活跃重名）**。
- `Assets.xcassets` 新增 11 套 `384×384` HEIC 离线图示（共约 `77 KB`），`ExerciseArtworkCatalog.json` 现含 `162` 个图示源、`229` 条映射；`ExerciseTechniqueCatalog.json` 现含 `200` 条个人说明、`6` 条历史非缺图待确认项（本次 10 项全部移出 `unresolvedPersonal`）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 11 张入库新配图风格与现有 143 张离线图一致，并经用户逐张视觉核对通过，不用相近动作图冒充 | P0 | HUMAN-VISUAL | 11 张入库配图经用户确认“其他动作都是对的”，`#02` 按用户要求改为拆分 |
| AC-02 | `ExerciseArtworkCatalog.json` 按实际 UUID 与完整原名精确映射；计划、训练、动作详情共用入口均可显示准确图示，`67518BD0` 取消隐藏 | P0 | STATIC/UNIT/SIM-UI | `203/203` 活跃动作精确命中，单测与 `ExerciseDisplayNamesUITests` 通过 |
| AC-03 | 10 个缺图动作移出 `unresolvedPersonal`，在 `ExerciseTechniqueCatalog.json` 补齐标准说明并同步确认后的器械口径 | P1 | STATIC/UNIT | 10 项全部移出 `unresolvedPersonal`，3 项缺失器械补齐 `"哑铃"` |
| AC-04 | 启动幂等迁移后活跃动作库仅保留 1 条 `引体向上`（`4FD39257`）、1 条按次 `跳绳`（`7833AE55`，心肺）、以及拆分后的独立 `单车有氧` 与 `椭圆机`；`C633E59A`/`0CF14BFA`/`B14AEC6E` 归档，历史训练与旧秒数模板零丢失零篡改，进行中训练自动延后迁移 | P0 | UNIT/SERVICE | 幂等、延后、历史守恒与既有日程编辑回归单测全绿 |
| AC-05 | 本地静态校验、Python 测试、全量 Swift 单元测试、相关 UI 测试、通用 `iPhoneOS` Release 构建全绿，且主预览模拟器保持真机数据零污染 | P0 | STATIC/PYTHON/UNIT/SIM-UI/GENERIC-BUILD | 全部通过，0 失败 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 10 个历史标记“记不清”动作保留 vs 归档 | 动作库完整性与规则 7 | 是否归档未用/低频动作 | 用户明确回复“没有不练的”并确认按推荐先画图核对；看图后确认全部正确 | 已决定并实施 |
| C-02 | 跳绳统一按次（`7833AE55`）vs 旧按秒模板（`0CF14BFA` 挂接的 8 个 9–10 月过期一次性模板） | 模板数值真实性 | 是否改绑旧按秒模板、是否将 `7833AE55` 部位改为心肺 | 用户确认保留旧秒数模板只读归档 `0CF14BFA`，仅留按次 `7833AE55` 并改为心肺 | 已决定并实施 |
| C-03 | `轻松单车／椭圆机`（`B14AEC6E`）双器械合图 vs 拆分为两个独立动作 | 动作库结构、有氧选择器与既有计划编辑 | 是否保留合体动作 | 用户看图核对时明确决定：“应该没有这个动作了呀，这个就是两个动作，要拆开的，不要单独保留这个动作” | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `outputs/exercise-artwork-confirmation/20261201-batch2/`（12 张核对图 + 4×3 总览 + HTML 核对页） | 自检 + 用户人工看图确认 | 已完成 |
| AC-02 | `FitnessApp/Resources/Assets.xcassets/ExerciseArtwork-*.imageset`（新增 11 套 HEIC）、`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json` | `TrainingMetricsTests`、`RegressionFixTests`（`testExerciseArtworkRestoresApprovedCableReverseFlyIllustration`、`testApprovedBatch2ArtworksAndTechniqueGuidesResolveExactIdentities`）、`ExerciseDisplayNamesUITests` | 已完成 |
| AC-03 | `ExerciseTechniqueCatalog.json`、`ExerciseCatalogService.swift`（3 项哑铃器械补齐） | `RegressionFixTests` | 已完成 |
| AC-04 | `ExerciseCatalogService.swift`（`consolidateConfirmedCatalogAndCardioSplit`）、`SeedDataService.swift`、`ScheduledPlanEditService.swift` | `RegressionFixTests.testConfirmedDuplicateAndCardioSplitMigrationIsIdempotentAndPreservesHistory`、`ScheduledPlanEditTests`、`EditableTrainingPlanUITests` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 图示人工视觉核对 | 新配图逐张自检并经用户核对确认 | 除 `#02` 改为拆分外，其余 11 张入库新配图用户明确确认“其他动作都是对的” | PASS | `outputs/exercise-artwork-confirmation/20261201-batch2/index.html`、`contact-sheet.png` | 核对通过后入库 |
| AC-02~05 / 静态与映射校验 | `git diff --check` 无错误；模拟迁移后真机 203 活跃动作 100% 精确命中配图、0 隐藏、0 重名 | `git diff --check` 退出码 0；`203/203` 精确命中，0 缺图，0 隐藏，0 活跃重名 | PASS | 本地终端脚本复核（`2026-12-01 15:33`） | 含全部 11 套新 HEIC 存在性核对 |
| AC-05 / Python 脚本全量测试 | `scripts/tests` 全部通过 | `Ran 80 tests in 1.958s — OK` | PASS | `python3 -m unittest discover -s scripts/tests -v` | 80/80 通过 |
| AC-02~05 / 独立模拟器全量单元测试 | `FitnessAppTests` 全绿 | **621 tests executed, 11 skipped, 0 failures**（`** TEST SUCCEEDED **`） | PASS | `/tmp/xfit-batch2-verify-$$` + `iPhone 17 Test` (`EBCB2217-DCC8-4432-9298-4E6A81366362`) | 含新增 2 项回归单测与更新的 3 项既有测试 |
| AC-02, AC-04, AC-05 / 模拟器相关 UI 测试 | 动作展示名/配图/详情与可编辑训练计划 UI 套件全绿 | `ExerciseDisplayNamesUITests`（10/10，2 skipped）+ `ExerciseDetailCardsUITests`（6/6）+ `EditableTrainingPlanUITests`（11/11）共 **27 executed, 2 skipped, 0 failures** | PASS | 独立 `iPhone 17 Test` 模拟器，测后已 `Shutdown`；主预览模拟器 `iPhone 17` 全程未触碰 | 实测验证 `67518BD0` 选择器与设置页显示真图 |
| AC-05 / 通用 iPhoneOS Release 构建 | 无签名 Release 编译通过 | `** BUILD SUCCEEDED **` | PASS | `/tmp/xfit-batch2-verify-$$-rel` `generic/platform=iOS` Release | 无编译错误 |
| 主预览模拟器（`iPhone 17`） | 保留手机真实数据覆盖安装 `0.5.0 (103)` 并实测迁移 | 覆盖安装与正常启动通过，SQLite `quick_check=ok`，核心记录零丢失，启动迁移后活跃动作 `203` 个（拆分/归档/补器械全生效） | PASS | `iPhone 17` (`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`) 实库回读 | 手机只读，未污染 |
| 真机覆盖安装与数据守恒（`D00–D06C`） | 经用户授权执行 `scripts/xfit-stage-validation.sh device`（Run ID `20261201-build103-phone`） | `D00–D06C` 全过：`Edward_iPhone` 覆盖安装并自动启动回读 `0.5.0 (103)`；安装前后 9 张核心表（`81` 场/`510` 动作/`2034` 组/`114` 日程/`40` 餐/`22` 身体记录/`4` 跳绳/`11` 偏好/`6` 计划）与餐食原图 100% 守恒；真机安装后实库确认迁移落盘（`EXERCISES_ACTIVE=203`、`单车有氧`/`椭圆机` 拆分活跃、`B14AEC6E`/`C633E59A`/`0CF14BFA` 归档、`7833AE55` 心肺按次、3 项哑铃器械补齐） | PASS | `outputs/stage-validation/20261201-build103-phone/summary.md`、`artifacts/stage-validation/20261201-build103-phone/device-audit/pre-install-to-post-install.txt` | 未卸载、未清容器 |
| 真机自动化（`D07`） | 用户授权后执行 | 未启用 `XFIT_ALLOW_DEVICE_TESTS=1`，未执行 | NOT_RUN | `outputs/stage-validation/20261201-build103-phone/summary.md` | - |
| 真人体验验收（`D09`） | 真机安装后由用户勾选 | 等待真机上手确认 | BLOCKED_HUMAN | `outputs/stage-validation/20261201-build103-phone/真机人工测试清单.md` | 待真机体验确认 |

## 已执行动作

- `2026-12-01 13:13`：用户回复「确认开始」，通过 `scripts/xfit-new-requirement.sh` 正式建档 `REQ-20261201-131338`。
- `2026-12-01 13:15 – 13:23`：按现有 143 套离线图示统一风格生成 12 张配图并逐张自检，交付 4×3 总览拼图、逐张轮播核对文档与离线 HTML 核对页。
- `2026-12-01 15:24`：用户核对确认除 `#02` 外其余 11 张全部准确，`#02 轻松单车／椭圆机` 拆分为两个独立动作且不单独保留合体动作。
- `2026-12-01 15:29 – 15:33`：打包 11 套 `384×384` HEIC 入库 `Assets.xcassets`，更新 `ExerciseArtworkCatalog.json` 与 `ExerciseTechniqueCatalog.json`，实现 `ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit`（接入 `SeedDataService`）与 `ScheduledPlanEditService` 兼容解析，补齐并更新全部 Swift 单元与 UI 测试。
- `2026-12-01 15:33 – 15:54`：完成静态映射复核（`203/203` 覆盖）、Python 80/80 测试、独立模拟器全量 621 项单元测试、27 项相关 UI 测试与通用 `iPhoneOS` Release 构建，全部 0 失败通过。
- `2026-12-01 16:40 – 16:50`：按用户授权整合 `REQ-20261130-071853` 递升版本至 `0.5.0 (103)` 并提交 `711c807e`；先在主预览模拟器 `iPhone 17` 实库预演迁移通过，随后执行 `scripts/xfit-stage-validation.sh device`（`20261201-build103-phone`）完成真机安全覆盖安装、自动启动回读 `0.5.0 (103)`、9 张核心表与餐食原图 100% 守恒核对以及真机实库迁移回读确认；状态更新为 **`真机待验收`** 并推送 `origin/main`。

## 结果与遗留项

- **当前结论**：本需求已与 `REQ-20261130-071853` 整合为 **`0.5.0 (103)`** 安全覆盖安装至 `Edward_iPhone`（`D00–D06C` 全过，真机实库迁移与数据 100% 守恒验证通过），状态更新为 **`真机待验收`**。
- **遗留门禁**：
  1. `D07`（真机 XCTest）为 `NOT_RUN`；
  2. `D09`（真人真机体验验收）为 `BLOCKED_HUMAN`，待你在真机日常体验后确认 [真机人工测试清单.md](file:///Users/edward/Documents/ChatGPT/Fitness%20App/outputs/stage-validation/20261201-build103-phone/真机人工测试清单.md)。

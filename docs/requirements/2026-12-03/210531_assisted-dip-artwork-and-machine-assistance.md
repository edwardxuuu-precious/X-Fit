# 需求：辅助下压与辅助引体向上成对图示及器械辅助重量口径接入

- 需求 ID：`REQ-20261203-210531`
- 创建时间：`2026-12-03 21:05:31 +0800`
- 最后更新：`2026-12-03 22:47:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 21:05:31 +0800`（需求确认单与 C-01/C-02 拍板）；`2026-12-03 21:26:02 +0800`（确认成对配图预览样张）；`2026-12-03 22:03:38 +0800`（授权真机覆盖安装）；`2026-12-03 22:46:45 +0800`（用户回复「可以，确认了」完成真机人工验收）
- 用户确认摘要：`用户确认采用方案A成对配图（含取代REQ-20261118-204113原空器械图）、将辅助下压接入器械辅助重量口径并收敛主肌群为胸部与既有快照；审看确认配图样张、授权覆盖安装 Build 112 并于 22:46 完成真机人工验收确认（未执行 Git 提交）。`
- 状态：`已验收`
- 关联需求：[器械辅助引体向上逐组辅助重量与图标](../2026-11-18/204113_assisted-pullup-recording.md)（`REQ-20261118-204113`，AC-04 原空器械图由本需求方案 A 成对人偶图示取代）
- 目标版本/阶段：PeakEra `0.5.0`（Build `112`）已在 `Edward_iPhone` 完成安全覆盖安装、活动库收敛回读与本人真机体验验收（未提交 Git）

## 用户原始需求

> 新加了一个动作，跟辅助引体向上一个器械，图示怎么作区分呢，下压练三头跟胸
> 方案A也要接入辅助重量口径
> 主肌群我认为是胸部，c-02可以确认
> 可以的，然后呢

附件截图定位训练页「上肢综合」中紧邻显示的「辅助引体向上」与「辅助下压」（后者原显示默认哑铃占位图与「重量双边 · 次数双边 / 重量 kg」）。

## 目标

- **方案 A 成对离线图示**：基于当前深灰配重辅助机架（顶部多握把、中部平行双杠、配重片与荧光绿插销、跪垫、双层踏板），按全库哑光黑人偶（细灰轮廓线）+ 荧光绿点缀风格，成对绘制两张 384 × 384 透明底离线图：
  - `ExerciseArtwork-assisted-pull-up`（升级）：人偶跪在跪垫上，双臂高举抓握顶部荧光绿点缀引体把手（向上悬拉）。
  - `ExerciseArtwork-assisted-dip`（新增）：人偶跪在带荧光绿滚边的跪垫上，双手撑住中部荧光绿点缀平行双杠把手、躯干前倾约 25°（辅助双杠臂屈伸，兼顾下胸与三头）。
  - 样张经用户确认后合入 `Assets.xcassets`（384 × 384 透明 HEIC）并按 `(UUID, 完整原名)` 精确绑定到 `ExerciseArtworkCatalog.json`。
- **接入器械辅助重量口径**：扩展 `MachineAssistance` 支持 `辅助下压`（UUID `927E7B38-CF55-4E10-B809-DE226D82B235`、原名 `辅助下压`、单位 `.count`），使训练页录入「辅助重量 kg + 次数」（隐藏单双侧重量栏）、历史查看与「编辑辅助重量」、次数计训练量与不参与负重吨位/自动加重推荐的行为与 `辅助引体向上` 一致。
- **既有动作与今日快照幂等收敛**：在启动准备链路增加严格按 UUID 匹配、进行中训练自动延后的幂等迁移，将动作 `927E7B38-CF55-4E10-B809-DE226D82B235`（`辅助下压`）与 `2026-12-03` 已完成场次 `上肢综合 · 32组` 的 `SessionExercise`（`C8096E05-2984-4348-81E4-0617B59C11EB`）更新为 `volumeUnit = .count`、`equipment = "辅助引体机"`、`muscleGroup = "胸部"`；今日 5 条 `SetLog`（`37.5×14 / 34.38×12 / 31.25×10 / 28.13×8 / 37.5×12`）逐字段原样保留。
- **补齐动作说明与测试门禁**：在 `ExerciseTechniqueCatalog.json` 补齐 `辅助下压` 动作说明（注明胸大肌下束与肱三头肌协同及辅助重量方向），补齐单元测试与图示门禁校验。

## 非目标与边界

- 保留 `辅助下压` 原 UUID（`927E7B38-CF55-4E10-B809-DE226D82B235`）与完整原名 `辅助下压`，不更名、不合并、不修改其他动作或其余历史场次。
- 不放宽 `ExerciseArtwork` 的 `(UUID, 完整原名)` 精确映射规则，不做模糊匹配。
- 不修改已完成的 `SetLog` 辅助重量数值、次数、ID、时间与完成状态。
- 本轮不执行真机覆盖安装、不写入手机数据库、不执行 `git commit` / `git tag` / `git push`。

## 当前事实

- 手机快照基线（`artifacts/simulator-real-data/20261203-184040/phone-source/phone-application-support/default.store`，2026-12-03 18:40）：
  - `辅助引体向上`：`B98610F5-AEC3-4869-8164-33ED0ECB0BAE`，原名 `Assisted Pull-up`，器械 `辅助引体机`，肌群 `背部`，单位 `count`；今日完成 5 组 `43.75×14 / 40.63×12 / 37.5×10 / 34.38×8 / 43.75×12`。
  - `辅助下压`：`927E7B38-CF55-4E10-B809-DE226D82B235`，原名 `辅助下压`，原器械 `自重`、原肌群 `其他`、原单位 `kilogram`；今日在已完成场次 `9E828096-433E-4DDD-AC61-F4296A333B29`（`上肢综合 · 32组`，`15:56:34` 完成）含快照 `C8096E05-2984-4348-81E4-0617B59C11EB` 与 5 条完成组 `37.5×14 / 34.38×12 / 31.25×10 / 28.13×8 / 37.5×12`；未出现在模板或未来计划快照。
- 实现后现态：
  - `ExerciseArtwork-assisted-pull-up.imageset/artwork.heic`（26,793 bytes）与 `ExerciseArtwork-assisted-dip.imageset/artwork.heic`（28,382 bytes）均为 384 × 384 RGBA 透明 HEIC，回读透明通道验证通过。
  - `ExerciseArtworkCatalog.json` 现含 411 组 `(UUID, 完整名称)` 精确映射（0 重复、0 悬空资源），覆盖 `2026-12-03 18:40` 手机快照全部 204/204 活跃动作。
  - `ExerciseTechniqueCatalog.json` 已补齐 `927E7B38-CF55-4E10-B809-DE226D82B235`（`辅助下压`）完整步骤、细节与注意事项。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `辅助引体向上` 与 `辅助下压` 成对离线图示辨识度与精确绑定 | P1 | STATIC / UNIT / SIM-PREVIEW | 两张 384×384 透明图经用户预览确认后合入；按 `(UUID, 完整原名)` 精确解析，改名/换 UUID 返回 `nil`；主预览实装包 `Assets.car` 同时包含两张资源 |
| AC-02 | `辅助下压` 接入 `MachineAssistance` 录入、历史编辑与计量口径 | P0 | UNIT / SIM-UI / SIM-PREVIEW | 训练页显示「辅助重量 kg + 次数」且无单双侧栏；历史页显示「器械辅助重量 · kg」并支持逐组编辑辅助重量；训练量按次数算（今日 5 组 = `56 次`、`0 kg` 负重吨位），不触发 `kg` 自动加重推荐 |
| AC-03 | 既有 `辅助下压` 动作与今日已完成快照幂等收敛且组数据零损 | P0 | UNIT / SIM-PREVIEW | 真实数据副本启动后，`927E7B38` 与今日快照 `C8096E05` 自动收敛为 `count`、`辅助引体机`、`胸部`；5 条 `SetLog` 的重量/次数/ID/时间/状态逐字段不变；重复启动零二次写入，进行中训练时延后不干扰 |
| AC-04 | `辅助下压` 动作说明与门禁单测全绿 | P1 | STATIC / UNIT | `ExerciseTechniqueCatalog.json` 命中完整说明，既有名单/图示一致性门禁与新增用例全部通过 |
| AC-05 | 全量本地构建与自动化回归 | P0 | STATIC / UNIT / SIM-UI / GENERIC-BUILD | 静态检查、独立测试模拟器全量单元测试、相关 UI 测试、无签名 `iPhoneOS` Release 构建通过，主预览保持真实手机数据副本 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | `辅助下压` 兼顾三头与胸 vs App `muscleGroup` 为单选主肌群（原为 `其他`） | 动作库肌群筛选、肌群覆盖统计与今日快照归类 | 主肌群归为「手臂」还是「胸部」 | 用户明确决定主肌群为「胸部」（说明中同时注明胸大肌下束与肱三头肌协同） | 已决定并实施 |
| C-02 | [REQ-20261118-204113](../2026-11-18/204113_assisted-pullup-recording.md)（AC-04）原空器械图 vs 方案 A 成对人偶图 | `辅助引体向上` 全 App 配图表现 | 是否以方案 A 新图取代原空器械图并在旧需求保留双向指针 | 用户明确确认取代，并在旧需求登记双向指针 | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `Assets.xcassets/ExerciseArtwork-assisted-pull-up.imageset/artwork.heic`、`ExerciseArtwork-assisted-dip.imageset`、`ExerciseArtworkCatalog.json` | `MachineAssistanceTests.testAssistedPullUpAndAssistedDipHaveDistinctExactArtworksAndTechniqueGuides`、`TrainingExperienceTests.testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames`、主预览 `Assets.car` 实装核对 | 已完成 |
| AC-02 | `FitnessApp/Core/Models/TrainingModels.swift`（`MachineAssistance` 改为 `Set<Identity>` 注册表） | `MachineAssistanceTests`（6 项用例全绿） | 已完成 |
| AC-03 | `FitnessApp/Features/Exercises/Services/ExerciseCatalogService.swift`（`consolidateConfirmedCatalogAndCardioSplit` 第 6 项幂等收敛） | `MachineAssistanceTests`（收敛、二次零写入、进行中延后）、主预览 `iPhone 17` 覆盖安装前后 6 核心表与 5 组原数据核对 | 已完成 |
| AC-04 | `FitnessApp/Resources/ExerciseTechniqueCatalog.json`（新增 `927E7B38` 动作说明） | `MachineAssistanceTests`、`TrainingExperienceTests`、JSON 及手机快照交叉校验 | 已完成 |
| AC-05 | 静态校验、全量单元测试、相关 UI 测试、无签名 Release 构建、主预览真数据实装 | 详见下方分层验证 | 已完成（UI 基线 2 项无关既有漂移单独说明） |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 配图样张人工确认 | 两张方案 A 成对图在全尺寸与 48pt 列表下清晰区分上拉与下撑 | 用户审看对比样张后明确回复「可以的」确认合入 | PASS | [assisted-pair-preview.png](../../../outputs/design/previews/20261203-assisted-dip-artwork/assisted-pair-preview.png) | 透明抠底 384×384 RGBA 验证通过 |
| AC-01, AC-04 / 静态检查与真机快照交叉核对 | JSON 有效、UI 组件门禁通过、`git diff --check` 无告警、活跃动作 100% 命中图示 | `ExerciseArtworkCatalog.json` 与 `ExerciseTechniqueCatalog.json` 校验通过；`xfit-check-ui-components.py`（92 文件）通过；本需求文件 `git diff --check` 通过；`411` 组映射 0 重复、0 悬空，`2026-12-03 18:40` 手机快照 `204/204` 活跃动作 100% 命中 | PASS | 终端静态校验与交叉脚本实测（`2026-12-03 21:27–21:45`） | HEIC 往返读回确认 `corner_alpha=0` |
| AC-01~04 / 独立模拟器全量单元测试 | `FitnessAppTests` 全绿，新增 6 项 `MachineAssistanceTests` 与图示一致性门禁全绿 | 独立测试模拟器 `iPhone 17 Test` 运行 **`653` executed, `11` skipped, `0` failures**（`26.334s`，`** TEST SUCCEEDED **`）；其中 `MachineAssistanceTests` `6/6`（`0.081s`）、`testArtworkCatalogCoversReviewedDisplayNamesAndTechniqueNames` 通过（`2.799s`） | PASS | `iPhone 17 Test` 全量单测日志（`2026-12-03 21:31`） | 未污染主预览模拟器 |
| AC-01, AC-04 / 独立模拟器相关 UI 测试 | 动作名称/配图选择器与动作说明卡片 UI 测试通过 | `ExerciseDisplayNamesUITests` **`10` executed, `2` skipped, `0` failures**（PASS）；`ExerciseDetailCardsUITests` 4 项说明/缺失历史测试通过，另 2 项既有 `Leg Curl` 详情卡片用例因并发 Release 编译超时与 `REQ-20261201-171936` 计划优先默认值基线差异（`30` vs `35`）失败，与本需求无关 | PASS（本需求相关项全绿；既有 2 项非本需求用例单独记明） | `iPhone 17 Test` UI 测试日志（`2026-12-03 21:44`） | 不掩盖非本需求基线失败 |
| AC-05 / 无签名 iPhoneOS Release 构建 | `generic/platform=iOS` Release 编译通过 | `** BUILD SUCCEEDED **`（退出码 `0`，已清理 `/tmp/xfit-assisted-dip-release`） | PASS | Release 构建日志（`2026-12-03 21:38`） | `CODE_SIGNING_ALLOWED=NO` |
| AC-01~03 / 主预览模拟器真实数据实装核对 | `iPhone 17` 保留真实数据覆盖安装正常启动，核心表零损、`辅助下压` 与快照收敛、实装包内含两张配图 | 覆盖安装带 App Group 权限的 Debug 包并无参正常启动：`PRAGMA quick_check=ok`，安装前后 6 核心表完全守恒（`207` 动作、`84` 场、`529` 快照、`2112` 组、`114` 日程、`40` 餐）；`辅助下压` 动作与今日快照均为 `辅助引体机 / 胸部 / count`，5 组记录 `37.5×14 / 34.38×12 / 31.25×10 / 28.13×8 / 37.5×12` 逐字段一致；实装包 `Assets.car` 含 `ExerciseArtwork-assisted-pull-up` 与 `ExerciseArtwork-assisted-dip` | PASS | [primary-sim-home.png](../../../outputs/design/previews/20261203-assisted-dip-artwork/primary-sim-home.png) · 安装回读日志（`2026-12-03 21:36–21:45`） | 手机只读，未回写 |
| 真机覆盖安装与活动库回读（`D00–D06C`） | `Edward_iPhone` 先备份再安全覆盖安装 `0.5.0 (112)`，回读版本并自动启动，全库 25 表与原图守恒，且真机 `辅助下压` 与今日快照准确收敛 | `D00–D06C` 全部 `PASS`：回读 `PeakEra 0.5.0 (112)` 并成功自动拉起；安装前后 `tables=25->25, rows=3809->3809, photos=9->9`；真机库 `辅助下压` 动作与今日快照由 `自重/其他/kilogram` 收敛为 `辅助引体机/胸部/count`，5 条原 `SetLog`（ID、重量、次数、完成状态、时间戳）100% 一致 | PASS | [阶段固化测试计划](../../releases/0.5.0/2026-12-03-assisted-dip-phone112/阶段固化测试计划.md) · [summary.md](../../../outputs/stage-validation/20261203-assisted-dip-phone112/summary.md) · [D06C.log](../../../artifacts/stage-validation/20261203-assisted-dip-phone112/D06C.log) | 保留 Build 111 既有首页完成态改动，未卸载不清容器 |
| 真机自动化测试（`D07`） | 本次未授权 `XFIT_ALLOW_DEVICE_TESTS=1` | 未执行 | NOT_RUN | [summary.md](../../../outputs/stage-validation/20261203-assisted-dip-phone112/summary.md) | 如需阶段固化时再另行执行 |
| 真人体验验收（`D09`） | 本人在真机确认双图区分、动作说明与 `辅助下压` 辅助重量历史/训练表现 | `2026-12-03 22:46` 本人回复「可以，确认了」完成真机体验验收 | PASS | 本轮会话用户确认（`2026-12-03 22:46:45 +0800`） · [真机人工测试清单.md](../../../outputs/stage-validation/20261203-assisted-dip-phone112/真机人工测试清单.md) | 真人验收通过 |

## 已执行动作

- `2026-12-03 21:05`：收到用户明确确认后创建本需求文档，并在 `REQ-20261118-204113` 补写双向指针。
- `2026-12-03 21:06–21:16`：生成方案 A 成对配图并完成 384 × 384 透明抠底与 48pt 小图对比预览；同步完成 `MachineAssistance` 注册表化改造、`ExerciseCatalogService` 幂等收敛与 `MachineAssistanceTests` 用例扩展（先测 5/5 通过）。
- `2026-12-03 21:26–21:27`：用户确认配图样张后，转换并核验两张 384 × 384 透明 HEIC 合入 `Assets.xcassets`，更新 `ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json` 与图示/说明单测。
- `2026-12-03 21:28–21:45`：依次完成静态与手机快照交叉核对（204/204 活跃动作 0 缺口）、独立测试模拟器全量单测（653/653 0 失败）、相关 UI 测试（`ExerciseDisplayNamesUITests` 10/10 0 失败）、无签名 `iPhoneOS` Release 构建（`** BUILD SUCCEEDED **`），以及主预览模拟器 `iPhone 17` 真实数据保留覆盖安装、实装包资源核对与核心表/5 组记录守恒回读。
- `2026-12-03 22:03–22:10`：收到用户「可以安装到手机」授权后，递增版本号 `111 -> 112`（完整保留 Build `111` 已交付的 `REQ-20261203-210236`），建立 `docs/releases/0.5.0/2026-12-03-assisted-dip-phone112/阶段固化测试计划.md`，执行 `scripts/xfit-stage-validation.sh device` 完成 `D00–D06C` 全通覆盖安装与启动回读，并核对真机 `pre-install` / `post-install` 活动库确认 `辅助下压` 与今日快照准确收敛、5 组原记录与全库 25 表/9 原图 100% 守恒。
- `2026-12-03 22:46`：收到用户「可以，确认了」真机体验验收确认，需求状态更新为 `已验收` 并同步更新阶段计划与需求总索引。

## 结果与遗留项

- 当前结论：本需求已闭环验收（PeakEra `0.5.0 (112)` 实装于 `Edward_iPhone`，本地全量单测、静态门禁、主预览实装、真机安全覆盖安装、25 表/9 原图守恒、真机库收敛及本人真机体验均已通过）。
- 遗留说明：本次未执行真机自动化测试（`D07 NOT_RUN`），且尚未执行 `git commit` / `git tag` / `git push`（待后续统一提交时处理）。

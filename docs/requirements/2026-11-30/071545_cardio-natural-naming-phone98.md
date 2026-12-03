# 需求：日常有氧自然命名、配图与动作说明别名及 Build 98 手机交付

- 需求 ID：`REQ-20261130-071545`
- 创建时间：`2026-11-30 07:15:45 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-11-30 07:15:27 +0800`
- 用户确认摘要：`用户选择方案A（爬坡走改为跑步机爬坡）并回复“3”授权一步到位全做：更新Skill与项目偏好、更新App编辑页有氧预设与配图/动作说明别名、本地验证后无线覆盖安装Build 98，并受控修订本周12/01、12/03、12/04手机日程。`
- 状态：`真机待验收`
- 关联需求：[11/30–12/06 上肢周确认计划同步](063242_confirmed-upper-week-phone.md)、[Build 97 动作调序安装](../../releases/0.5.0/2026-11-27-exercise-order-phone97/阶段固化测试计划.md)、被取代指针（室内单车名称由 `单车有氧` 改为 `室内单车骑行`，且明确室内单车历史标题授权迁移）：[REQ-20261201-214621](../2026-12-01/214621_requirement.md)
- 目标版本/阶段：渐强 `0.5.0 (Build 98)`，单机覆盖安装与本周 R2 命名修订

## 用户原始需求

> 明天那个训练叫做固定单车连续骑行，太难听了，还有椭圆机也是，很不日常不像正常的人类用语啊具体应该如何优化一下，请你给出建议
> 方案A合适，但是爬坡走环城跑步机爬坡比较合适
> 3

## 目标

1. 确立日常自然有氧命名规范（`CARDIO-NAMING-PREF-20261130-01`）：`单车有氧 · 30分钟`（动作名 `单车有氧`）、`椭圆机 · 30分钟`（动作名 `椭圆机`）、`跳绳 · 30分钟`（动作名 `跳绳`）、`跑步机爬坡 · 40分钟`（动作名 `跑步机爬坡`）；力量综合课标题精简为 `上肢综合 · 32组` 等，将做法细节与部位配额写入说明正文。
2. 更新 `xfit-training-coach` Skill 与 `docs/training/用户训练偏好.md`。
3. 更新 App 编辑页有氧预设（`ScheduledPlanEditService.cardioChoices`），并在 `ExerciseArtworkCatalog.json` 与 `ExerciseTechniqueCatalog.json` 为对应 UUID 追加新名别名、保留全部旧名兼容历史记录与配图/动作说明。
4. 以手机实装 Build 97 冻结源码为基线叠加本次 5 份改动构建 Build 98，隔离模拟器定向测试通过后无线覆盖安装至手机（不卸载、不清容器），验证安装前后 25 表守恒。
5. 通过受控单日替换入口（`replacement`）修订本周未开始的 12/01（`单车有氧 · 30分钟`）、12/03（`椭圆机 · 30分钟`）与 12/04（`上肢综合 · 32组`），保留原 R1 日程为已替代记录并完成重复新增 0、独立回读与 25 表守恒核验。

## 非目标与边界

- 不修改任何动作底层 UUID 或已有历史完成记录、旧快照；不删除旧名别名。
- 不修改 11/30 与 12/02 已保存计划及 12/01、12/03、12/04 的训练时长、组次与负重处方。
- 真机 XCTest 保持未授权暂停（`NOT_RUN`）；不写 Notion，不执行 Git commit / tag。

## 当前事实

- Build 98 冻结候选（`/Users/edward/Library/Application Support/XFit/ReleaseCandidates/20261130-cardio-natural-naming-phone98`）相对实装 Build 97 严格仅有 5 个文件差异（`ScheduledPlanEditService.swift`、`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json`、`ScheduledPlanEditTests.swift`、`EditableTrainingPlanUITests.swift`），同等改动已同步至主仓库。
- `scripts/xfit-verify-exercise-techniques.py` 对全库核对时存在一处与本次无关的既有差异（11/24 新增的插销配重式臀推 `1B7909D0-369F-4971-BC98-23CF51D83835` 未收录于目录，单独保留未改）；本次涉及的 `B14AEC6E-...` 与 `F16408B6-...` 全部新旧别名均通过单元测试与资源加载实测。
- 隔离测试模拟器 `XFit-Audit-Temp-iPhone17` 运行 `ScheduledPlanEditTests`（6/6 PASS，含新增自然名称选项/配图/动作说明实测）与 `EditableTrainingPlanUITests/testCardioReplacementRecordsTheNewProject`（1/1 PASS）。
- 07:25 通过统一入口 `scripts/xfit-stage-validation.sh device` 完成 Build 98 签名 Release 构建、覆盖安装、自动启动与版本回读 `0.5.0 (98)`（描述文件有效期至 2026-12-07 06:39 +0800）；安装前后 25 表 3,607 行与 9 张原图 100% 逐字段守恒。
- 07:26 通过受控单日 `replacement` 入口完成 12/01、12/03、12/04 三日 R2 修订：全部预览 0 冲突、首次新增 1、重复新增 0、独立回读一致、写后无参数正常启动通过；25 表由 3,607 行增至 3,623 行（精准新增 3 日程 + 3 模板 + 10 模板动作 = +16 行，原 3 条被替代日程仅状态改为 `skipped`），其余 22 表与 9 张原图 0 变化。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | Skill 与项目偏好记录日常命名规则 | P0 | 本地文档 | 禁用机械书面词，锁定新日常名称表与简洁综合标题规则 |
| AC-02 | App 预设名、配图与动作说明兼容新旧名称 | P0 | UNIT / SIM-UI | 编辑页提供 `单车有氧`/`椭圆机`/`跑步机爬坡`，新旧名称均解析出对应离线配图与动作说明 |
| AC-03 | Build 98 覆盖安装、启动与安装前后全表守恒 | P0 | DEVICE-DATA | D00–D06C 全绿，回读 `0.5.0 (98)`，25 表 3,607 行与 9 原图 0 变更 |
| AC-04 | 12/01、12/03、12/04 受控替换、重复 0 与写后守恒 | P0 | DEVICE-DATA | 三日新标题与显示名独立回读一致，重复新增 0，原 3 日程留档 `skipped`，写后 3,623 行守恒 |
| AC-05 | 真机查看新标题、单车/椭圆机配图与动作说明 | P1 | DEVICE-MANUAL | 本人在手机打开确认展示与体验 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 旧 Skill/App 预设“固定单车连续骑行 / 椭圆机连续训练 / 跑步机坡度走” vs. 新日常命名 | 计划生成、编辑页选项、配图与动作说明查找 | 采用新默认并保留旧名别名兼容历史 | 用户确认方案 A（爬坡改为跑步机爬坡）并选 3 全量落地 | 已解决 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `~/.codex/skills/xfit-training-coach/SKILL.md`、`docs/training/用户训练偏好.md` | 文档复核 | 已验证 |
| AC-02 | `ScheduledPlanEditService.swift`、`ExerciseArtworkCatalog.json`、`ExerciseTechniqueCatalog.json` | `ScheduledPlanEditTests` (6/6) + `EditableTrainingPlanUITests` (1/1) | 已验证 |
| AC-03 | Build 98 冻结候选 + `scripts/xfit-stage-validation.sh device` | D00–D06C + 25 表守恒 | 已验证 |
| AC-04 | `outputs/training-plan/2026-11-30-upper-week/naming-r2/` | `sync_r2.py` 预览/写入/重复/回读/守恒 | 已验证 |
| AC-05 | 手机「渐强」日程与详情页 | 真人体验 | 待验收 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 文档与 Skill | 新命名规则落地 | 已更新 `SKILL.md` 与 `CARDIO-NAMING-PREF-20261130-01` | PASS | [用户训练偏好.md](../../training/用户训练偏好.md) | 保留历史记录 |
| AC-02 / 隔离模拟器单元与 UI | 预设、配图、说明与换项流程通过 | `ScheduledPlanEditTests` 6/6 PASS，`testCardioReplacementRecordsTheNewProject` 1/1 PASS；配图 283 唯一键校验通过 | PASS | `/Users/edward/Library/Application Support/XFit/ReleaseCandidates/20261130-cardio-natural-naming-phone98/targeted-sim-tests-r2.xcresult` | 未跑全量回归；既有 `1B7909D0` 说明缺口单列未动 |
| AC-03 / 真机 Build 98 覆盖安装 | D00–D06C 全通，数据 100% 守恒 | 覆盖安装成功并自动启动，回读 `0.5.0 (98)`，描述文件至 12/07 06:39；25 表 3,607 行与 9 原图逐字段一致 | PASS | [阶段摘要](</Users/edward/Library/Application Support/XFit/DeviceBackups/20261130-phone98-cardio-naming/report/summary.md>)、[build98-install-conservation.json](../../../outputs/training-plan/2026-11-30-upper-week/naming-r2/build98-install-conservation.json) | 禁止卸载或清容器 |
| AC-04 / 手机 R2 三日改名与回读 | 三日替换、重复 0、回读与守恒 | 12/01 `单车有氧 · 30分钟`、12/03 `椭圆机 · 30分钟`、12/04 `上肢综合 · 32组` 全部预览 0 冲突、重复新增 0、回读一致；25 表 3,607 → 3,623（+16 行，原 3 日程 `skipped`），9 原图不变 | PASS | [sync-verification.json](../../../outputs/training-plan/2026-11-30-upper-week/naming-r2/sync-verification.json)、[conservation.json](../../../outputs/training-plan/2026-11-30-upper-week/naming-r2/conservation.json) | 11/30 与 12/02 保持原 R1 不变 |
| AC-05 / 真人体验验收 | 手机核对新标题、配图与说明 | 待本人查看确认 | BLOCKED_HUMAN | — | 未宣称阶段 GO |

## 已执行动作

- 更新 Skill、项目偏好、App 编辑预设与配图/动作说明别名（保留全部旧别名），并补充单测与 UI 测试断言。
- 基于 Build 97 冻结源码建立 Build 98 候选，在独立测试模拟器通过 6 项单元与 1 项 UI 端到端测试。
- 通过 `scripts/xfit-stage-validation.sh device` 无线覆盖安装 Build 98，验证 D00–D06C 全绿及 25 表 3,607 行守恒。
- 通过受控单日 `replacement` 入口同步 12/01、12/03、12/04 三日 R2 修订，完成重复新增 0、独立回读、无参数正常启动与写后 25 表守恒验证。

## 结果与遗留项

- 当前结论：Build 98 已覆盖安装并回读生效，本周 12/01、12/03、12/04 新日常命名日程已同步手机且全表守恒，需求状态为 `真机待验收`。
- 剩余门禁：本人在手机上实际查看 12/01、12/03、12/04 日程卡片、单车/椭圆机离线配图及动作说明（`AC-05 / BLOCKED_HUMAN`）；真机 XCTest 为 `NOT_RUN`。

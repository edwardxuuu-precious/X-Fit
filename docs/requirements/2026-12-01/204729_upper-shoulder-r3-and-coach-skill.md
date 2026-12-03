# 需求：本周肩部加练与上肢周每日练肩规则更新

- 需求 ID：`REQ-20261201-204729`
- 创建时间：`2026-12-01 20:47:29 +0800`
- 最后更新：`2026-12-01 20:57:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 20:07:56 +0800`（建档于 `20:47:29 +0800`）
- 用户确认摘要：`用户于2026-12-01 20:07回复「方案1，均衡版，先更新本机的skill」：确认本周方案1（不动周五12/04上肢综合32组；新增12/02肩部专项6动作24组；12/01单车有氧顺延至12/03、12/03椭圆机顺延至周六12/05以保本周2次有氧），确认12/14起上肢周每日含肩、至少6动作24组且零重复的均衡版（前8/中8/后8），本次仅更新项目偏好/方法文档与本机xfit-training-coach skill，不修改App自动教练算法或新增TrainingPreferenceRevision。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261203-132016`（[132016_specialty-min-two-exercises-upper-plan1.md](../2026-12-03/132016_specialty-min-two-exercises-upper-plan1.md)，正式替代本需求 `UPPER-SHOULDER-PREF-20261201-01` 与 `MANUAL-METHOD-20261201-19` 中 `12/14` 上肢周周一/周三单排 1 位手臂、1 位肩或 1 位腹的旧配额，升级为边界 A［专项课单部位 ≥ 2 动作］＋方案 1［周一胸 4＋肩 2＋腹 2、周三背 4＋肩 2＋腹 2、周五上肢综合 32 组不动］）
  - `REQ-20261202-083017`（[083017_shoulder-r4-36sets-20261202.md](../2026-12-02/083017_shoulder-r4-36sets-20261202.md)，正式取代本需求中 `2026-12-02` 的 6 动作 24 组 R3 处方，拓展为 9 动作 36 组 `UPPER-20261130-R4`；本需求的 `UPPER-SHOULDER-PREF-20261201-01` 长期偏好、`MANUAL-METHOD-20261201-19`、本机 Skill 更新与本周有氧顺延方向保持有效）
  - `REQ-20261130-063242`（[063242_confirmed-upper-week-phone.md](../2026-11-30/063242_confirmed-upper-week-phone.md)，本周 11/30–12/06 上肢周 R1）
  - `REQ-20261130-071545`（[071545_cardio-natural-naming-phone98.md](../2026-11-30/071545_cardio-natural-naming-phone98.md)，本周 R2 日常有氧与综合课简洁命名）
  - `REQ-20261201-131338`（[131338_requirement.md](131338_requirement.md)，Build 103 有氧拆分为独立 `单车有氧` / `椭圆机` 与全量配图）
  - `REQ-20261201-165355`（[165355_requirement.md](165355_requirement.md)，待装机纠偏迁移：将今早提前完成的背部训练从 `12/02` 迁回 `12/01` 并把 `12/01` 单车顺延至 `12/02`）
  - `REQ-20261201-165511`（[165511_coach-workout-notes-loop.md](165511_coach-workout-notes-loop.md)，训练备注提取与响应闭环）
- 目标版本/阶段：本机训练偏好、编排方法、教练 Skill 与本周 `UPPER-20261130-R3` 处方及同步包；不改 App Swift 源码或 `TrainingPreferenceRevision`。

## 用户原始需求

> - `这周的计划肩膀训练量不够怎么办`
> - `综合课不想改 本周单独加练一次肩膀，下次上肢训练的时候把肩膀每天都训练到，但是注意不要有太多重复性，你看下如何安排比较合适`
> - `今天的不是说了顺延吗，但是明天先做力量，这周要做两次有氧。肩膀也要有至少6个动作，总计至少24组。`
> - `方案1，均衡版，先更新本机的skill`

## 目标

1. **本周单周修订 `UPPER-20261130-R3`（方案 1）**：
   - 保持 `12/04`（周五）`上肢综合 · 32组`（`F5CCA7E6-E946-52C6-959F-41004A78E0E5`）原样不动；
   - 新增 `12/02`（周三）`肩部专项 · 24组`（6 个不同肩部抗阻动作 × 4 组，前 8 / 中 8 / 后 8，全部避开周五 3 项哑铃动作，0 重复，完整估时 ≤ 90 分钟）；
   - 保住本周 2 次完整有氧：原 `12/01` 未做的 `单车有氧 · 30分钟` 顺延至 `12/03`（周四），原 `12/03` 的 `椭圆机 · 30分钟` 顺延至 `12/05`（周六，单周周末有氧例外）；
   - 生成符合 Build 103 活跃目录（含拆分后的独立 `单车有氧` `A91B4C2E` 与 `椭圆机` `E42C8A9F`）及 `ConfirmedDailyTrainingPlanService` 合同的同步载荷与脚本。
2. **下次上肢周起（2026-12-14 起）常态编排偏好与方法更新（均衡版）**：
   - 追加 `UPPER-SHOULDER-PREF-20261201-01`（[用户训练偏好.md](../../training/用户训练偏好.md)）与 `MANUAL-METHOD-20261201-19`（[训练编排方法.md](../../training/训练编排方法.md)）：上肢周 3 次力量每日均练肩，全周肩部至少 6 个不同动作、至少 24 个直接工作组，采用前 8 / 中 8 / 后 8 均衡版、三日器械与动作 0 重复，保持周五综合 8 位不变、8×4=32 组、≤ 90 分钟、胸 ≥ 4、背 ≥ 4、每周 ≥ 4 种不同腹部与胸三头/背二头配对。
3. **本机教练 Skill 更新**：
   - 更新规范路径 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`（`/Users/edward/.agents/skills/xfit-training-coach` 符号链接指向同一文件），固化多日肌群覆盖错峰零重复原则与写入前目标日实时库冲突/防重复有氧检查门。

## 非目标与边界

- 不修改 App Swift 代码、不修改 App 自动周教练算法、不新增 App `TrainingPreferenceRevision`（保持 `TP-20261126-11`）。
- 不改动 `11/30`、`12/01` 已完成训练记录，不改动 `12/04` 周五 `上肢综合 · 32组` 原日程与逐组处方，不提前生成 `12/14` 具体重量。
- 不绕过 App 受控导入入口直改 SQLite，不在 `12/02` 被占用且 `12/01` 仍保留原单车日程时半套写入跨日有氧导致重复排课。
- 本轮不执行 `git commit`、`git tag` 或真机覆盖安装。

## 当前事实

- **2026-12-01 20:21 新鲜手机只读备份**（`/Users/edward/Library/Application Support/XFit/DeviceBackups/20261201-shoulder-r3-sync/pre-r3/phone-application-support/default.store`，`Edward_iPhone` Build 103）：
  - `11/30`：`胸部专项＋三头＋核心 · 32组`（`079FA195`，`completed`，32 组，含 2 个核心动作）
  - `12/01`：`单车有氧 · 30分钟`（`AE8A04C4`，`planned`，尚未执行）
  - `12/02`：`背部专项＋二头＋核心 · 32组`（`6ACCA7D9`，`completed`，关联实际场次 `521ADDE4`，`startedAt=2026-12-01 08:54`，`trainingLocalDay='2026-12-02'`，33 组，含 2 个核心动作，本周 4 个不同腹部动作已达标）
  - `12/03`：`椭圆机 · 30分钟`（`F5CCA9BC`，`planned`）；`12/04`：`上肢综合 · 32组`（`F5CCA7E6`，`planned`）；`12/05`、`12/06` 空。
  - Build 103 活跃目录已含拆分后的 `单车有氧`（`A91B4C2E-7D6F-4E81-9A30-5C1E2B4F8D11`）与 `椭圆机`（`E42C8A9F-3B51-4D72-8E19-6A4F9C2D7B22`），原合并动作 `B14AEC6E` 已归档；本次 6 个肩部动作与 2 个独立有氧动作 `8/8` 精确命中 Build 103 离线配图。
- **实时真机状态与阻塞原因**：
  - `2026-12-01 20:55` 核查 `devicectl device info lockState`：`passcodeRequired: true`（手机已锁屏，只读预检无法连接 App 进程）。
  - 更根本的前置依赖：`REQ-20261201-165355`（将今早提前完成的背部训练 `6ACCA7D9`/`521ADDE4` 从 `12/02` 迁回 `12/01` 并把 `12/01` 单车 `AE8A04C4` 顺延到 `12/02` 的启动幂等纠偏）当前处于 `开发中`、尚未装入真机。只要 `12/02` 仍挂着已完成日程与实际场次，`ConfirmedDailyTrainingPlanService` 按规则必然拒绝写入新 `12/02` 日程；而若此时单独写入 `12/03 单车有氧`，后续 `165355` 装机把 `AE8A04C4` 顺延到 `12/02` 时会制造重复单车日程。因此本轮严格保持 **手机写入 0**，待 `165355` 装机并在 App 内顺移两条有氧腾空 `12/02` 后，一键运行已备好的 `sync_shoulder_r3.py` 即可安全写入 `12/02` 肩部专场。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `用户训练偏好.md` 追加 `UPPER-SHOULDER-PREF-20261201-01`、`训练编排方法.md` 追加 `MANUAL-METHOD-20261201-19`、本机 `xfit-training-coach/SKILL.md` 更新通用多日错峰零重复与写前冲突防重复流程，且不破坏既有 `<!-- xfit-coach-session-constraints -->` 机器校验块 | P0 | STATIC / PYTHON | `git diff --check` 通过；`scripts/tests` 全绿；既有 `11/30` 计划校验仍 `PASS` |
| AC-02 | 生成 `UPPER-20261130-R3` 完整处方（`plan-r3.md`）、`review.json` 与训练备注核验：`12/02` 含 6 个不同肩部动作共 24 组（前 8/中 8/后 8）、与 `12/04` 综合课 0 重复、完整估时 ≤ 90 分钟、备注回应 `PASS` | P0 | STATIC / PYTHON | `validation.json` 返回 `PASS_R3_SINGLE_WEEK_EXCEPTION`；估时 `78.33` 分钟；与 `12/04` 重叠 `[]`；`noteAudit.status == PASS` |
| AC-03 | 3 份单日同步载荷（`12/02` 肩、`12/03` 单车、`12/05` 椭圆机）全部满足 `ConfirmedDailyTrainingPlanService.validate()` 协议且 8/8 精确命中 Build 103 活跃目录与离线配图 | P0 | STATIC / PYTHON | 3 份 JSON 合同自检与 Build 103 实库目录/配图核对 100% 通过 |
| AC-04 | `Edward_iPhone` 受控同步 `12/02` 肩部专项（及本周两有氧就位）、重复预览新增 0、独立回读与全库守恒验证通过，并按需单向刷新主模拟器 | P0 | DEVICE-DATA | 待 `REQ-20261201-165355` 装机迁回 `12/02` 背部记录并解锁手机后执行 |
| AC-05 | 本人在真机确认 12/02 肩部专项与两次有氧日程显示、配图与训练体验 | P1 | DEVICE-MANUAL | 真机同步后由本人确认 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本周连练 3 天力量、周三 6 动作 24 组、周六补第 2 次有氧 vs 长期 3 力量 2 有氧 / 周末休息 / 8 动作 32 组默认 | 仅本周 `11/30–12/06` 单周例外 | 是否确认方案 1（周三 6×4=24 组肩专场＋周四单车＋周五综合不动＋周六椭圆机） | 用户明确回复「方案1」，确认单周例外，不改长期默认 | 已决定并归档 |
| C-02 | 下次上肢周（`12/14` 起）每日含肩 ≥6 动作 24 组 vs 原周一/周三手臂各 2 位配额 | 人工编排上肢周配额（周五综合不动） | 周三肩 2 选均衡版（史密斯肩推＋后束）还是中后束优先；手臂专项日微调至 1 位 | 用户明确回复「均衡版」，全周前 8/中 8/后 8、0 重复 | 已决定并归档 |
| C-03 | 长期规则落地范围：本机文档与 Skill vs App 自动周教练代码与 `TrainingPreferenceRevision` | 本轮修改边界 | 是否同步改 App 自动教练算法 | 用户明确回复「先更新本机的skill」，本轮不改 App 代码与运行偏好 | 已决定并实施 |
| C-04 | `12/02` 手机写入 vs Build 103 实时库 `12/02` 仍挂着 `REQ-20261201-165355` 待纠偏的今早背部记录 | 真机写入前置条件与防重复有氧 | 发现冲突时是否停止写入并等待前置装机解阻 | 按既有安全与导入规则停止写入（写手机 0），交付就绪包与解阻步骤 | 已拦截保护 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/training/用户训练偏好.md`、`docs/training/训练编排方法.md`、`/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`（`/Users/edward/.agents/skills/xfit-training-coach` 符号链接指向同文件） | `git diff --check`、`scripts/tests`（84 tests）、`xfit-validate-coach-plan.py` 回归校验既有 `11/30` 方案 | 已完成 |
| AC-02, AC-03 | `outputs/training-plan/2026-11-30-upper-week/shoulder-r3/`（`plan-r3.md`、`review.json`、`notes-context.json`、`2026-12-02-shoulder-r3-packet.json`、`2026-12-03-bike-r3-packet.json`、`2026-12-05-elliptical-r3-packet.json`、`packet-manifest.json`、`build_r3.py`、`sync_shoulder_r3.py`） | `build_r3.py` + `xfit-validate-coach-plan.py --notes-context` + Build 103 实库与合同脚本核验 | 已完成 |
| AC-04 | `sync_shoulder_r3.py`（已就绪，待前置解阻后执行） | 真机 `lockState` 核验与新鲜只读备份复核 | 阻塞（`BLOCKED_ENV`） |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 本地静态检查 | 文档无格式/空白错误，既有偏好校验块不被破坏 | `git diff --check` 退出码 0；既有 `11/30` `review.json` 校验 `PASS`（退出码 0） | PASS | 终端校验输出（`2026-12-01 20:55`） | 未修改任何 Swift 代码 |
| AC-01~03 / Python 与计划校验 | `scripts/tests` 全绿；R3 估时/去重/目录/配图/备注与 3 份载荷合同全过 | `scripts/tests` **84/84 OK**；`validation.json` 为 `PASS_R3_SINGLE_WEEK_EXCEPTION`（`78.33` 分钟、0 重叠、8/8 Build 103 活跃目录与配图命中、`noteAudit=PASS`）；3 份载荷 Swift 合同校验全过 | PASS | `outputs/training-plan/2026-11-30-upper-week/shoulder-r3/validation.json`、`standard-validator-raw.json` | 仅预期内的单周 6 动作例外偏离正常 8 动作默认 |
| AC-__ / 模拟器 UI / 通用构建 | 本轮不改 App 代码，不适用 | 未执行 | NOT_RUN | — | 用户明确「先更新本机的skill」 |
| AC-__ / 真机覆盖安装 / 真机自动化 | 本轮不涉及装机或真机 XCTest | 未执行 | NOT_RUN | — | — |
| AC-04 / 活动 App Group 同步与回读 | 写入 `12/02` 肩部专场并完成幂等/回读/全库守恒 | `20:21` 完成写前新鲜备份；`20:55` 真机锁屏（`passcodeRequired: true`），且实库 `12/02` 仍挂着 `REQ-20261201-165355` 待装机纠偏的 `6ACCA7D9`/`521ADDE4`，为防绕过门禁或制造重复单车日程未执行任何写入（写手机 0） | BLOCKED_ENV | `/Users/edward/Library/Application Support/XFit/DeviceBackups/20261201-shoulder-r3-sync/pre-r3/` | 解阻条件见下方遗留项 |
| AC-05 / 真人体验验收 | 真机同步后由本人确认 | 尚未写入真机 | BLOCKED_HUMAN | — | 待 `AC-04` 完成后核对 |

## 已执行动作

- `2026-12-01 20:21`：从 `Edward_iPhone` 拉取新鲜写前只读备份 `pre-r3`，复核 Build 103 活跃目录与 `11/30–12/06` 全部日程/场次，确认 `12/02` 仍挂着 `REQ-20261201-165355` 待纠偏的今早背部记录，且独立 `单车有氧`/`椭圆机` 已激活。
- `2026-12-01 20:47`：通过 `scripts/xfit-new-requirement.sh` 正式建档 `REQ-20261201-204729`。
- `2026-12-01 20:48–20:51`：更新 `docs/training/用户训练偏好.md`（`UPPER-SHOULDER-PREF-20261201-01`）、`docs/training/训练编排方法.md`（`MANUAL-METHOD-20261201-19`）与 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`。
- `2026-12-01 20:51–20:55`：提取最新 `notes-context.json`，生成并校验 `outputs/training-plan/2026-11-30-upper-week/shoulder-r3/` 完整处方、3 份单日载荷与同步脚本；运行 `scripts/tests`（84/84 OK）、既有 `11/30` 回归校验与 3 份载荷合同复核；核查真机锁屏与 `12/02` 冲突门禁后保持手机零写入。

## 结果与遗留项

- **当前结论**：**`本地已验证`**（本机偏好、方法、Skill 与 `UPPER-20261130-R3` 处方/载荷/脚本全部完成并本地校验通过；**手机尚未写入，手机数据 0 变动**）。
- **真机同步解阻步骤（零重复、零脏写）**：
  1. 完成并覆盖安装正在开发中的 [REQ-20261201-165355](165355_requirement.md) 到 `Edward_iPhone` → 首次启动自动将今早背部记录从 `12/02` 迁回 `12/01`，并将原 `12/01` 单车有氧（`AE8A04C4`）顺延至 `12/02`。
  2. 在手机 App 日历里把 `12/03 椭圆机 · 30分钟` 改期到 `12/05`（周六），再把 `12/02 单车有氧 · 30分钟` 改期到 `12/03`（周四）——原生改期保留确认来源审计链，零重复，直接腾空 `12/02`。
  3. 保持手机亮屏解锁，一键执行同步 `12/02 肩部专项 · 24组`：
     - 先备份写前手机库到 `<pre-apply-dir>`，再运行：
       `python3 outputs/training-plan/2026-11-30-upper-week/shoulder-r3/sync_shoulder_r3.py --apply --days 2026-12-02 --baseline-dir "<pre-apply-dir>" --run-tag r3-final`
     - 写后校验通过后，运行 `python3 scripts/xfit-refresh-simulator-from-phone.py` 单向刷新主预览模拟器。

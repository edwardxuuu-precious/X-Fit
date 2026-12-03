# 需求：确定性导入包编译器与计划vs实际自动复盘对照脚本

- 需求 ID：`REQ-20261203-225259`
- 创建时间：`2026-12-03 22:52:59 +0800`
- 最后更新：`2026-12-03 22:59:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 22:52:25 +0800`
- 用户确认摘要：`用户于2026-12-03 22:52确认需求单：新建确定性导入包编译器scripts/xfit-compile-plan-packets.py与计划vs实际只读复盘对照脚本scripts/xfit-review-plan-vs-actual.py及各自单测，更新Skill对应references/与训练编排方法，不改App Swift代码、TP-20261126-11或手机记录。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261203-220409`（[220409_coach-skill-architecture-cache-gates.md](./220409_coach-skill-architecture-cache-gates.md)，本需求在其上补齐下游 `review.json → packet.json` 确定性编译与「计划 vs 实际」自动复盘对照两环）
- 目标版本/阶段：下游训练脚本、单元测试、Skill 按需参考文档与训练编排方法；不修改 App Swift 代码、内置自动周教练、`TP-20261126-11` 或手机设备，手机写入 0。

## 用户原始需求

> - `还有什么方面值得优化吗`
> - `可以的  全做了`
> - 最终答复：`确认`

## 目标

1. 新建通用导入包编译器 [xfit-compile-plan-packets.py](../../../scripts/xfit-compile-plan-packets.py) 及单测 [test_compile_plan_packets.py](../../../scripts/tests/test_compile_plan_packets.py)：内联前置执行 `xfit-validate-coach-plan.py` 全部门禁（顺序、整周、配图目录与备注/基线校验），严格对齐 `ConfirmedDailyTrainingPlanPacket` 与 `WorkoutSetPlan` Swift Codable 合同，生成确定性 UUID v5、`sourceSHA256`、`packet.json` 与 `packet-manifest.json`，默认防覆盖，纯本地编译不写设备。
2. 新建「计划 vs 实际」只读复盘对照脚本 [xfit-review-plan-vs-actual.py](../../../scripts/xfit-review-plan-vs-actual.py) 及单测 [test_review_plan_vs_actual.py](../../../scripts/tests/test_review_plan_vs_actual.py)：复用只读加载器，按全局最大动作 UUID 重合度自动对齐同日与 ±1 天提前/顺延训练，逐动作输出原处方、实测完成、达标判定、本人备注与仅针对抗阻动作的进阶候选/同重掉次 Deload 提案信号。
3. 更新按需参考文档 [post-workout-review.md](/Users/edward/.codex/skills/xfit-training-coach/references/post-workout-review.md)、[device-sync-and-archive.md](/Users/edward/.codex/skills/xfit-training-coach/references/device-sync-and-archive.md) 与 [训练编排方法.md](../../training/训练编排方法.md)（`MANUAL-METHOD-20261203-24`），保持主 `SKILL.md` ≤ 5 KB、速查卡 ≤ 4 KB 不膨胀。

## 非目标与边界

- 不修改 App Swift 代码、内置自动周教练或运行偏好（保持 `TP-20261126-11`）。
- 不修改已确认训练规则、配额、`14/12/10/8` 默认组型或本周/历史已完成记录；不读写手机（手机写入 0）。

## 当前事实

- Swift 合同已在 [ConfirmedDailyTrainingPlanService.swift](../../../FitnessApp/Features/Training/Services/ConfirmedDailyTrainingPlanService.swift#L4-L40) 与 [TrainingModels.swift](../../../FitnessApp/Core/Models/TrainingModels.swift#L69-L405) 核实。
- 在本周 `outputs/training-plan/2026-11-30-upper-week/` 确认包 ＋ `2026-12-03` 真实手机只读快照上端到端实测 `xfit-review-plan-vs-actual.py`：自动精准匹配 `11/30` 胸日（`EXACT_DAY`）、`12/02→12/01` 背日（`SHIFTED_DAY`）与 `12/04→12/03` 上肢综合（`SHIFTED_DAY`），完整标出 `史密斯平卧推` 备注优先与 2 连达上限候选、`12/03` 综合课肩推/侧平举（次日接续 `12/02` 肩专项后的）次数下滑信号，且计时有氧不再误报掉次。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `xfit-compile-plan-packets.py` 拦截不合规 `review.json`，对合规输入幂等编译 Swift 合同 `packet.json` + `packet-manifest.json`（字节与 UUID 完全一致，默认防覆盖） | P0 | UNIT / CLI (PYTHON) | `test_compile_plan_packets.py` 2/2 PASS |
| AC-02 | `xfit-review-plan-vs-actual.py` 支持 SQLite/JSON 双源、全局最大重合度 ±1 天匹配、防 0 重合有氧抢占、备注串联与抗阻专属进阶/Deload 信号，不改源库 | P0 | UNIT / CLI (PYTHON) | `test_review_plan_vs_actual.py` 3/3 PASS；本周真实包＋`12/03` 快照端到端实测通过 |
| AC-03 | Skill 参考与方法文档接入新命令，主 `SKILL.md` ≤ 5 KB、速查卡 ≤ 4 KB，`scripts/tests` 与 `tests/` 全绿 | P0 | STATIC / UNIT (PYTHON) | `scripts/tests` 123/123 OK、`tests/` 9/9 OK、`git diff --check` 退出码 0 |
| AC-04 | 未修改 App Swift 源码、`TP-20261126-11` 或手机设备 | P0 | STATIC | 本轮未触碰 App 源码，手机写入 0 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| - | 未发现冲突 | 纯下游只读/本地编译工具补齐，不替代既有训练或校验规则 | 确认新建编译脚本与复盘对照脚本 | 用户于 `2026-12-03 22:52` 明确答复 `确认` | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `scripts/xfit-compile-plan-packets.py` | `scripts/tests/test_compile_plan_packets.py` | 已完成 |
| AC-02 | `scripts/xfit-review-plan-vs-actual.py` | `scripts/tests/test_review_plan_vs_actual.py`、真实 `11/30–12/04` 包＋`12/03` 快照端到端实测 | 已完成 |
| AC-03 | `~/.codex/skills/xfit-training-coach/references/post-workout-review.md`、`device-sync-and-archive.md`、`docs/training/训练编排方法.md`、`docs/requirements/INDEX.md` | `scripts/tests`（123/123）、`tests/`（9/9）、`git diff --check` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 确定性编译与门禁单测 | 坏序列被拒、合规输入幂等输出、CLI 防覆盖生效 | `test_compile_plan_packets.py` **2/2 PASS**（重复编译字节/UUID 100% 一致） | PASS | 终端测试输出（`2026-12-03 22:54 & 22:58`） | — |
| AC-02 / 复盘对照单测与真实快照实测 | 3 项单测全过，本周真实包＋`12/03` 快照精准匹配 `EXACT_DAY`/`SHIFTED_DAY` | `test_review_plan_vs_actual.py` **3/3 PASS**；真实 `11/30–12/04` 确认包＋`12/03` 只读快照端到端输出完整复盘表 | PASS | 终端实测（`2026-12-03 22:57–22:58`） | 实测抓出并修复了贪心抢占与计时有氧误报 2 个问题 |
| AC-03~04 / 全量回归与边界 | `scripts/tests`、`tests/` 全绿，`git diff --check` 0，手机写入 0 | `scripts/tests` **123/123 OK**、`tests/` **9/9 OK**；主 `SKILL.md` 与速查卡体积守护测试继续 PASS；`git diff --check` 退出码 `0`；手机写入 `0` | PASS | 终端全量回归输出（`2026-12-03 22:58–22:59`） | — |
| AC-__ / 真机写入与 `12/06` 正式复盘 | 本轮不写设备 | 未执行（`NOT_RUN`） | NOT_RUN | — | 将于 `2026-12-06` 周期复盘首次正式投入使用 |

## 已执行动作

- `2026-12-03 22:52`：建档 `REQ-20261203-225259` 并核对 Swift 导入包枚举合同。
- `2026-12-03 22:53–22:58`：新建 `scripts/xfit-compile-plan-packets.py`、`scripts/xfit-review-plan-vs-actual.py` 及两份单测；在真实 `11/30–12/04` 确认包 ＋ `12/03` 快照上端到端实测并修复跨日抢占与计时有氧误报；更新 Skill 两份 `references/` 与 `训练编排方法.md`。
- `2026-12-03 22:58–22:59`：跑通 `scripts/tests`（123/123 OK）、`tests/`（9/9 OK）、刷新 `docs/requirements/INDEX.md` 并完成 `git diff --check`。

## 结果与遗留项

- **当前结论**：**`本地已验证`**（AC-01~AC-04 全 PASS；手机写入 0）。
- **收口说明**：从上下文聚合缓存 → 阶段 1 骨架校验 → 阶段 2 详表/目录/备注校验 → 确定性编译导入包 → 练后计划 vs 实际自动复盘的整条本地工具链现已全线闭环，直接留给 `12/06` 周期复盘与 `12/14` 上肢周实战检验。

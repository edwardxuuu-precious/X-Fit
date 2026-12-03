# 需求：课内模块顺序、生理协同与综合课主力肌群规则

- 需求 ID：`REQ-20261203-210936`
- 创建时间：`2026-12-03 21:09:36 +0800`
- 最后更新：`2026-12-03 21:18:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 21:09:23 +0800`（范围 A 确认于 `20:58:38 +0800`，综合课主力肌群及 2 简单腹巩固规则确认于 `21:09:23 +0800`）
- 用户确认摘要：`用户于2026-12-03 21:09确认范围A及综合课新配额（自2026-12-14上肢周起周五上肢综合改为胸2+背2+肩2+腹2，正式替代REQ-20261203-132016中周五旧拼盘不动条款），同步更新xfit-training-coach skill、项目偏好、编排方法及xfit-validate-coach-plan.py课内顺序与主力肌群校验，不改App代码、TP-20261126-11或本周已完成记录。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261203-132016`（[132016_specialty-min-two-exercises-upper-plan1.md](./132016_specialty-min-two-exercises-upper-plan1.md)，本需求正式替代其中「边界 A 仅专项课生效、周五上肢综合保留旧 `胸1+背1+肩3+二头1+三头1+腹1` 拼盘」条款；其周一 `胸4+肩2+腹2` 与周三 `背4+肩2+腹2` 配额保留，双向指针已互挂）
- 目标版本/阶段：本机 `xfit-training-coach` skill、项目训练偏好/编排方法与 `scripts/xfit-validate-coach-plan.py` 校验门禁；不修改 App Swift 源码、不新增 App `TrainingPreferenceRevision`（保持 `TP-20261126-11`）、不改写本周 `11/30–12/06` 日程或今日已完成记录，手机写入 0。

## 用户原始需求

> - `一个肩膀直接接入胸了 好奇怪，部位要有逻辑不要分开练，要符合肌肉生长还有工作原理啊，这里训练编排skill要优化，请你具体给建议`（附今日提前执行的 `上肢综合 · 32组` 截图：第 1 项 `坐姿哑铃肩推` 后紧接第 2 项 `史密斯卧推`、第 3 项 `双滑轮低位划船`，肩中/后束被拆到后面）
> - `原定周五这堂课我今天已经完成了。，本次改动按照范围A`
> - `C-01也有问题啊，我综合训练，例如上肢这个，不要求全部练到，但是主力肌群肯定要练到，而且至少要两个动作吧，加强并且做好平衡，最好是复合型动作。这个也要更新`
> - `还可以穿插两个相对简单的腹肌动作巩固`
> - 最终答复：`确认`

## 目标

1. 更新本机 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`（`/Users/edward/.agents/skills/xfit-training-coach` 符号链接指向同文件）：新增「课内模块顺序与生理逻辑」章节并更新综合课主力肌群与单部位 ≥ 2 动作（复合优先）的通用流程，接入 `--require-sequence` 脚本门禁，不往 Skill 硬编码个人日期、重量或数值。
2. 在 [用户训练偏好.md](../../training/用户训练偏好.md) 追加 `SEQUENCE-COMPOSITE-PREF-20261203-01` 与 `UPPER-SHOULDER-PREF-20261203-03`（归档旧 JSON 标记并保留 `<!-- xfit-coach-session-constraints -->` 不动），在 [训练编排方法.md](../../training/训练编排方法.md) 追加 `MANUAL-METHOD-20261203-21`，并与 `REQ-20261203-132016` 完成双向替代指针互挂。
3. 增强 [xfit-validate-coach-plan.py](../../../scripts/xfit-validate-coach-plan.py)（新增 `--require-sequence` 与自动字段检测）及单元测试 [test_coach_plan_validation.py](../../../scripts/tests/test_coach_plan_validation.py)，自动拦截同部位拆散（放行前置 `opening_core_stability`）、垂直推直连水平推无拉缓冲、水平推直连垂直推在含拉课中缺拉缓冲、同部位/协同孤立前置、负重核心先于首个复合主项、交替块不相邻、单部位不足 2 动作及综合课主力肌群缺少复合动作，同时保持历史 R3 精确回归不破。

## 非目标与边界

- 不修改本周 `11/30–12/06` 日程及今日 `2026-12-03` 已提前完成的 `上肢综合 · 32组` 记录，不读写手机（手机写入 0）。
- 不修改 App Swift 代码、自动周教练算法或 App 运行偏好（保持 `TP-20261126-11`）。
- 不提前生成 `2026-12-14` 上肢周或下个下肢周的具体重量处方，待周期复盘基于新鲜 App 实际编排。

## 当前事实

- 今日已完成的 `2026-12-04`（提前至 `12/03` 执行）`上肢综合 · 32组` 原顺序为 `1.坐姿哑铃肩推 → 2.史密斯平卧推 → 3.双滑轮低位划船 → 4.哑铃侧平举 → 5.哑铃反向飞鸟↔6.水平伐木 → 7.绳索弯举↔8.绳索下压`，存在垂直推直连水平推与肩部拆散问题。
- 此前 `xfit-validate-coach-plan.py` 仅校验动作数、工作组数、估时上限和备注回应，对课内顺序、推拉协同及综合课主力肌群下限盲检。
- 今日 `13:19` 确认的 `REQ-20261203-132016` 保留了周五旧拼盘配额，本轮经用户明确确认正式替代该条款。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 本机 `SKILL.md` 新增课内模块顺序/生理协同与综合课主力肌群 ≥ 2 动作（复合优先）规则及 `--require-sequence` 闭环，无硬编码个人日期或重量 | P0 | STATIC | 文本与路径核验通过 |
| AC-02 | `用户训练偏好.md` 追加 `SEQUENCE-COMPOSITE-PREF-20261203-01` 与 `UPPER-SHOULDER-PREF-20261203-03`、`训练编排方法.md` 追加 `MANUAL-METHOD-20261203-21`、与 `REQ-20261203-132016` 完成双向替代指针互挂，不破坏原 `<!-- xfit-coach-session-constraints -->` 校验块 | P0 | STATIC / PYTHON | `git diff --check` 通过；偏好解析与旧计划 CLI 校验兼容通过 |
| AC-03 | `xfit-validate-coach-plan.py` 通过单测验证全部顺序/防撕裂/推拉缓冲/协同孤立/交替块相邻/单部位 ≥ 2 动作/综合课主力复合门禁，CLI `--require-sequence` 拦截缺字段计划且历史 R3 精确回归不破 | P0 | UNIT (PYTHON) | `scripts/tests` 与 `tests/` 全绿，CLI 兼容与严格退出码均符合预期 |
| AC-04 | App 源码、运行偏好 `TP-20261126-11`、本周日程与手机记录均未修改 | P0 | STATIC | `git status` 仅含需求、文档与脚本变更，手机写入 0 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次“综合课聚焦主力肌群 ≥ 2 动作（复合优先）＋ 2 简单腹巩固” vs 今日中午 `REQ-20261203-132016`（边界 A 仅专项课生效、周五综合维持 `胸1+背1+肩3+二头1+三头1+腹1` 旧拼盘） | `2026-12-14` 起上肢周周五配额与全周手臂取舍 | 是否正式替代中午周五旧拼盘规则并采用新配额 `胸2+背2+肩2+腹2`（全周胸6/背6/肩6[前8中8后8]/腹6、0 单动作碎片，手臂由复合推拉协同覆盖） | 用户于 `2026-12-03 21:09` 明确答复 **`确认`**，同意范围 A 及 `胸2+背2+肩2+腹2` 并正式替代中午周五旧拼盘规则 | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md` | 文本与链接人工核验 | 已完成 |
| AC-02 | `docs/training/用户训练偏好.md`、`docs/training/训练编排方法.md`、`docs/requirements/2026-12-03/132016_specialty-min-two-exercises-upper-plan1.md`、`docs/requirements/INDEX.md` | `git diff --check`、CLI 偏好解析校验、需求索引生成 | 已完成 |
| AC-03 | `scripts/xfit-validate-coach-plan.py`、`scripts/tests/test_coach_plan_validation.py` | `scripts/tests`（106/106）、`tests/`（9/9）、CLI 兼容/严格实测 | 已完成 |
| AC-04 | 仓库变更范围核查 | `git status -s` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01~04 / 静态检查与变更边界 | `git diff --check` 退出码 0，本次变更仅限需求、训练文档、脚本单测与本机 Skill，不触碰 App 代码或设备 | `git diff --check` 退出码 `0`；需求索引已刷新（190 条）；本轮仓库写入仅含 6 处修改与本需求文件（工作区中另有其他并行需求遗留的 Swift 改动，本轮未触碰）；本机 Skill 已同步且 `/Users/edward/.agents/skills/xfit-training-coach` 符号链接核实指向 `/Users/edward/.codex/skills/xfit-training-coach` | PASS | 终端 `git diff --stat` 与 `readlink` 实测（`2026-12-03 21:18`） | 手机写入 0 |
| AC-02~03 / Python 单元与 CLI 校验 | `scripts/tests`、`tests/` 全绿；历史 R3 精确回归通过；旧计划兼容 `EXIT=0`、`--require-sequence` 严格 `EXIT=1` | `scripts/tests` **106/106 OK**（新增 9 项课内顺序/防撕裂/推拉缓冲/综合主力测试全过）；`tests/` **9/9 OK**；CLI 对 `2026-11-17-18-r4-volume32/review.json` 兼容模式 `PASS_STRUCTURE_ONLY (exit 0)`、`--require-sequence` 严格模式 `FAIL (exit 1)` | PASS | 终端测试输出（`2026-12-03 21:16`） | 验证既有 `<!-- xfit-coach-session-constraints -->` 解析与历史 R3 精确兼容均未破坏 |
| AC-__ / App 构建、真机覆盖安装与真人验收 | 本轮按范围 A 不改 App 代码、不写手机 | 未执行（手机写入 0） | NOT_RUN | — | 下个上肢周（`2026-12-14` 起）排课后按真实训练表现与体感复核 |

## 已执行动作

- `2026-12-03 21:09`：使用 `scripts/xfit-new-requirement.sh` 建立正式需求档案 `REQ-20261203-210936`。
- `2026-12-03 21:11–21:16`：更新 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`、`docs/training/用户训练偏好.md`、`docs/training/训练编排方法.md`、`docs/requirements/2026-12-03/132016_specialty-min-two-exercises-upper-plan1.md`、`scripts/xfit-validate-coach-plan.py` 与 `scripts/tests/test_coach_plan_validation.py`。
- `2026-12-03 21:16–21:18`：执行 `scripts/tests`（106/106 OK）、`tests/`（9/9 OK）、CLI 兼容/严格校验、需求索引刷新与 `git diff --check` / `git status` 核查。

## 结果与遗留项

- **当前结论**：**`本地已验证`**（AC-01~AC-04 全 PASS；未改 App 代码与运行偏好 `TP-20261126-11`，未写入手机）。
- **后续检查点**：在 `2026-12-14` 下次上肢周排课时首次应用新规则与 `--require-sequence` 校验，并在实练后复核 `胸2→背2→肩2→腹2` 的推拉衔接体感、实际用时与手臂恢复表现。

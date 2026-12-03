# 需求：训练教练Skill体系化升级与整周脚本门禁

- 需求 ID：`REQ-20261203-212954`
- 创建时间：`2026-12-03 21:29:54 +0800`
- 最后更新：`2026-12-03 21:39:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 21:29:14 +0800`
- 用户确认摘要：`用户于2026-12-03 21:29确认需求单并明确选择C-01选项2（保留14/12/10/8原默认组型，等12/06周期复盘再议），落地其余5项体系化升级：4KB内当前生效速查卡与active-constraints.json、只读基线导出脚本、两阶段排课确认门、自由重量稳定梯度与跨日隐形负荷/Deload判据、以及xfit-validate-coach-plan.py整周与稳定梯度门禁，不改App代码、TP-20261126-11或历史记录。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261203-210936`（[210936_coach-sequence-composite-rules.md](./210936_coach-sequence-composite-rules.md)，本需求承接其单课顺序与综合课主力肌群规则，进一步补齐速查快照、只读基线脚本、两阶段确认门、稳定梯度、跨日隐形负荷与整周门禁）
  - `REQ-20261030-151014`（[151014_coach-alternating-pyramid-drop.md](../2026-10-30/151014_coach-alternating-pyramid-drop.md)，用户于 C-01 明确选择选项 2，**保留**其常规 `14/12/10/8` 默认组型不变，未被替代）
- 目标版本/阶段：本机 `xfit-training-coach` skill、项目训练精简真源快照/偏好/方法与 Python 只读提取/校验脚本；不修改 App Swift 代码、运行偏好 `TP-20261126-11` 或历史/本周已完成记录，手机写入 0。

## 用户原始需求

> - `类似这样的skill编排上还有什么需要优化的地方呢`
> - `都是很好的建议，都值得做`
> - `c-01采用选项2`

## 目标

1. 新增永远控制在 ≤ 4 KB 的 [当前生效编排速查卡.md](../../training/当前生效编排速查卡.md) 与机器可读 [active-constraints.json](../../training/active-constraints.json)，保留既有长日志只追加审计链不动，避免 239 KB 历史文档导致截断或串味。
2. 新增只读基线导出脚本 [xfit-export-active-baselines.py](../../../scripts/xfit-export-active-baselines.py)（复用 `scripts/xfit-read-workout-notes.py` 的 SQLite 只读与 JSON 备份加载器）及单元测试 [test_active_baselines_export.py](../../../scripts/tests/test_active_baselines_export.py)，按动作 UUID 快速导出最近可比已完成工作组、侧别与日期。
3. 更新本机 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`（`/Users/edward/.agents/skills/xfit-training-coach` 符号链接指向同文件）：改为先读速查卡/JSON 并运行备注与基线双只读脚本；固化「阶段 1：1 屏骨架确认 → 阶段 2：逐组详表与强校验」两阶段排课门；补齐自由重量轴向主项稳定梯度、高握力策略、跨日隐形负荷核对与主动 Deload 提案触发判据。
4. 在 [用户训练偏好.md](../../training/用户训练偏好.md) 追加 `COACH-SYSTEM-UPGRADE-20261203-01`、在 [训练编排方法.md](../../training/训练编排方法.md) 追加 `MANUAL-METHOD-20261203-22`（保留 `ALTERNATING-PREF-20261030-01` `14/12/10/8` 默认组型不变）。
5. 增强 [xfit-validate-coach-plan.py](../../../scripts/xfit-validate-coach-plan.py) 及单元测试 [test_coach_plan_validation.py](../../../scripts/tests/test_coach_plan_validation.py)：新增同部位同方向自由重量轴向主项前置（`stabilityDemand`）、单课胸部夹胸 ≤ 1 与 `--require-week` 整周门禁（指定肌群跨日零重复、周不同腹部 ≥ 4 及例外放行、跨日脊柱轴向与提踵-跳绳 ≥ 48h 错峰、肩前/中/后三束平衡与推拉比汇总），并保持历史 R3 精确兼容。

## 非目标与边界

- 按 C-01 选项 2 不替代 `ALTERNATING-PREF-20261030-01` 的 `14/12/10/8` 默认组型。
- 不修改 App Swift 代码、自动周教练算法或 App 运行偏好（保持 `TP-20261126-11`）。
- 不删除既有历史文档原文，不改写本周 `11/30–12/06` 日程或已完成记录，手机写入 0。

## 当前事实

- 原四份训练核心文档合计约 239 KB（`用户训练偏好.md` 81.3 KB、`训练编排方法.md` 91.5 KB），超过单次读取截断线；通过本轮新增 3.97 KB 速查卡与 JSON 真源解决日常排课入口膨胀问题。
- 本地最新手机只读快照路径 `artifacts/simulator-real-data/20261203-184040/phone-source/phone-application-support/default.store` 实测可读，最新已完成训练日 `2026-12-03`，共 188 个动作有已完成工作组（42 天窗口内 70 个，超窗回退 118 个）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `当前生效编排速查卡.md` ≤ 4 KB，`active-constraints.json` 可解析；偏好/方法追加记录 C-01 选项 2（保留 `14/12/10/8`）；本机 `SKILL.md` 更新速查卡入口、两阶段确认门、稳定梯度、跨日隐形负荷与 Deload 判据 | P0 | STATIC / PYTHON | 速查卡 `3971` 字节 ≤ 4096，JSON 解析成功，`git diff --check` 退出码 0 |
| AC-02 | `scripts/xfit-export-active-baselines.py` 支持 `--store` / `--backup` / `--latest-local-snapshot`、`--format markdown\|json`、UUID 过滤，只读不写源库并通过双源单测与真实快照实测 | P0 | UNIT / CLI (PYTHON) | `test_active_baselines_export.py` 2/2 PASS，真实只读快照返回 `188` 动作基线且退出码 0 |
| AC-03 | `scripts/xfit-validate-coach-plan.py` 覆盖稳定梯度、夹胸 ≤ 1 与 `--require-week` 整周门禁及正反例单测，历史 R3 精确回归不破 | P0 | UNIT / CLI (PYTHON) | `scripts/tests` 111/111 OK，`tests/` 9/9 OK；旧计划兼容 `exit 0`、`--require-sequence --require-week` 严格 `exit 1` |
| AC-04 | 本轮未触碰 App 代码、运行偏好 `TP-20261126-11`、本周日程或手机设备 | P0 | STATIC | 本轮改动仅限需求、训练文档、本机 Skill 与 Python 脚本/单测，手机写入 0 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 建议的「动作角色分层组型」 vs `ALTERNATING-PREF-20261030-01`（常规动作统一 `14/12/10/8` 默认） | 人工默认组型是否替代旧规则 | 选选项 1（一并切换为复合 `12/10/8/8` + 孤立 `15/14/12/12`）还是选项 2（保留 `14/12/10/8` 不变，先落其余 5 项） | 用户于 `2026-12-03 21:29` 明确选择 **选项 2**（保留 `14/12/10/8`，待 `12/06` 复盘再议） | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/training/当前生效编排速查卡.md`、`docs/training/active-constraints.json`、`docs/training/用户训练偏好.md`、`docs/training/训练编排方法.md`、`/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`、`docs/requirements/INDEX.md` | `wc -c`、JSON 解析、`git diff --check`、需求索引生成 | 已完成 |
| AC-02 | `scripts/xfit-export-active-baselines.py`、`scripts/tests/test_active_baselines_export.py` | SQLite/JSON 双源单测 + 本地最新只读快照实测 | 已完成 |
| AC-03 | `scripts/xfit-validate-coach-plan.py`、`scripts/tests/test_coach_plan_validation.py` | `scripts/tests`（111/111）、`tests/`（9/9）、CLI 兼容/严格实测 | 已完成 |
| AC-04 | 变更范围核查 | `git diff --check` / 文件清单复核 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 速查卡体积与 JSON 合法性 | 速查卡 ≤ 4096 字节，`active-constraints.json` 可解析，`git diff --check` 通过 | 速查卡实测 `3971` 字节；`active-constraints.json` 解析通过（`COACH-ACTIVE-SNAPSHOT-20261203-01`）；`git diff --check` 退出码 `0` | PASS | 终端实测（`2026-12-03 21:37–21:39`） | 本机 Skill 与 symlink 同步核实 |
| AC-02 / 只读基线脚本单测与实测 | 合成 SQLite/JSON 备份双源单测通过且不改源文件；真实快照导出成功 | `test_active_baselines_export.py` **2/2 PASS**（含字节不变校验）；`--latest-local-snapshot` 成功导出 `2026-12-03` 最新基线（188 动作：窗内 70、超窗 118） | PASS | 终端输出（`2026-12-03 21:33 & 21:37`） | 只读 URI `?mode=ro` + `PRAGMA quick_check` |
| AC-03 / 校验脚本与全量 Python 回归 | `scripts/tests`、`tests/` 全绿；历史 R3 精确兼容；CLI 兼容 `exit 0`、严格 `exit 1` | `scripts/tests` **111/111 OK**、`tests/` **9/9 OK**；CLI 对 `2026-11-17-18-r4-volume32/review.json` 兼容模式 `exit 0`、`--require-sequence --require-week` `exit 1` | PASS | 终端输出（`2026-12-03 21:38`） | 覆盖稳定梯度、夹胸上限、跨日零重复、周核心、轴向/跳绳错峰与三束平衡 |
| AC-04 / App 与设备边界 | 本轮不改 App 代码、`TP-20261126-11` 或手机设备 | 手机写入 `0`；本轮仅修改需求、训练文档、本机 Skill 与 Python 脚本/单测 | PASS | 变更文件核查（`2026-12-03 21:39`） | 工作区另含其他并行需求未提交的 Swift 改动，本轮未触碰 |
| AC-__ / 真机与下一周期实练复核 | 本轮不涉及真机安装与写入 | 未执行（`NOT_RUN`） | NOT_RUN | — | 将在 `2026-12-06` 周期复盘与 `2026-12-14` 上肢周排课中首次走两阶段确认门与整周校验 |

## 已执行动作

- `2026-12-03 21:29`：建档 `REQ-20261203-212954`。
- `2026-12-03 21:30–21:37`：新建 `docs/training/当前生效编排速查卡.md`、`docs/training/active-constraints.json`、`scripts/xfit-export-active-baselines.py` 与 `scripts/tests/test_active_baselines_export.py`；升级 `scripts/xfit-validate-coach-plan.py`、`scripts/tests/test_coach_plan_validation.py`、`/Users/edward/.codex/skills/xfit-training-coach/SKILL.md`、`docs/training/用户训练偏好.md` 与 `docs/training/训练编排方法.md`。
- `2026-12-03 21:37–21:39`：运行全量 `scripts/tests`（111/111 OK）、`tests/`（9/9 OK）、CLI 兼容/严格实测、真实快照基线只读实测、需求索引刷新与 `git diff --check`。

## 结果与遗留项

- **当前结论**：**`本地已验证`**（AC-01~AC-04 全 PASS；手机写入 0）。
- **遗留检查点**：`2026-12-06` 周期复盘时同步复核 C-01（是否把常规组型由统一 `14/12/10/8` 调整为复合/孤立分层），并首次按新两阶段确认门与 `--require-sequence --require-week` 编排下一周期。

# 需求：xfit-training-coach渐进式架构重构、聚合缓存与全阶段硬校验

- 需求 ID：`REQ-20261203-220409`
- 创建时间：`2026-12-03 22:04:09 +0800`
- 最后更新：`2026-12-03 22:14:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 22:03:53 +0800`
- 用户确认摘要：`用户于2026-12-03 22:03明确确认包1+包2合并需求单：重构xfit-training-coach为<=5KB精简SKILL.md+4份references/+evals与更新openai.yaml，增强基线过滤并新增带指纹缓存的xfit-coach-context.py聚合脚本，在xfit-validate-coach-plan.py新增--stage skeleton、--check-catalog与备注调重真落实校验，并补齐单测与实测，不改训练规则、App代码、TP-20261126-11或手机记录。`
- 状态：`本地已验证`
- 关联需求：
  - `REQ-20261203-212954`（[212954_coach-system-upgrade-week-gates.md](./212954_coach-system-upgrade-week-gates.md)，本需求在其上完成包 1 渐进式 Skill 重构与缓存聚合、包 2 骨架前置校验、目录/配图与备注落地校验及触发评测集）
- 目标版本/阶段：本机 `xfit-training-coach` Skill 目录、项目精简真源文档与 Python 只读/校验脚本；不改动既有训练规则、组型默认（`14/12/10/8`）、App Swift 代码、`TP-20261126-11` 或手机记录，手机写入 0。

## 用户原始需求

> - `好的，还有什么别的优化建议呢，请综合分析找出问题与细节优化，重点是skill的框架逻辑内容流程，还有使用上的技术比如命中准确率，执行效率，缓存优化等环节`
> - `两个一起做`
> - 最终答复：`确认`

## 目标

1. **包 1A（Skill 渐进式瘦身与精准触发）**：将 `/Users/edward/.codex/skills/xfit-training-coach/SKILL.md` 由 `30,601` 字节瘦身至 ≤ 5,120 字节（保留 4 路任务路由、去重红线、两阶段断点管道与命令模板）；重写正反触发 frontmatter `description` 与 `agents/openai.yaml`；将细则无损拆入 4 份按需只读 `references/`（`sequencing-and-loads.md`、`post-workout-review.md`、`travel-and-cardio.md`、`device-sync-and-archive.md`），保持 Antigravity / Codex / Claude Code 三端同步生效。
2. **包 1B（聚合只读上下文 ＋ 指纹缓存）**：给 [xfit-export-active-baselines.py](../../../scripts/xfit-export-active-baselines.py) 增加 `--within-window-only` 与 `--muscle-group` 过滤；新建 [xfit-coach-context.py](../../../scripts/xfit-coach-context.py)（1 次只读解库替代 5 次读取，输出 ≤ 6 KB 简报，按源库/`-wal`/约束/已消费备注指纹缓存至 `outputs/cache/coach-context/` 且忽略易变 `-shm`），并补齐单测 [test_coach_context.py](../../../scripts/tests/test_coach_context.py) 及 `.gitignore` 忽略 `outputs/cache/`。
3. **包 2A（全阶段硬校验）**：在 [xfit-validate-coach-plan.py](../../../scripts/xfit-validate-coach-plan.py) 新增 `--stage skeleton`（阶段 1 骨架前置结构与整周校验）、`--check-catalog`（对照 `FitnessApp/Resources/ExerciseArtworkCatalog.json` 校验 UUID 与 `namedImage`/`legacyTile` 双类离线配图）以及 `--baselines-context` 备注加减重真落实校验（未调整首组且无 `overrideReason` 时拦截），补齐单测并保持历史 R3 精确兼容。
4. **包 2B（触发评测与结构护栏）**：在 Skill 目录新增 20 条正反例 `evals/trigger-eval-cases.json`，在仓库新增 [test_coach_skill_structure.py](../../../scripts/tests/test_coach_skill_structure.py) 守护体积、断链与评测集完整性，并同步更新 [当前生效编排速查卡.md](../../training/当前生效编排速查卡.md)、[active-constraints.json](../../training/active-constraints.json) 与 [训练编排方法.md](../../training/训练编排方法.md)（`MANUAL-METHOD-20261203-23`）。

## 非目标与边界

- 不修改任何已确认的训练规则、周期目标、配额或 `14/12/10/8` 默认组型。
- 不修改 App Swift 源码、运行偏好 `TP-20261126-11` 或 `ExerciseArtworkCatalog.json`，不读写手机（手机写入 0）。
- 缓存仅落盘本地 `outputs/cache/coach-context/`，绝不修改只读快照 `default.store` 或备份 JSON。

## 当前事实

- 重构前 `SKILL.md` 为 `30,601` 字节（14 节，约 7,250 tokens），`xfit-export-active-baselines.py` 全量输出 `32,110 B` Markdown / `784,144 B` JSON；启动一次排课需 5 次工具读取。
- 重构后在 `2026-12-03` 真实手机只读快照上实测：主 `SKILL.md` **`4,873` 字节**（-84.1%），速查卡 **`3,990` 字节**（≤ 4 KB），聚合简报 **`5,764` 字节**（≤ 6 KB，相比旧备注+基线 `36.4 KB` 缩减 84.2%）；进程内冷跑 `77.81 ms` → 命中缓存 **`1.44 ms`**（54×），CLI 命中 **`31.5–37.6 ms`**。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 主 `SKILL.md` ≤ 5,120 B，含正反触发 `description`、4 路路由、断点管道与 4 份有效 `references/`；`openai.yaml` 同步；三端 symlink 一致 | P0 | STATIC / UNIT (PYTHON) | `4,873 B <= 5,120 B`，`test_coach_skill_structure.py` PASS |
| AC-02 | `xfit-export-active-baselines.py` 支持 `--within-window-only`/`--muscle-group`；`xfit-coach-context.py` 输出 ≤ 6 KB、支持指纹缓存且 `-shm` 不清缓存、`-wal` 变化自动失效、不改源库 | P0 | UNIT / CLI (PYTHON) | `test_coach_context.py` 与 `test_active_baselines_export.py` 全绿；真实快照实测 `5,764 B`、命中 `1.44 ms`（进程内）/`31.5 ms`（CLI） |
| AC-03 | `xfit-validate-coach-plan.py` 支持 `--stage skeleton`、`--check-catalog`（兼容 `namedImage` 与 `legacyTile`）及备注调重真落实校验；历史 R3 精确兼容 | P0 | UNIT / CLI (PYTHON) | `scripts/tests` 118/118 OK，`tests/` 9/9 OK；真实历史 R4 `--check-catalog` 返回 `exit 0` |
| AC-04 | 新增 20 条 `evals/trigger-eval-cases.json`，速查卡 ≤ 4,096 B，方法文档与需求索引同步更新 | P0 | STATIC / UNIT (PYTHON) | 速查卡 `3,990 B <= 4,096 B`，`git diff --check` 退出码 0 |
| AC-05 | 未修改 App Swift 源码、`TP-20261126-11`、`ExerciseArtworkCatalog.json` 或手机设备 | P0 | STATIC | 本轮未触碰 App 代码与资源，手机写入 0 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| - | 未发现冲突 | 全量旧规则无损拆入 `references/`，历史校验完全向后兼容 | 确认包 1 ＋ 包 2 合并实施 | 用户于 `2026-12-03 22:03` 明确答复 `确认` | 已决定并实施 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `~/.codex/skills/xfit-training-coach/SKILL.md`、`references/*.md`、`agents/openai.yaml` | `scripts/tests/test_coach_skill_structure.py`、三端目录核查 | 已完成 |
| AC-02 | `scripts/xfit-export-active-baselines.py`、`scripts/xfit-coach-context.py`、`.gitignore` | `scripts/tests/test_active_baselines_export.py`、`scripts/tests/test_coach_context.py`、真实快照冷/热实测 | 已完成 |
| AC-03 | `scripts/xfit-validate-coach-plan.py` | `scripts/tests/test_coach_plan_validation.py`、真实历史 R4 兼容与 `--check-catalog` CLI 实测 | 已完成 |
| AC-04 | `~/.codex/skills/xfit-training-coach/evals/trigger-eval-cases.json`、`docs/training/当前生效编排速查卡.md`、`docs/training/active-constraints.json`、`docs/training/训练编排方法.md`、`docs/requirements/INDEX.md` | `test_coach_skill_structure.py`、`git diff --check`、索引生成 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / Skill 渐进式结构与体积 | 主 `SKILL.md` ≤ 5,120 B，4 份参考无断链，三端同步 | 主 `SKILL.md` **`4,873 B`**（较原 `30,601 B` 降 84.1%）；4 份参考与 20 条 eval 通过自动校验；`.agents`/`.claude` symlink 实测一致 | PASS | `wc -c`、`ls -la`、`test_coach_skill_structure.py`（`2026-12-03 22:13`） | — |
| AC-02 / 聚合上下文与缓存基准 | 简报 ≤ 6,144 B，冷热缓存命中正确，WAL 失效且 `-shm` 不清缓存 | 实测真实 `12/03` 快照输出 **`5,764 B`**（52 行）；进程内冷跑 `77.81 ms` → 命中 **`1.44 ms`**，CLI 命中 **`31.5–37.6 ms`**；双单测 4/4 PASS | PASS | 终端实测与单测（`2026-12-03 22:09 & 22:13`） | 实测发现并修复了 WAL `-shm` 易变索引触碰清缓存问题 |
| AC-03 / 校验脚本全量回归与真实目录 | `scripts/tests`、`tests/` 全绿；真实 `ExerciseArtworkCatalog.json` 兼容 `namedImage` 与 `legacyTile` | `scripts/tests` **118/118 OK**、`tests/` **9/9 OK**；历史 R4 `review.json` 兼容 `exit 0`、`--check-catalog` `exit 0`（16 个动作全过含 `legacyTile`） | PASS | 终端测试输出（`2026-12-03 22:13`） | 实测发现并补齐了 `legacyTile` 配图校验分支 |
| AC-04~05 / 文档体积、静态检查与边界 | 速查卡 ≤ 4,096 B，`git diff --check` 通过，未改 App 源码或设备 | 速查卡 **`3,990 B`**；`git diff --check` 退出码 `0`；需求索引刷新完成；未触碰 App Swift 与手机，手机写入 `0` | PASS | 终端实测（`2026-12-03 22:14`） | — |
| AC-__ / 实练与真实多轮对话命中验证 | 本轮不涉及真机安装与写入 | 未执行（`NOT_RUN`） | NOT_RUN | — | 将在 `2026-12-06` 周期复盘与 `2026-12-14` 下个上肢周首次实战检验 |

## 已执行动作

- `2026-12-03 22:04`：建档 `REQ-20261203-220409`。
- `2026-12-03 22:05–22:12`：完成 Skill 渐进式拆分（`SKILL.md` + 4 份 `references/` + `openai.yaml` + 20 条 `evals/`）、增强基线过滤、新建缓存聚合脚本 `scripts/xfit-coach-context.py`、增强 `scripts/xfit-validate-coach-plan.py`（`--stage skeleton`、`--check-catalog`、备注调重真落实校验）、新增 `test_coach_context.py` 与 `test_coach_skill_structure.py`、更新速查卡/约束/方法文档与 `.gitignore`。
- `2026-12-03 22:09–22:14`：在真实 `12/03` 快照和真实 `ExerciseArtworkCatalog.json` 上实测并顺手修复了 WAL `-shm` 误清缓存、速查卡超 4 KB 及 `legacyTile` 配图识别 3 个细节，随后跑通 `scripts/tests`（118/118 OK）、`tests/`（9/9 OK）、索引刷新与 `git diff --check`。

## 结果与遗留项

- **当前结论**：**`本地已验证`**（AC-01~AC-05 全 PASS；手机写入 0）。
- **下次验证点**：`2026-12-06` 周期复盘与 `2026-12-14` 上肢周首次完整走 `xfit-coach-context.py` → `skeleton.json`（`--stage skeleton`）→ `review.json`（全门禁校验）管道。

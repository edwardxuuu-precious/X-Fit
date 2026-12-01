# 需求：训练备注直达AI教练与排课联动

- 需求 ID：`REQ-20261201-165511`
- 创建时间：`2026-12-01 16:55:11 +0800`
- 最后更新：`2026-12-01 19:48:00 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-01 16:54:22 +0800`
- 用户确认摘要：`用户确认 C-01 本人手写备注优先（无安全冲突时覆盖默认双进阶与维持期不加重并显式标明来源，确认后写入）、C-02 默认按原步长整组顺移并在顶组超稳妥边界或缺档位时标明条件守重、C-03 仅落地能力与跨端 skill 软链接（不改本周已保存 12/04 计划）。`
- 状态：`本地已验证`
- 关联需求：[训练中动作备注键盘避让](../2026-11-23/115024_active-workout-note-keyboard.md)、[常规训练隐藏余力与目标周期教练](../2026-11-23/115626_pr-only-rir-goal-coaching.md)、[渐强App全量瘦身](../2026-11-30/071816_app-full-slimming.md)（`C-01` 正式废弃 App 内置周教练，外部训练教练 skill 承担全部复盘与编排）
- 目标版本/阶段：本地工具链、训练教练 Skill 与项目训练文档（不改 App 代码、不涉及真机安装）

## 用户原始需求

> ai要能看到这个备注，skill里面要加这个环节，根据这个要调整对应事项，例如这个动作下周就可以从27.5开始

附带截图指向「胸部专项＋三头＋核心」中已完成动作的动作备注框，内容为 `下次起始量可以加 2.5kg`。

## 目标

1. 新增只读备注与实际提取脚本 `scripts/xfit-read-workout-notes.py`，同时支持从手机只读 `default.store` 与 `DataExportService` JSON 备份读取 `SessionExercise.performanceNotes` 与 `WorkoutSession.notes`，自动分离用户手写备注与系统导入/更正文本，附带同场次已完成工作组与动作感受，并按动作最近完成记录及已消费列表区分 `pending_for_next_plan`（待消费）与历史参考，防止跨周重复叠加。
2. 扩展 `scripts/xfit-validate-coach-plan.py`，在提供 `--notes-context` 或 `noteResponses` 时校验候选计划是否逐条响应了相关待处理备注（校验 `noteKey`、原文一致、`disposition` 与处置摘要），漏响应或原文不符时返回 `FAIL`，同时保持旧版不含备注参数时的完全向后兼容。
3. 升级 `~/.codex/skills/xfit-training-coach/SKILL.md`，新增独立的「读取并响应训练备注」环节并贯通事实定位、编排复盘、负重规划与训练后调整四处流程，落实 `C-01` 与 `C-02` 已确认规则，控制整份 `SKILL.md` 在 24 KB 以内并通过 `quick_validate.py`。
4. 建立跨端 skill 软链接（全局 `~/.agents/skills/xfit-training-coach` 与 `~/.claude/skills/xfit-training-coach` 指向 `~/.codex/skills/xfit-training-coach`，避免在 Git 仓库内引入本机绝对路径软链接），使 Codex、Antigravity 与 Claude 共用唯一真源。
5. 追加更新项目训练真源文档：`docs/training/用户训练偏好.md`（追加 `NOTE-PRIORITY-PREF-20261201-01`）、`docs/training/训练编排方法.md`（追加 `MANUAL-METHOD-20261201-18` 与备注联动规则）、`docs/training/训练档案工作流.md`（更新标准读取工具与入口说明）及 `docs/training/力量表现档案.md`（追加 2026-11-30 胸部专项实际基线与两条动作备注只读证据）。

## 非目标与边界

- 不修改 iOS App Swift 源码、不改动 25 张 SwiftData 表结构、不执行真机构建或覆盖安装。
- 不修改手机数据库中的历史记录、旧备注或旧计划快照。
- 不修改已保存的 `2026-12-04`（周五）上肢综合计划（按 `C-03` 决定，下周及后续复盘排课自动生效）。
- 不触碰工作区中 `REQ-20261201-131338` 等并行需求的未提交文件；不自动执行 `git commit`、`git tag` 或 Notion 同步。

## 当前事实

- App 已完整持久化与导出动作备注及整课备注：`ActiveWorkoutView.swift` 写入 `SessionExercise.performanceNotes`（`ZSESSIONEXERCISE.ZPERFORMANCENOTES`），`DataExportService.swift` 的 JSON 备份和 CSV 导出均包含 `performanceNotes` 与 `session.notes`。
- 2026-12-01 11:42 手机只读快照（`artifacts/simulator-real-data/20261201-114203/phone-source/phone-application-support/default.store`）实测：
  - `2026-11-30`「胸部专项＋三头＋核心 · 32组」（`2FE644A9-B15A-45E4-8233-06211EDACF3C`）已完成：
    - `#1 Smith Bench Press`（`8C2B39A3-8F47-413E-BC5F-93EC3CB313DA`，`seID=C0522E97-3AE6-4F9E-8811-339C60708BF0`）：每侧片重 `25×14 / 30×12 / 35×10 / 40×8`，`feeling=good`，`ZPERFORMANCENOTES = "下次起始量可以加2.5kg"`。
    - `#2 史密斯上斜卧推`（`E914D0E3-85B1-405B-842B-17C8113C9CA3`，`seID=170411C5-DC4D-444E-A552-77EADE07AC3C`）：实际 `20×12 / 22.5×12 / 25×12 / 27.5×12`，`feeling=good`，`ZPERFORMANCENOTES = "基准可+2.5"`。
  - `2026-11-23`「下肢前链＋核心」：`#7 弹力带抗旋转推` `ZPERFORMANCENOTES = "黑色 应该是10kg\n"`（11/30 已在 `band=10` 完成新场次）。
  - 库中 `ZPERFORMANCENOTES` 共 153 条非空记录，混有大量历史 Notes 导入与动作更正的系统说明文本，以及多条用户实写的调重、要领、上限和不适备注。
- 现有 `scripts/` 缺少标准只读备注提取脚本，`xfit-validate-coach-plan.py` 缺少备注闭环校验；`xfit-training-coach` 仅位于 `~/.codex/skills/xfit-training-coach/`，尚未注册到 Antigravity 发现路径。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `scripts/xfit-read-workout-notes.py` 可从真实手机 SQLite 快照与 JSON 备份准确提取 `performanceNotes` 与 `session.notes`，过滤系统导入/更正文本，输出关联工作组并按最新完成记录与消费记录区分待处理状态 | P0 | UNIT / REAL-SNAPSHOT | 对 12/01 真机快照实测命中 11/30 两条加量备注（`Smith Bench Press`、`史密斯上斜卧推`）且不丢用户混写备注；新增单测覆盖 SQLite、JSON（含位模式日期编码）、系统备注过滤、进行中备注分离与二次消费幂等 |
| AC-02 | `scripts/xfit-validate-coach-plan.py` 校验待处理备注闭环且保持旧计划兼容 | P0 | UNIT | 漏响应待处理备注、重复 `noteKey` 或原文不符时返回 `FAIL`，完整回应后返回通过；不传备注上下文时旧测试 `test_old_plan_without_blocks_keeps_the_entire_previous_result` 保持完全通过 |
| AC-03 | `~/.codex/skills/xfit-training-coach/SKILL.md` 新增独立备注读取、分类、顺移调重、防重复消费与对照表输出环节，体积保持 24 KB 以内并通过结构校验 | P0 | STATIC / SKILL-VALIDATE | `quick_validate.py` 输出 `Skill is valid`，文件小于 24,000 字节，四处主流程段落衔接一致且不写死个人公斤数 |
| AC-04 | 项目真源文档追加 `NOTE-PRIORITY-PREF-20261201-01`、`MANUAL-METHOD-20261201-18`、工作流读取入口与 11/30 力量档案证据，且跨端 skill 软链接有效指向唯一真源 | P1 | DOC-AUDIT / STATIC | 历史快照和旧规则保留，新增规则与 11/30 证据可溯源；`~/.agents/skills/xfit-training-coach` 与 `~/.claude/skills/xfit-training-coach` 均解析到 `~/.codex/skills/xfit-training-coach` |
| AC-05 | 本地静态检查与 Python 测试全绿，且 App 源码、主预览模拟器与真机零写入 | P0 | STATIC / PYTHON | `git diff --check` 退出码 0，`python3 -m unittest discover -s scripts/tests -v` 0 失败，App 源码与设备未修改 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 用户手写动作备注中的下次加重/调整意图 vs 既有“连续两次全组达上限才加重”与减脂期维持规则 | 下一版排课重量、组次与调整优先级 | AI 应以本人明确备注覆盖默认双进阶/维持规则，还是仅作备选提示 | 本人手写备注优先：无疼痛或安全冲突时，AI 直接按备注调整下次处方（覆盖默认双进阶与维持期不加重规则），在提案对照表里标明来源并仍经本人确认后写入 App | 已决定 |
| C-02 | 备注写“起始量+2.5kg / 基准可+2.5”对后续组重量的推导口径 | 金字塔后续各组与顶组重量 | 默认按原步长整组顺移，还是仅抬首组封顶顶组 | 默认按原步长整组顺移（如 25/30/35/40 顺移为 27.5/32.5/37.5/42.5），顶组若超稳妥边界或缺器械档位则标注邻近档/条件守重并在提案里显式写明 | 已决定 |
| C-03 | 本轮交付边界（是否修订本周未开始的 12/04 计划）与跨端 skill 共享 | 12/04 日程与 Antigravity / Codex skill 发现 | 是否只落地能力并建立跨端软链接，还是顺带出 12/04 修订候选 | 只做能力落地并建立跨端 skill 软链接（Antigravity + Codex 共用），不改本周已保存的 12/04 计划，下周及后续复盘排课自动生效 | 已决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `scripts/xfit-read-workout-notes.py` | `scripts/tests/test_workout_notes_reader.py`（3 项）+ 12/01 真机快照实跑 | 已验证 |
| AC-02 | `scripts/xfit-validate-coach-plan.py` | `scripts/tests/test_coach_plan_validation.py`（8 项，含新增备注闭环与旧计划兼容）+ 11/30 真实计划端到端联调 | 已验证 |
| AC-03 | `~/.codex/skills/xfit-training-coach/SKILL.md` | `quick_validate.py`（`Skill is valid!`）+ 字节数复核（`23,433` 字节 < 24 KB） | 已验证 |
| AC-04 | `docs/training/用户训练偏好.md`、`训练编排方法.md`、`训练档案工作流.md`、`力量表现档案.md`、`~/.agents/skills/xfit-training-coach`、`~/.claude/skills/xfit-training-coach` | 软链接 `os.path.realpath` 解析与文档复核 | 已验证 |
| AC-05 | 全部目标文件 | `git diff --check` + `python3 -m unittest discover -s scripts/tests -v`（84/84 通过） | 已验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 单元测试与真机快照实跑 | 提取准确、过滤系统说明、幂等不叠加 | 对 12/01 真机快照实测命中 12 条待处理本人备注（含 11/30 `Smith Bench Press` `下次起始量可以加2.5kg`、`史密斯上斜卧推` `基准可+2.5` 与 9/18 `绳索髋后拉` 手疼备注），自动归类 11/23 弹力带备注为历史参考并过滤 98 条系统导入说明；新增 3 项行为单测全绿 | PASS | `scripts/xfit-read-workout-notes.py --latest-local-snapshot --format markdown`、`scripts/tests/test_workout_notes_reader.py` | 只读打开并校验 `PRAGMA quick_check=ok` |
| AC-02 / 校验脚本单测与端到端联调 | 漏响应失败、完整响应通过、旧计划兼容 | 8 项单测全通过（旧计划兼容用例保持通过）；真实 11/30 `review.json` + 12/01 快照备注联调：无 `noteResponses` 返回 `rc=1 / FAIL` 并精确列出两条 11/30 缺失 `noteKey`，补齐 `noteResponses` 后返回 `rc=0 / PASS_STRUCTURE_ONLY`（`noteAudit.status=PASS`） | PASS | `scripts/tests/test_coach_plan_validation.py`、实跑端到端联调日志 | 同步校验原文一致与防重复 |
| AC-03 / Skill 结构校验 | `Skill is valid` 且 < 24 KB | `quick_validate.py` 经原路径与 `~/.agents/skills/xfit-training-coach` 均输出 `Skill is valid!`，正文 138 行、`23,433` 字节 | PASS | `~/.codex/skills/xfit-training-coach/SKILL.md` | 低于 Antigravity 24,000 字节原生截断线 |
| AC-04 / 文档与软链接核查 | 规则追加无覆盖、软链接指向唯一真源 | 4 份训练文档已追加 `NOTE-PRIORITY-PREF-20261201-01`、`MANUAL-METHOD-20261201-18` 与 `STR-20261201-14`；`~/.agents/skills/xfit-training-coach` 与 `~/.claude/skills/xfit-training-coach` 均解析至 `/Users/edward/.codex/skills/xfit-training-coach` | PASS | `os.path.realpath` 核查、`git diff --stat -- docs/training/` | 保留全部历史快照与旧版本 |
| AC-05 / 全量 Python 与静态检查 | `git diff --check` 与全量 `scripts/tests` 0 失败 | `git diff --check` 退出码 0；`python3 -m unittest discover -s scripts/tests -v` 运行 84 项全部 `OK`（0 失败、0 错误）；App Swift 源码、主预览模拟器与真机写入均为 0 | PASS | `Ran 84 tests in 73.951s — OK` | 不涉及模拟器/真机构建与安装 |

## 已执行动作

- `2026-12-01 16:47–16:53`：只读核查 App 备注持久化/导出代码、2026-12-01 11:42 真机快照、现有 `xfit-training-coach` skill 与训练真源文档，提交需求确认单并完成 `C-01`–`C-03` 确认。
- `2026-12-01 16:55`：按规范运行 `scripts/xfit-new-requirement.sh` 正式建档 `REQ-20261201-165511`。
- `2026-12-01 16:58–17:02`：实现 `scripts/xfit-read-workout-notes.py`（支持 SQLite 与 JSON 备份双源、系统说明分离、信号提示、幂等消费状态与 Markdown/JSON 输出）、扩展 `scripts/xfit-validate-coach-plan.py`（增加 `--notes-context` 与 `noteResponses` 校验）并补齐 `test_workout_notes_reader.py` 与 `test_coach_plan_validation.py`。
- `2026-12-01 17:09–17:20`：升级 `~/.codex/skills/xfit-training-coach/SKILL.md` 新增「读取并响应训练备注」环节并贯通事实定位、编排复盘、负重规划与练后调整；建立 `~/.agents/skills/xfit-training-coach` 与 `~/.claude/skills/xfit-training-coach` 软链接并完成 `quick_validate.py` 与 24 KB 体积复核。
- `2026-12-01 17:22–17:27`：追加更新 `docs/training/用户训练偏好.md`、`训练编排方法.md`、`训练档案工作流.md` 与 `力量表现档案.md`。
- `2026-12-01 17:28–17:32`：完成 12/01 真机快照提取实测、11/30 计划端到端校验闭环联调、全量 84 项 Python 单测、`git diff --check` 与软链接解析核查，全部通过。
- `2026-12-01 19:47–19:48`：按用户明确要求仅暂存本需求 9 个仓库内文件并执行本地 `git commit`（未推送远端、未打 tag、未触碰其他并行工作区文件，无需更新手机）。

## 结果与遗留项

- 当前结论：需求全部本地与真实快照验证项通过，9 个仓库内文件已按用户授权独立提交至本地 `main` 分支，状态为 **`本地已验证`**；App 源码、本周已保存 12/04 计划、主预览模拟器与真机均未修改。
- 遗留与后续观察：
  1. 真实训练排课效果将在下一次调用 `$xfit-training-coach` 复盘或排新周时，通过备注对照表自动带入 11/30 两条加量备注并在后续实练后检验；
  2. 未执行 `git push`、`git tag` 或 Notion 同步；`~/.codex/skills/xfit-training-coach/SKILL.md` 及跨端软链接位于本机用户目录，不纳入项目 Git 仓库。

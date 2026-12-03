# 需求：补录 2026-12-02 Apple Notes 肩部专项训练实际至手机与力量档案

- 需求 ID：`REQ-20261203-123946`
- 创建时间：`2026-12-03 12:39:46 +0800`
- 最后更新：`2026-12-03 12:42:40 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-03 12:37:59 +0800`（补充 `11:29`、`12:33` 逐项口径确认）
- 用户确认摘要：`用户于2026-12-03 11:29、12:33与12:37明确确认：Apple Notes「Dec 2」（p376）全部8动作32组已完成且均为正常间隔工作组（未做第9项绳索过顶臂屈伸），确认全部重量单位kg（悬垂举腿为自重次数）及各动作单双侧口径，回复「口径对，补录进手机」授权通过受控Notes入口补录进Edward_iPhone并更新力量表现档案。`
- 状态：`真机待验收`
- 关联需求：
  - `REQ-20261202-083017`（[083017_shoulder-r4-36sets-20261202.md](../2026-12-02/083017_shoulder-r4-36sets-20261202.md)，2026-12-02 原 9 动作 36 组处方，本次实做 8 动作 32 组，第 9 项绳索过顶臂屈伸确认未做）
- 目标版本/阶段：`Edward_iPhone`（Build 105）受控 Notes 实际补录、`docs/training/力量表现档案.md` 追加 `STR-20261203-15` 与主预览模拟器单向刷新；不改 App Swift 源码、不改既有日程与偏好版本。

## 用户原始需求

> - `我昨天已经训练完了，具体的训练我放在notes里面，你能找到吗`
> - `全部都完成，第九项那个没做，不适合，昨天是连肩膀，搞了个三头的训练在里面不知道啥意思`
> - `正常 4 组 -> 是这个`
> - `口径对，补录进手机`

## 目标

1. 通过 App 受控交换入口 `scripts/xfit-meal-exchange.py notes`（`ConfirmedNotesImportService`）将 Apple Notes「Dec 2」（`p376`，8 动作 32 组正常间隔工作组）以稳定来源标识 `confirmed-notes:notes-20261202-shoulder-v1:2026-12-02-dec2-notes-shoulder` 补录至 `Edward_iPhone` 的 `2026-12-02`（`Asia/Shanghai`），保留原动作 UUID（不新建动作）、保留真实重量/次数/已确认侧别、保持未知 RIR 与 `startTimeKnown=false`、不干扰既有 `12/02`、`12/03`、`12/04` 日程。
2. 执行同包重复导入幂等校验（新增 0、跳过 1），并拉取写后新鲜只读备份完成逐组独立回读与 25 表/原图 100% 守恒校验。
3. 追加 `STR-20261203-15` 至 `docs/training/力量表现档案.md`，并单向刷新主预览模拟器以对齐手机最新真实数据。

## 非目标与边界

- 不修改 App Swift 代码、不新增或覆盖 `TrainingPreferenceRevision`（保持 `TP-20261126-11`）。
- 本轮不修改 `docs/training/用户训练偏好.md` 或 `SKILL.md` 中关于「专项课每部位至少 2 动作（边界 A）」与 `12/14` 上肢周配额的冲突（待用户选定方案 1/2/3 后另行归档）。
- 不修改或关联 `12/02` 原待练 `室内单车骑行 · 30分钟`、`12/03` `椭圆机 · 30分钟`、`12/04` `上肢综合 · 32组` 或任何历史完成记录。
- 不补猜 RIR、热身性质、起止时刻或净训练时长；不绕过受控入口直改 SQLite；不执行 `git commit` / `git tag` 或装机。

## 当前事实

- 写前快照（`2026-12-03 12:38`，`/Users/edward/Library/Application Support/XFit/DeviceBackups/20261203-1238-notes-dec2/pre-import/`）：`Edward_iPhone` 已解锁（`passcodeRequired: false`），`PRAGMA quick_check=ok`，25 张带 `ZID` 业务表共 `3708` 行、9 张外部/餐食照片文件；`2026-12-02` 无已有 `WorkoutSession`，8 个动作名称在 `ZEXERCISE` 中各存在唯一活跃条目（`archived=0`）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 受控 Notes 导入首跑新增 1 场、8 动作、32 组、0 新建动作、0 日程关联；同包重跑幂等新增 0、跳过 1 | P0 | DEVICE-DATA | 两次 `receipt.json` 均为 `completed`；`apply-1` `1/8/32/0`，`repeat-apply-2` `0/0/0/skipped=1` |
| AC-02 | 写后独立只读备份回读 `D78C297E` 全部 8 动作 UUID、32 组数值/侧别/空 RIR/`startTimeKnown=false`/`trainingLocalDay=2026-12-02`，且 `xfit-read-workout-notes.py` 对 `12/02` 系统备注零误报 | P0 | DEVICE-DATA | `final-verification.json` 为 `PASS`，`notesReaderDec2PendingCount == 0` |
| AC-03 | 写前/写后 25 张业务表与 9 张原图 100% 守恒（仅 `+1 ZWORKOUTSESSION`、`+8 ZSESSIONEXERCISE`、`+32 ZSETLOG`，0 删除、0 原记录改动） | P0 | DEVICE-DATA | `3708 -> 3749 (+41)`，`assets 9/9` SHA-256 全等 |
| AC-04 | `docs/training/力量表现档案.md` 追加 `STR-20261203-15`，主预览模拟器单向刷新对齐手机最新快照 | P1 | STATIC / SIM-PREVIEW | `git diff --check` 退出码 0；模拟器刷新脚本通过 |
| AC-05 | 本人在真机确认 `2026-12-02` 肩部 8 动作 32 组记录展示准确 | P1 | DEVICE-MANUAL | 待本人实机确认 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | Notes `Dec 2` 8 动作 32 组 vs 原 R4 9 动作 36 组（含 `绳索过顶臂屈伸`） | 本次补录范围 | 第 9 项是否未做、前 8 项重/轻交替是否为正常 4 组、单位侧别口径 | 用户明确确认前 8 项 32 组全部完成且为正常 4 组、第 9 项未做、全部口径正确并授权补录进手机 | 已决定并实施 |
| C-02 | 新反馈「专项课每部位至少 2 动作（边界 A）」vs `12/14` 上肢周 8 动作配额 | 未来上肢周偏好（不在本需求修改范围） | 方案 1/2/3 取舍 | 暂未选定，严格保留原 `用户训练偏好.md` 与 `SKILL.md` 不动 | 待用户另行决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01, AC-02, AC-03 | `outputs/notes-import/20261202/`（`notes-source.json`、`confirmed-notes-20261202-shoulder-v1.json`、`packet-sha256.txt`、`exchange/{apply-1,repeat-apply-2,normal-launch.json}`、`final-verification.json`） | `scripts/xfit-meal-exchange.py notes` 双跑幂等 + 独立 SQLite 25 表守恒与逐组回读 + `xfit-read-workout-notes.py` | 已完成 |
| AC-04 | `docs/training/力量表现档案.md`（第 19 节 `STR-20261203-15`）、`docs/requirements/2026-12-03/123946_notes-20261202-shoulder-backfill.md` | `git diff --check`、`scripts/xfit-refresh-simulator-from-phone.py` | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 受控 Notes 写入与幂等重跑 | 首跑 `1/8/32/created=0`，重跑 `0/0/0/skipped=1`，正常启动成功 | 首跑 `6E706657`：`1 场 / 8 动作 / 32 组 / createdExercises=0 / linkedSchedules=0`；重跑 `08D53804`：`0 场 / 0 动作 / 0 组 / skippedSessions=1`；正常启动退出码 0 | PASS | `outputs/notes-import/20261202/exchange/{apply-1,repeat-apply-2}/result/{receipt,notes-result}.json` | SHA-256 `70b629c9b8acc3e574efb1f455f81d3afd4a1795d8745ba28c4095cac73d6c7a` |
| AC-02, AC-03 / 独立回读、备注过滤与 25 表全库守恒 | 逐组数值/侧别/空 RIR/8 动作现有 UUID 一致；`3708 -> 3749 (+41)`；原图 9/9 不变；备注误报 0 | `final-verification.json` 为 `PASS`；`D78C297E` 8 动作 32 组全核一致；25 表 `3708 -> 3749`（仅 `+1 ZWORKOUTSESSION / +8 ZSESSIONEXERCISE / +32 ZSETLOG`），0 缺失 0 原行改动；9/9 原图哈希全等；`dec2PendingNotes=0` | PASS | `outputs/notes-import/20261202/final-verification.json`、`/Users/edward/Library/Application Support/XFit/DeviceBackups/20261203-1238-notes-dec2/{pre-import,post-import}/` | 既有 `12/02–12/04` 日程与全部历史完整守恒 |
| AC-04 / 本地静态与主预览模拟器对齐 | `git diff --check` 通过；主模拟器单向刷新通过 | `git diff --check` 退出码 0；主预览模拟器（`E4ECE7C1`）已单向刷新对齐 `2026-12-03 12:42:18` 手机快照（25 表 3749 行、9 张原图、`cloud_sync_enabled=false`、`active_store_verified_by_process=true`） | PASS | `artifacts/simulator-real-data/20261203-124218/` | 手机只读，无回写 |
| AC-__ / 模拟器构建、全量测试与装机 | 本轮未改 Swift 代码或装机，不适用 | 未执行 | NOT_RUN | — | — |
| AC-05 / 真人体验验收 | 本人在手机历史/进展页确认 12/02 8 动作 32 组展示 | 待本人真机查看确认 | BLOCKED_HUMAN | — | 不以回读替代真人体验 |

## 已执行动作

- `2026-12-03 12:38`：核查 `Edward_iPhone` 解锁状态并拉取写前只读备份 `pre-import`，确认 8 动作精确命中既有活跃目录且 `12/02` 无已有场次。
- `2026-12-03 12:39`：建档 `REQ-20261203-123946`，生成并封存 `confirmed-notes-20261202-shoulder-v1.json`（SHA-256 `70b629c9b8acc3e574efb1f455f81d3afd4a1795d8745ba28c4095cac73d6c7a`）。
- `2026-12-03 12:40`：执行受控 Notes 导入与同包二次幂等校验，随后正常启动 App。
- `2026-12-03 12:40–12:41`：拉取写后新鲜只读备份 `post-import`，完成 8 动作 32 组独立逐字段回读、25 表与 9 张原图 100% 守恒核验及 `xfit-read-workout-notes.py` 零误报核验。
- `2026-12-03 12:42`：追加 `STR-20261203-15` 至 `docs/training/力量表现档案.md`，并执行主预览模拟器单向刷新。

## 结果与遗留项

- **当前结论**：**`真机待验收`**（手机受控补录、同包幂等 0、独立逐组回读、25 表/原图守恒与力量档案追加全部 `PASS`；待本人在手机实机查看确认 `AC-05`）。
- **未动项**：`边界 A` 与 `12/14` 上肢周配额冲突（方案 1/2/3）保持未改动，待用户另行决定。

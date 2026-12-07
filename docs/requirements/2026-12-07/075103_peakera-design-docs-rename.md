# 需求：PeakEra 设计文档更名与引用修复

- 需求 ID：`REQ-20261207-075103`
- 创建时间：`2026-12-07 07:51:03 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-07 07:50:42 +0800`
- 用户确认摘要：`用户于 2026-12-07 07:50 明确确认替代原保留中文旧名条款，将 docs/design/渐强 UI 规范.md 与 docs/design/渐强 UI 页面清单.md 改名为 PeakEra UI 规范.md 与 PeakEra UI 页面清单.md，同步更新相关文档相对链接及 ME-03 残余关于渐强文案，保留历史品牌沿革原文`
- 状态：`已验收`
- 关联需求：[REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md)（替代其 `C-02` 保留原文件名条款）、[REQ-20261207-075102](075102_me-01-l1-v3a-me-02-v3.md)
- 目标版本/阶段：0.5.0 本地预览（待统一固化）

## 用户原始需求

> 为什么还是叫渐强，已经换了名字上次不是修正过了吗
> （在交互确认中选择：`改成 PeakEra 并批量更新文档链接与残余文案`，并于 `2026-12-07 07:50` 确认执行。）

## 目标

- 将 `docs/design/渐强 UI 规范.md` 更名为 `docs/design/PeakEra UI 规范.md`。
- 将 `docs/design/渐强 UI 页面清单.md` 更名为 `docs/design/PeakEra UI 页面清单.md`。
- 同步更新两份文档 H1 标题、品牌说明以及 `ME-03` 行内残余「关于渐强」文案为 `关于 PeakEra`。
- 一次性修复全仓全部指向这两份设计文档的相对链接，确保零断链。
- 在旧需求 [REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md) 的 `C-02` 中标注「已取代」并保留双向文件指针。

## 非目标与边界

- 不修改任何历史品牌沿革陈述（如 `README.md` 中的「曾用名：Upcrest / 渐强 / X-Fit」及 11 月历史需求/发布单标题）。
- 不修改 `FitnessApp/` 源码、Bundle ID、App Group 或 SwiftData 标识（此前核查 `FitnessApp/` 已为 `0` 处「渐强」）。
- 不执行 `git commit`、`git tag` 或推送远端。

## 当前事实

- 变更前只读核查：`FitnessApp/`、`scripts/` 与 `docs/design/组件图鉴.html` 均已 `0` 处「渐强」；`docs/` 中 64 份文件含历史品牌沿革词「渐强」，其中真正链接到原两份设计文档或含 `关于渐强` 的文件共 `12` 份 Markdown（`58` 处替换；另 `2` 条 11 月历史需求标题/关联名不属文档路径）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 两份设计文档完成 `git mv` 更名且标题更新 | P1 | STATIC | `docs/design/PeakEra UI 规范.md` 与 `docs/design/PeakEra UI 页面清单.md` 存在，旧路径移除，H1 与 `ME-03` 残余「关于渐强」全部更新为 `PeakEra`。 |
| AC-02 | 全仓相对链接零断链且无残留旧路径链接 | P0 | STATIC | 全部修改文档内的 `PeakEra UI` Markdown 相对链接均可解析到真实文件（`broken = 0`），除历史沿革与本替代记录外无残留 `渐强 UI` 文档链接。 |
| AC-03 | 旧条款双向替代指针完整 | P1 | STATIC | [REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md) `C-02` 与 [PeakEra UI 规范.md](../../design/PeakEra%20UI%20%E8%A7%84%E8%8C%83.md) 第 3 行均保留双向指向本需求。 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次更名 vs [REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md) `C-02` 及原 `渐强 UI 规范.md` 第 3 行「保留原中文文件名防断链」条款 | 2 份设计文档路径与 12 份历史文档相对链接 | 是否替代旧条款并一次性改名、同步修复全部引用链接 | 2026-12-07 07:50 用户明确确认替代旧条款，保留双向指针 | 已决定 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `docs/design/PeakEra UI 规范.md`、`docs/design/PeakEra UI 页面清单.md` | `git mv` + 内容核对 | 已完成 |
| AC-02 | 12 份 Markdown 文档（含 `docs/design/` 2 份、`docs/releases/` 1 份、`docs/requirements/` 9 份），共 58 处链接/标签替换 | Python 相对路径解析脚本 + `grep` 复扫 | 已完成 |
| AC-03 | `docs/requirements/2026-12-02/081524_upcrest-kinetic-stack-brand.md`（第 34、59 行）与 `docs/design/PeakEra UI 规范.md`（第 3 行） | 人工与文本复核 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / 本地静态检查 | 两份文件更名且 `ME-03` 无「关于渐强」 | `git mv` 成功，H1 与第 107 行已更新 | PASS | `git mv` 与 Python 替换输出（12 files, 58 replacements） | 零源码改动 |
| AC-02 / 本地静态检查 | `broken = 0` 且 0 残留旧文档链接 | `Broken PeakEra UI links: 0`；仅余 2 条 11 月历史需求标题未改动 | PASS | `grep -rnE` + 路径解析校验脚本 | 保留历史沿革 |
| AC-03 / 本地静态检查 | 双向指针完整 | `081524` `C-02` 标为 `已取代` 并互指 `REQ-20261207-075103` | PASS | [081524_upcrest-kinetic-stack-brand.md](../2026-12-02/081524_upcrest-kinetic-stack-brand.md#L59) | 符合规则 2 |
| 单元 / 模拟器 UI / 真机 | 纯文档更名不涉及运行时代码 | 不适用（同轮 `ME-01` 验证中 `xfit-check-ui-components.py` 亦通过） | NOT_RUN | — | 纯文档变更 |

## 已执行动作

- `2026-12-07 07:51`：通过 `scripts/xfit-new-requirement.sh` 建档；`git mv` 重命名两份设计文档；批量更新 12 份 Markdown 共 58 处引用与 `关于渐强` 残余文案；校验 `0` 处断链。
- `2026-12-07 07:54`：在 `docs/requirements/2026-12-02/081524_upcrest-kinetic-stack-brand.md` 第 34、59 行恢复历史原文件名记录并标注「已取代」，补充指向本需求的双向链接。

## 结果与遗留项

- 当前结论：**`已验收`**（纯文档改动，零断链，2026-12-07 14:40 用户确认随 `Build 121` 收口提交推送 `main`）。

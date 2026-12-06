# 需求：PeakEra只读Apple健康快照与Mac无线导出

- 需求 ID：`REQ-20261206-190448`
- 创建时间：`2026-12-06 19:04:48 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-06 19:04:31 +0800`
- 用户确认摘要：`用户确认方案1：新增 PeakEra 只读 Apple 健康快照服务（每日步数/步行距离/活动能量/锻炼时长/静息心率/HRV/体重体脂/睡眠与全部体能训练），打通 xfit-meal-exchange.py health-export 无线拉取与前台只读缓存，设置页增补只读授权入口，严格测试隔离，升至 0.5.0 (117) 覆盖安装`
- 状态：`已验收`
- 关联需求：[REQ-20261009-193142](../2026-10-09/193142_health-test-isolation.md)（测试健康写入隔离）、[REQ-20261206-153320](153320_d05c.md)（Build 116 启动稳定基线）
- 目标版本/阶段：`0.5.0 (117)`

## 用户原始需求

> “怎么样可以让mac可以直接看到apple health里面的数据啊” → “好啊就采用方案1” → 审核确认单后回复“确认”。

## 目标

- 新增纯只读 `HealthSnapshotExportService`：按设备本地日（`YYYY-MM-DD`）聚合导出指定日期范围的每日健康摘要（步数、步行＋跑步距离［米］、活动能量［kcal］、锻炼时长［分钟］、静息心率、HRV、体重、体脂、有效睡眠时长［排除 `inBed`/`awake`］）及逐场 Apple 健康体能训练详情（类型、室内外、起止时间、时长、距离、活动能量、平均/最高心率、来源设备、是否手填）。
- 在 `AppSettingsView` 的「Apple 健康」卡片增补独立的「健康摘要读取」只读授权与手动刷新入口（不改动既有力量训练写入逻辑），同步更新 `Info.plist` `NSHealthShareUsageDescription`。
- 扩展 `MealExchangeService`（异步支持 `exportHealth`）与 `scripts/xfit-meal-exchange.py`（`health-export`，支持 `--days N` 或 `--start-day/--end-day`），输出结构化 `health-snapshot.json` 与 SHA-256 校验；授权开启后正常前台打开 App 时自动节流刷新近 14 天只读缓存至沙盒 `Documents/HealthSnapshot/latest.json`。
- 严格遵守健康测试隔离：所有 `--ui-testing`、`--ui-testing-persistent`、`XCTest` 模式禁止触达真实 `HKHealthStore`。
- 升级构建号至 `0.5.0 (117)`，完成全套本地测试后覆盖安装到 `Edward_iPhone`（保留有效期至 `2026-12-13` 的 7 天签名与全库数据），待用户点一次只读授权后即可无线拉取 `2026-12-04` 真实步行数据。

## 非目标与边界

- 不向 Apple 健康写入任何新数据；不自动改写 PeakEra 训练/日程数据库。
- 不改动 SwiftData 25 张业务表结构，不向 `group.com.edward.FitnessApp` 写入额外文件。
- 不改动首页 `TR-01` 与日程页 `TR-03 S1`；不执行 `git commit` / `git push`。

## 当前事实

- PeakEra 已具备 `com.apple.developer.healthkit`，目前仅读取体重、体脂与 Apple Watch `.cycling` 骑行训练。
- `RootView.swift` 启动链路已是 `async`，支持无痛升级 `MealExchangeService.processLaunchRequest` 执行异步 HealthKit 查询。
- 真机 `Edward_iPhone` 当前为 `0.5.0 (116)`（7 天签名有效期至 `2026-12-13 18:48 +08:00`），25 表 / 3845 行 / 9 原图完整。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | `HealthSnapshotExportService` 多日聚合、有效睡眠过滤、体能训练映射、时区归日及测试模式 100% 隔离 | P0 | UNIT/SERVICE | 新增 Swift 单测全通过，测试模式下 0 真实 `HKHealthStore` 调用 |
| AC-02 | `xfit-meal-exchange.py health-export` 参数校验、请求构造与 SHA-256 回执校验，且 UI 组件守卫 0 违规 | P0 | UNIT/STATIC | `scripts/tests/test_meal_exchange.py` 全通过，`xfit-check-ui-components.py` 0 违规 |
| AC-03 | 全量单元测试、设置页 UI 回归与通用 iOS Release 构建通过 | P0 | UNIT/SIM-UI/GENERIC-BUILD | `FitnessAppTests` 0 失败，设置页 UI 测试 0 失败，`generic/platform=iOS` Release 编译通过 |
| AC-04 | `0.5.0 (117)` 覆盖安装至 `Edward_iPhone` 且存活/守恒门禁全通过 | P0 | DEVICE-AUTO/DEVICE-DATA | `D00–D06C` 全 PASS，3s 存活 + 0 新崩溃，25 表 / 3845 行 / 9 原图守恒 |
| AC-05 | 真机完成一次只读授权后，Mac 运行 `health-export` 成功拉回含 `2026-12-04` 在内的真实健康快照 | P0 | DEVICE-MANUAL/READBACK | 拉回 JSON 含真实步数/步行距离/体能训练并经 SHA-256 核对 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| - | 未发现 | - | - | - | 已检查 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `FitnessApp/Core/Integrations/HealthSnapshotExportService.swift`, `FitnessApp/Info.plist` | `FitnessAppTests/HealthKitServiceTests.swift`（8/8 通过，含隔离、睡眠去重合并、多日聚合、范围校验、缓存节流、异步交换） | 已完成 |
| AC-02 | `FitnessApp/Core/Integrations/DeviceExchange/MealExchangeService.swift`, `FitnessApp/App/RootView.swift`, `FitnessApp/Features/Settings/AppSettingsView.swift`, `scripts/xfit-meal-exchange.py` | `scripts/tests/test_meal_exchange.py`（9/9）、`scripts/xfit-check-ui-components.py`（0 违规） | 已完成 |
| AC-03 | `FitnessApp.xcodeproj/project.pbxproj`（注册 `HealthSnapshotExportService.swift`，升至 `117`） | `FitnessAppTests`（666/0）、`TrainingNavigationSettingsUITests`（12/0）、`generic/platform=iOS` Release | 已完成 |
| AC-04, AC-05 | `scripts/xfit-stage-validation.sh device` + 真机 `health-export` | 覆盖安装 `0.5.0 (117)` 守恒与存活复核通过；自动前台缓存与主动 `health-export --days 14` 双通道实机通过 | 已完成 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01 / Swift 单元与隔离测试 | `HealthSnapshotExportService` 聚合与隔离全通过 | 全量 `FitnessAppTests` `666 executed, 11 skipped, 0 failures`（含新增 5 项健康快照/隔离/异步交换测试） | PASS | `/tmp/xfit_117_unit.log` | 独立测试模拟器 `iPhone 17 Test` |
| AC-02 / Python 交换测试与 UI 守卫 | `test_meal_exchange.py` 与 `xfit-check-ui-components.py` 全通过 | `test_meal_exchange.py` `9/9 OK`；`UI Component Guard PASSED (93 Swift files + catalog, 0 violations)`；`git diff --check` 退出码 0 | PASS | 本轮命令输出 | - |
| AC-03 / 模拟器 UI 与 Release 构建 | 设置页 UI 与通用 Release 构建通过 | `TrainingNavigationSettingsUITests` **`12 executed, 0 failures`**（含最大字号设置与健康入口可达性）；`generic/platform=iOS` Release 构建通过；主预览 `iPhone 17` 已签名更新至 `0.5.0 (117)` 并启动 | PASS | `/tmp/xfit_release_117_build.log`、`/tmp/xfit_117_settings_ui.log` | `iPhone 17 Test` 已关机 |
| AC-04 / 真机覆盖安装与存活/守恒 | `D00–D06C` 全 PASS，3s 存活 + 0 新崩溃 + 25 表/9 原图守恒 | `PeakEra 0.5.0 (117)` 已覆盖装机且 25 表 / 3845 行 / 9 原图守恒；用户打开 App 授权后实测 `PID 43288` 存活、Build 117 期间 **`0` 新增 `.ips` 崩溃日志**（`D05C` 当次构建因自动锁屏记 `BLOCKED_ENV`，后续真机存活复核已实证） | PASS | `outputs/stage-validation/20261206-build117-health-export/summary.md`、`outputs/health-export/20261206-2018-cache/procs-before.json` | 不卸载不清容器 |
| AC-05 / 真机只读授权与无线拉取回读 | 授权后拉回含 `2026-12-04` 在内的真实健康快照 | **双通道均已实机 PASS**：① 自动前台快照 `Documents/HealthSnapshot/latest.json`（SHA-256 `c5964132...a201c2f`）；② 主动拉起 `xfit-meal-exchange.py health-export --days 14` 成功回读 `health-snapshot.json`（SHA-256 `f42260769dec0243b9a4ac40fce99473601d8d123f76f75db080a315273b66ec`，`2026-11-23..2026-12-06` 14 天摘要 + 6 场体能训练，未修改任何记录） | PASS | `outputs/health-export/20261206-2018-cache/latest.json`、`outputs/health-export/20261206-2042-ondemand-14d/result/health-snapshot.json` | 12/04 实测 `9,680` 步 / `6,500.8 m` / `515 kcal` / 锻炼 `30 min` / RHR `56` / HRV `113.7` |

## 已执行动作

- `2026-12-06 19:01–19:04`：完成只读代码检查，提交确认单并获用户明确回复“确认”，建档进入开发。
- `2026-12-06 19:05–19:09`：新增 `HealthSnapshotExportService.swift`（采用 `HKStatisticsCollectionQueryDescriptor` 原生去重聚合步数/距离/能量/锻炼时长，睡眠重叠区间并集去重且排除 `inBed`/`awake`，严格 `--ui-testing`/`XCTest` 隔离），更新 `Info.plist`、`MealExchangeService.swift`（`processLaunchRequestAsync` + `.exportHealth`）、`RootView.swift`（启动异步交换 + 前台 10 分钟节流缓存 `Documents/HealthSnapshot/latest.json`）、`AppSettingsView.swift`（`HealthSnapshotExportSettingsSection`）、`scripts/xfit-meal-exchange.py`（`health-export`）及 `project.pbxproj`（Build `117`）。
- `2026-12-06 19:09–19:20`：补齐 Swift 5 项单测与 Python 2 项 CLI 单测；静态守卫、`test_meal_exchange.py`（9/9）、Release 构建、`FitnessAppTests`（666/0）、`TrainingNavigationSettingsUITests`（12/0）与主预览模拟器签名刷新全部 `PASS`。
- `2026-12-06 19:50–19:52`：执行 `scripts/xfit-stage-validation.sh device`（`Run ID: 20261206-build117-health-export`），成功覆盖安装 `PeakEra 0.5.0 (117)` 且 25 表 / 3845 行 / 9 原图 100% 守恒；因约 2 分钟构建期间手机自动锁屏，`D05C` 按实记录为 `BLOCKED_ENV`。
- `2026-12-06 20:18–20:19`：用户在真机完成只读健康授权；复核 `PeakEra 0.5.0 (117)` `PID 43288` 存活且 0 新崩溃，成功从手机沙盒拉回自动生成的 14 天快照 `outputs/health-export/20261206-2018-cache/latest.json`（SHA-256 `c5964132f7838ff48c9ad0a75ec861b34baf505a9fcfe8f1d466cb798a201c2f`，`notes: []`）。
- `2026-12-06 20:42–20:43`：趁手机解锁执行 `REQ-20261206-204224` 期间，顺手实机验证主动拉起通道 `scripts/xfit-meal-exchange.py health-export --days 14`，成功导出 `outputs/health-export/20261206-2042-ondemand-14d/result/health-snapshot.json`（SHA-256 `f42260769dec0243b9a4ac40fce99473601d8d123f76f75db080a315273b66ec`，`2026-11-23..2026-12-06` 14 天摘要 + 6 场体能训练，未修改任何记录）；自动缓存与主动拉起双通道均已 `PASS`。
- `2026-12-06 22:41`：用户明确回复“已经验收”，代码已合入提交 `e48dd57` 并推送至 `origin/main`；状态更新为 `已验收`。

## 结果与遗留项

- 当前结论：**已验收**（`2026-12-06 22:41 +0800` 本人真机确认；`0.5.0 (117)` → `0.5.0 (120)` 装机、全库守恒、存活 0 崩溃，以及自动前台缓存 + `xfit-meal-exchange.py health-export` 主动拉起双通道均已实机验证 `PASS`；已推送至 `origin/main` `e48dd57`）。
- 关联后续：`2026-12-04` 公园步行替代补录已于 [REQ-20261206-204224](204224_2026-12-04.md) 同步验收闭环。

# 需求：PeakEra 英文更名与 Kinetic Stack 品牌图标（原暂定 Upcrest）

- 需求 ID：`REQ-20261202-081524`
- 创建时间：`2026-12-02 08:15:24 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：`2026-12-02 08:14:38 +0800`（首版 Upcrest）；`2026-12-03 10:50:40 +0800`（补充确认改名为 `PeakEra` 并随修复版验证脚本装机 Build 108）
- 用户确认摘要：`2026-12-02 用户选定英文名 Upcrest 与 3 · Kinetic Stack 纯矢量定稿图并同意替代 REQ-20261109-161853；2026-12-03 审阅后认为 Upcrest 形似 upset，经实时查重确认 App Store 美/国区及健身领域 0 重名、接受女装 PEAKERA 与 Google Play 清理软件开发者账号两处非健身领域同名后，明确回复「就用peakera，修复完成没问题就跟名字一起更新到手机」，沿用 Kinetic Stack 图标与内部身份不变条款，升至 0.5.0 (108) 并通过修复后的 xfit-stage-validation.sh 覆盖安装到真机。`
- 状态：`真机待验收`
- 关联需求：正式替代 [渐强更名与前倾JR品牌图标及去顶部字标](../2026-11-09/161853_jianqiang-jr-brand.md)（`REQ-20261109-161853`）的显示名「渐强」与前倾 `JR` 图标条款；沿用其去顶部字标与内部身份不变条款；装机验证依赖 [REQ-20261203-103337](../2026-12-03/103337_stage-validation-audit-and-d05-split.md)。
- 目标版本/阶段：`PeakEra 0.5.0 (108)` 真机保数据覆盖安装（阶段计划见 [阶段固化测试计划](../../releases/0.5.0/2026-12-03-peakera-phone108/阶段固化测试计划.md)），排除未授权装机的 `REQ-20261202-073726`，不含 Git commit 或 tag。

## 用户原始需求

> 这个app现在的名字好土啊，取个英文名称，然后啊找现在的UI风格换个Logo吧
> 要选一个目前完全没有人用的，重新帮我命名
> 这些名字听起来好俄罗斯 有没有英文语境合适的
> Upcrest吧
> 3 kinetic stack我蛮喜欢
> 确认
> 这个名字我还是不满意，看起来像upset，不吉利
> PeakEra怎么
> 就用peakera，修复完成没问题就跟名字一起更新到手机

## 目标

- 将 App 对外显示名由「渐强」统一更新为 **Upcrest**，覆盖主屏显示名（`CFBundleDisplayName`）、系统权限描述、设置/关于页、身体数据来源文案、训练通知提醒、Apple Watch 骑行同步状态文案、备份版本错误提示以及 [README.md](../../../README.md) 头部品牌说明。
- 采用按现行 Carbon & Volt 主题精确色值（`#111518` / `#C5F442` / `#FFFFFF` / `#DCE3EA`）重绘的 **Kinetic Stack** 纯矢量定稿替换 `AppIcon`（`1024x1024` 无透明通道 RGB PNG）与「设置 · 关于」的 `BrandMark`（`168x168` HEIC @3x）。
- 更新品牌相关 UI 测试断言，确保主屏显示 `Upcrest`、关于页显示 `Upcrest` 且界面不再残留「渐强」或「X-Fit」。

## 非目标与边界

- 不修改 Bundle ID（`com.edward.FitnessApp`）、App Group（`group.com.edward.FitnessApp`）、Xcode 工程与 Target 名称、SwiftData 模型原始值、UserDefaults 键、内部错误域（`XFit.*`）及备份文件命名（`X-Fit-Backup-*.json` / `X-Fit-Sets-*.csv`），确保零数据迁移与历史兼容。
- 保留 `docs/design/渐强 UI 规范.md` 与 `docs/design/渐强 UI 页面清单.md` 原文件名以防历史需求相对链接失效，仅在正文说明现用英文显示名为 `Upcrest`。（**已取代**：2026-12-07 经用户明确确认由 [REQ-20261207-075103](../2026-12-07/075103_peakera-design-docs-rename.md) 更名为 `PeakEra UI 规范.md` 与 `PeakEra UI 页面清单.md` 并同步更新全部相对链接。）
- 不修改 `TR-01` 训练首页布局、其他功能页 UI、训练计划或偏好数据，不触碰工作区中其他需求尚未提交的业务代码改动。
- 本轮仅执行本地开发、隔离测试模拟器回归与主预览模拟器保数据覆盖安装预览；不执行真机覆盖安装、Git commit、tag 或发布。

## 当前事实

- 实施前只读核对确认对外显示名「渐强」分布于 7 处源码与测试文件：`FitnessApp/Info.plist`（4 处）、`FitnessApp/Features/Settings/AppSettingsView.swift`（4 处）、`FitnessApp/Features/Body/BodyMeasurementsView.swift`（4 处）、`FitnessApp/Core/Integrations/NotificationService.swift`（1 处）、`FitnessApp/Core/Integrations/AppleWatchCyclingSync.swift`（1 处）、`FitnessApp/Core/Persistence/DataExportService.swift`（1 处）、`FitnessAppUITests/TrainingNavigationSettingsUITests.swift`（4 处）。`XFitShareExtension` 已在瘦身中移除，当前 `project.yml` 仅含 `FitnessApp`、`FitnessAppTests`、`FitnessAppUITests`，版本 `0.5.0 (106)`。
- 选型实测：`Upcrest` 经 2026-12-02 实时检索确认 `apps.apple.com` 0 命中、`play.google.com` 0 命中、Google `.app` RDAP 404（未注册）、全网无同名 App 或现存品牌。
- 纯矢量定稿真源：`artifacts/upcrest-kinetic-stack-brand/20261202/upcrest-kinetic-stack-v1.svg`（SHA256 `c61aefaee401f3c2b089f83934e9a5452699a6984cad2d8d81da3c55f53b6baa`），导出 `AppIcon` PNG（SHA256 `dda75adea42c2bd0ec257ce1969da7dbbdcbac8672815a6baeece972c5fdb299`）与 `BrandMark` HEIC（SHA256 `709cbd1fd8ec088f6ea9fefa527d5e904b4c22e5f231658c6d6cc9143a2fc2f0`）。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 对外显示品牌统一 | P1 | STATIC / BUILD / SIM-UI | 主屏图标名、权限文案、设置/关于、身体数据来源、通知与骑行/备份提示统一使用 `Upcrest`，界面无残留「渐强」或「X-Fit」。 |
| AC-02 | 新 Logo 规格与视觉准确 | P1 | ASSET / BUILD / SIM-UI | `AppIcon` 为 `1024x1024` 无透明通道 RGB PNG，`BrandMark` 为 `168x168` HEIC，无 `unassigned-child` 警告；主屏图标与关于页截图匹配 Kinetic Stack 矢量定稿。 |
| AC-03 | 身份与业务数据守恒 | P0 | STATIC / UNIT / SIM-DATA | Bundle ID、App Group、云同步关闭与旧备份兼容测试通过；主预览模拟器覆盖前备份，覆盖后 SQLite `quick_check = ok` 且核心表记录与原图零减少。 |
| AC-04 | 可达性与基础交互零回归 | P1 | SIM-UI | 4 Tab 导航、无顶部字标、关于页与常规/最大辅助字号品牌 UI 测试全部通过，关键触控区不少于 `44pt`。 |
| AC-05 | 本地预览交付 | P1 | MANUAL-REVIEW | 主预览模拟器正常无参数启动展示 `Upcrest` 与 Kinetic Stack 新图标，附主屏与关于页原生截图；真机安装与提交待用户另行授权。 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 本次 `Upcrest` 英文更名与 Kinetic Stack 图标 vs 未关闭需求 [REQ-20261109-161853](../2026-11-09/161853_jianqiang-jr-brand.md) 锁定的「渐强」显示名与前倾 `JR` 图标 | 显示名、桌面图标、关于页品牌标及品牌 UI 断言 | 是否明确以 `Upcrest` 与 Kinetic Stack 替代/废弃旧需求中的「渐强」与 `JR` 图标条款，完全去掉 `JR` | 2026-12-02 用户选定 `Upcrest` + `3 · Kinetic Stack` 并明确回复「确认」替代旧规则，保留双向文件指针，继续沿用无顶部字标与内部身份不变条款 | 已决定 |
| C-02 | 现存中文设计文档文件名 `docs/design/渐强 UI 规范.md` / `渐强 UI 页面清单.md` vs 新英文显示名 `Upcrest` | 历史需求文档内大量相对链接稳定性 | 是否保留原文件名仅在正文注明现用名 `Upcrest` | 2026-12-02 确认暂留原文件名防断链；**2026-12-07 已由 [REQ-20261207-075103](../2026-12-07/075103_peakera-design-docs-rename.md) 正式取代**，改名为 `PeakEra UI 规范.md` / `PeakEra UI 页面清单.md` | 已取代 |

## 实现映射

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01 | `FitnessApp/Info.plist`、`FitnessApp/Features/Settings/AppSettingsView.swift`、`FitnessApp/Features/Body/BodyMeasurementsView.swift`、`FitnessApp/Core/Integrations/NotificationService.swift`、`FitnessApp/Core/Integrations/AppleWatchCyclingSync.swift`、`FitnessApp/Core/Persistence/DataExportService.swift`、`README.md`、`docs/design/PeakEra UI 规范.md`、`docs/requirements/2026-11-09/161853_jianqiang-jr-brand.md` | 静态扫描（`FitnessApp/` 与 `FitnessAppTests/` 0 残留「渐强」）+ 品牌 UI 回归 | 本地已验证 |
| AC-02 | `FitnessApp/Resources/Assets.xcassets/AppIcon.appiconset/`（`app-icon-upcrest-kinetic-stack-v1.png`）、`FitnessApp/Resources/Assets.xcassets/BrandMark.imageset/`（`brand-mark-upcrest-kinetic-stack-v1.heic`）、`AppSettingsView.swift`（`BrandMark` 连续圆角裁切 `13pt`）；旧 JR 资产移出资产集留档 `artifacts/upcrest-kinetic-stack-brand/20261202/previous-assets/` | `sips` / `assetutil` 规格检查 + 0 图标警告编译 + 主屏与关于页原生截图目视核对 | 本地已验证 |
| AC-03 | `project.yml`、`FitnessApp.entitlements`、`DataExportService.swift` 备份命名与模型身份全部保持 | 全量 643 项单元测试 + 主预览模拟器安装前备份及安装后全库守恒核对 | 本地已验证 |
| AC-04 | `FitnessAppUITests/TrainingNavigationSettingsUITests.swift`（更新为 `testUpcrestBrand...` 与 `testUpcrestHomeScreenShowsInstalledBrand`，增加「渐强」负向断言） | 专属临时模拟器 6/6 品牌/导航/最大字号/主屏 UI 回归全通 | 本地已验证 |
| AC-05 | `artifacts/upcrest-kinetic-stack-brand/20261202/validation.json` 与实拍截图 | 主预览模拟器正常无参数启动预览；真机安装与提交待用户授权 | 本地已验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01/02/03 / 本地静态检查、资产与构建 | 品牌文案一致、身份不变、资产规格合规、编译零图标警告 | `FitnessApp/` 与 `FitnessAppTests/` 0 处残留「渐强」；`plutil -lint` 通过；`build-for-testing` 0 错误 0 资产警告；包内实测 `CFBundleDisplayName = Upcrest`、`CFBundleIdentifier = com.edward.FitnessApp`、`XFitCloudSyncEnabled = NO`、`Assets.car` 含 `1024×1024 AppIcon` 与 `168×168 BrandMark` | PASS | `/tmp/upcrest-build.log`、`artifacts/upcrest-kinetic-stack-brand/20261202/validation.json` | 图标体积由 `812 KB` 降至 `32 KB`，`BrandMark` 由 `2.8 KB` 降至 `1.2 KB` |
| AC-03 / 单元/服务测试 | 全量单元测试（含旧备份兼容、数据模型与计量）通过 | `FitnessAppTests` 执行 **643 项测试，11 项跳过，0 失败**（22.8s） | PASS | `/tmp/upcrest-unit.xcresult`、`/tmp/upcrest-unit.log` | 覆盖全部旧备份兼容测试与业务核心测试 |
| AC-01/02/04 / 隔离模拟器 UI | 4 Tab 导航、主屏 Upcrest 图标、常规与最大字号品牌工作流、关于页与身体记录页通过 | 专属临时模拟器 `Upcrest-Brand-Temp-iPhone17`（用后已删除）运行 **6/6 PASS，0 失败**；已目视核对主屏 `Upcrest` 图标、关于页常规与 XXXL 大字号实拍图 | PASS | `/tmp/upcrest-brand-ui-isolated.xcresult`、`artifacts/upcrest-kinetic-stack-brand/20261202/ui-screenshots/` | 首轮共用 `iPhone 17 Test` 与并行会话 `TrainingDateMenuUITests` 抢占触发 `SIGKILL`，切独立临时模拟器后 6/6 稳定通过 |
| AC-03/05 / 主预览模拟器活动数据 | 覆盖前备份、正常无参数启动、SQLite 完整性与全表记录/原图零减少 | 主 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`，手机单向只读快照时间 `2026-12-02 08:01:02 +0800`）覆盖前完整备份，正常启动无测试参数；安装后实测 `CFBundleDisplayName = Upcrest`，`PRAGMA quick_check = ok`，28 表 3,738 行与 9 张原图哈希 100% 相等（`diffs = {}`） | PASS | `artifacts/upcrest-kinetic-stack-brand/20261202/main-before/`、`main-conservation.json`、`main-preview-home.png` | 手机写入 0，模拟器云同步关闭，非实时同步 |
| AC-01~05 / 通用 iPhoneOS Release 构建 | 本轮改为直接执行真机签名 Release 构建（`D03`） | 签名 `iphoneos` Release `0.5.0 (107)` 编译与 `codesign --verify --deep --strict` 全通过 | PASS（由 `D03`/`D04` 实测） | `artifacts/stage-validation/20261203-upcrest-phone107-r2/{D03.log,D04.log}` | 冻结副本明确排除未授权装机的 `REQ-20261202-073726` |
| AC-01~05 / 真机覆盖安装与数据回读 | 经 `scripts/xfit-stage-validation.sh device` 备份、保数据覆盖安装、回读 `Upcrest 0.5.0 (107)` 与全库守恒 | `D00–D04`、`D06A–D06C` 全 PASS；覆盖安装成功，实时回读确认已装 `Upcrest 0.5.0 (107)`，含 WAL 全库 25 表 `3,708 -> 3,708` 行、9 张餐食原图 SHA256 100% 相等；仅 `D05` 自动拉起一步因构建期间屏幕锁屏返回 `Locked`（即时 `lockState` 为 `passcodeRequired = true`） | PARTIAL（安装与守恒 PASS，自动拉起因锁屏待本人解锁点开） | `outputs/stage-validation/20261203-upcrest-phone107-r2/summary.md`、`artifacts/stage-validation/20261203-upcrest-phone107-r2/{device-app-readback-direct.json,post-install-lock-state.json,full-all-tables-conservation.json}` | 禁止卸载或清容器；保留安装前完整备份 `device-data/pre-install` |
| AC-01~05 / 真机自动化 | 未单独授权真机 XCTest | 本轮未执行 | NOT_RUN | `outputs/stage-validation/20261203-upcrest-phone107-r2/summary.md` | 需单独授权 `XFIT_ALLOW_DEVICE_TESTS=1` |
| AC-01~05 / 真人体验验收 | 本人在手机解锁启动 `Upcrest`，核对桌面图标/名称、关于页与核心训练记录 | 已被 2026-12-03 改名 `PeakEra` Build 108 取代 | BLOCKED_HUMAN | `outputs/stage-validation/20261203-upcrest-phone107-r2/真机人工测试清单.md` | 见下方 Build 108 `PeakEra` 实测行 |
| AC-01~05 / PeakEra 108 静态、单测与隔离 UI | 全量替换为 `PeakEra`（无残留「渐强」「X-Fit」「Upcrest」），冻结副本通过编译、单元与品牌 UI 回归 | `FitnessApp/` 与 `FitnessAppTests/` 0 残留；`plutil -lint` 与 `git diff --check` 通过；`scripts/tests` 94/94 PASS；冻结副本编译 `PeakEra 0.5.0 (108)` PASS，`FitnessAppTests` 641 项执行 15 项跳过 0 失败；专属临时模拟器 `PeakEra-Brand-Temp-iPhone17`（用后删除）运行 3/3 品牌/主屏/最大字号 UI 回归全通 | PASS | `/tmp/peakera-phone108-sim-build.log`、`/tmp/peakera-phone108-unit.log`、`/tmp/peakera-phone108-ui.log` | 冻结副本明确排除未授权装机的 `REQ-20261202-073726`（6 文件） |
| AC-03/05 / PeakEra 108 主预览模拟器 | 覆盖前备份、保数据更新为 `PeakEra 0.5.0 (108)`、正常启动并全库 25 表守恒 | 主 `iPhone 17`（`E4ECE7C1-87AA-4A9D-AA8E-147CA4DE3E29`，手机快照 `2026-12-02 08:01:02 +0800`）覆盖前备份，使用含 App Group 权限的模拟器构建安装并正常启动，实测 `PeakEra 0.5.0 (108)`，25 表 `3,708 -> 3,708` 行、9 原图 SHA256 100% 相等（`conserved = true`） | PASS | `artifacts/peakera-brand/20261203/main-conservation.json` | 保留工作区 `073726` 模拟器预览不受破坏，手机写入 0 |
| AC-01~05 / PeakEra 108 真机覆盖安装与自动启动 | 经修复版 `scripts/xfit-stage-validation.sh device` 完成 `D00–D06C` 全流程与全库 25 表守恒 | `D00–D04`、`D05A` 覆盖安装、`D05B` 回读（`PeakEra / com.edward.FitnessApp / 0.5.0 (108)`）、`D05C` 真机解锁拉起、`D06A–D06C` 全 PASS；安装前后 `quick_check = ok`，25 表 `3,708 -> 3,708` 行、9 张餐食原图 SHA256 100% 相等（`conserved = true`） | PASS（安装、回读、拉起与守恒全通） | `outputs/stage-validation/20261203-peakera-phone108/summary.md`、`artifacts/stage-validation/20261203-peakera-phone108/{D05B.log,D05C.log,device-audit/pre-install-to-post-install.json}` | `D07` 为 `NOT_RUN`（未授权真机 XCTest），`D09` 为 `BLOCKED_HUMAN`（清单见 `outputs/stage-validation/20261203-peakera-phone108/真机人工测试清单.md`），阶段暂不标 `GO` |

## 已执行动作

- 2026-12-02 08:15：获用户明确回复「确认」后建档 `REQ-20261202-081524`，并在 `REQ-20261109-161853` 补齐双向替代指针。
- 2026-12-02 08:16：将原 JR 图标与 `BrandMark` 留档至 `artifacts/upcrest-kinetic-stack-brand/20261202/previous-assets/` 并移出资产集；写入按精确 Carbon & Volt 色值重绘的纯矢量 Kinetic Stack `AppIcon`（`1024×1024` sRGB PNG 无透明通道）与 `BrandMark`（`168×168` sRGB HEIC）。
- 2026-12-02 08:17–08:18：更新 `Info.plist`、5 处 Swift 显示文案、`AppSettingsView.swift` 的 `BrandMark` 连续圆角裁切、`TrainingNavigationSettingsUITests.swift`、`README.md` 及 `docs/design/PeakEra UI 规范.md`。
- 2026-12-02 08:18–08:38：完成静态与包内审计、全量 643 项单元测试，以及专属临时模拟器 6/6 品牌/主屏/最大字号 UI 回归并导出实拍截图。
- 2026-12-02 08:38–08:39：完成主预览模拟器 `iPhone 17` 安装前备份、保数据覆盖安装、正常启动实拍与安装前后 28 表 3,738 行 + 9 张原图 100% 守恒校验。
- 2026-12-03 08:09–08:20：获用户明确授权「可以 没问题，安装到手机去」后，建立阶段计划 [阶段固化测试计划.md](../../releases/0.5.0/2026-12-03-upcrest-phone107/阶段固化测试计划.md)，将构建号由 `106` 升至 `107`，在独立冻结副本中排除未授权装机的 `REQ-20261202-073726`（保留 Build 106 的 `EarlyExecutionStartRequest` 结构体），经统一入口 `scripts/xfit-stage-validation.sh device`（`20261203-upcrest-phone107-r2`）完成真机安装前备份、签名 Release 构建、保数据覆盖安装、直接版本回读（`Upcrest 0.5.0 (107)`）以及安装前后全库 25 表 `3,708 -> 3,708` 行与 9 张原图 100% 守恒校验。
- 2026-12-03 10:50–11:10：用户反馈 `Upcrest` 形似 `upset`，实时核查 `PeakEra` 后明确回复「就用peakera，修复完成没问题就跟名字一起更新到手机」；将全 App 对外显示名、权限文案、品牌 UI 断言、文档说明更新为 `PeakEra`（保留 Kinetic Stack 图标与内部身份），构建号升至 `0.5.0 (108)`，建立 [PeakEra 108 阶段固化测试计划](../../releases/0.5.0/2026-12-03-peakera-phone108/阶段固化测试计划.md)；在排除未授权装机的 `REQ-20261202-073726`（6 处改动）的独立冻结副本上通过模拟器编译、641 项单元测试与 3/3 `PeakEra` 品牌/主屏/最大字号 UI 回归；随后运行修复版 `scripts/xfit-stage-validation.sh device`（`20261203-peakera-phone108`），`D00–D06C` 全部一次 `PASS`（`D05B` 回读 `PeakEra 0.5.0 (108)`、`D05C` 真机拉起成功、`D06C` 全库 25 表 `3,708 -> 3,708` 行与 9 原图 100% 守恒），并同步更新主预览模拟器 `iPhone 17` 验证 25 表守恒。

## 结果与遗留项

- 当前结论：**真机待验收**（`stage_go = false`）。**PeakEra `0.5.0 (108)`** 已安全保数据覆盖安装并成功拉起到 `Edward_iPhone`，安装前后全库 25 表 3,708 行与 9 张餐食原图零减少。
- 剩余门禁与下一步：
  1. 请本人在手机上确认桌面 `PeakEra` 名称与 Kinetic Stack 图标、设置 · 关于页显示 `PeakEra 0.5.0 (108)` 以及核心训练/饮食记录完整（`D09` 真人体验清单见 `outputs/stage-validation/20261203-peakera-phone108/真机人工测试清单.md`）。
  2. 真机自动化（`D07`）为 `NOT_RUN`，真机人工体验（`D09`）为 `BLOCKED_HUMAN`，阶段结论为 `PARTIAL / BLOCKED_HUMAN`，暂不标 `GO`。
  3. 本轮未执行 Git commit / tag / push；根工作区保留未装机的 `REQ-20261202-073726` 改动不受影响。

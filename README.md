# 渐强

渐强（原 X-Fit）是一款面向 iPhone 的中文力量训练计划与记录 App，使用 SwiftUI、SwiftData 和 Swift Charts，最低支持 iOS 17。显示更名与前倾 JR 图标见[品牌更新需求](docs/requirements/2026-11-09/161853_jianqiang-jr-brand.md)；工程、Bundle ID、App Group 及数据兼容标识保持原样。

## 当前交付与入口

- 当前整体规划：[R4业务任务树（已整体确认）](outputs/planning/xfit-business-task-tree-r4.md)；固定展示沿用[原Notion工作台](https://app.notion.com/p/3f84c857b834810bb182e00e55dc82b1)。首轮[已有训练复盘](outputs/training-review/2026-10-25-r4-training-review.md)与[下一腿＋核心C1候选](outputs/training-plan/2026-10-25-next-lower-candidate.md)已形成，具体方案待确认、未写App。业务指标与本地、手机、人工、效果进度分别展示，不合成总完成率。
- 最近有回执的手机交付为 **0.5.0 Build64**，依据 2026-11-13 13:43 的[覆盖安装回执](artifacts/exercise-icons-keyboard/20261113-113148/phone64-install/result.json)及16:17的[完整数据核对](artifacts/exercise-icons-keyboard/20261113-113148/phone64-install/conservation.json)。仅包含两项动作图示及键盘导航修复，排除7项训练教练改动。覆盖后无参数正常启动；无线完整双容器回读确认25表3142条原记录全部业务字段和关系、3张原图、708份持久文件及32份偏好文件相等，App主偏好10键保持。完整安装前后备份均保留，未卸载或清容器；签名至11/14 19:30:50 +0800。本人关键体验待验，阶段非GO。
- 下列R3/C10–13描述的是已关闭历史阶段：原五处Notion最终同步已回读、当时必办项0；Build18为该阶段设备证据。原7/8台账保留，不作为当前全项目进度或重开授权。
- 餐食原图保存/导出/恢复验收，等本人开始实际拍照并明确要求后再集中执行；真实指定周的评估与一次确认回写另由真实资料触发。
- 完整真机 UI 自动化保留未通过证据，暂不推进，只有本人明确要求恢复才继续；严格物理 P95 测试已取消。
- Notion 采用既有连接的普通协同写入，不配置新凭证、不移动旧训练档案、不实时上传手机。
- 正文入口：[项目循环手册](docs/operations/项目循环手册.md) · [当前事实索引](docs/operations/事实与内容索引.md) · [R3 正式收尾](outputs/planning/xfit-business-task-tree-r3.md#124-本阶段正式收尾调整后范围)。
- 原验收与未验项：[收尾需求 C-10–13](docs/requirements/2026-10-13/131921_remaining-business-convergence.md) · [阶段测试计划](docs/releases/0.5.0/goal-stage-closeout/阶段固化测试计划.md)。任务交付、本地通过、设备/人工验收和长期效果不互相替代。

本次目录、追加清理和手机测试程序处理见[结构迁移需求](docs/requirements/2026-11-10/112544_project-structure-cleanup.md)及[唯一结果](outputs/refactoring/20261110-project-structure/result.json)。11/10 已只卸载测试 Runner；当日主App仍为63，训练容器元数据回读保持，未重装主App。11/13的64覆盖回执见上。

## 文件架构与资料归属

| 目录/文件 | 保存什么 | 使用边界 |
|---|---|---|
| `FitnessApp/` | App 启动外壳、Core、Features、DesignSystem 和现用资源 | 按[现行目录结构](docs/operations/项目目录结构.md)定位；同一 Swift 模块，数据模型身份不变 |
| `XFitShareExtension/` | 分享扩展源码 | 只传递待确认草稿 |
| `FitnessAppTests/`、`FitnessAppUITests/` | 原生单元/UI 测试 | 历史 fixture 保留，真机 UI 未通过事实不变 |
| `EquipmentRecognitionBackend/` | 可选后端源码与锁文件 | 当前无服务器；需要使用时在该目录运行 `npm ci` 重建依赖 |
| `FitnessApp.xcodeproj/`、`project.yml` | 工程与生成配置 | 保持现有编译路径，未产生新版本 |
| `docs/requirements/` | 正式需求、用户确认、实现与验收 | 同一需求持续回写，历史确认不删除 |
| `docs/training/`、`docs/fat-loss/` | 已确认偏好、训练方案与业务资料 | 实际训练仍由 App 保存，旧重量不是新处方 |
| `docs/operations/` | 当前状态、调用规则、Notion 绑定、恢复说明 | 当前状态入口，旧工具存在不等于启用 |
| `docs/releases/`、`docs/design/` | 分层验收与现有餐食设计 | 只记录各自证据层 |
| `docs/archive/` | 旧版本说明、历史入口快照和设计候选 | 保留独有正文，不作为当前任务或状态 |
| `outputs/planning/`、`outputs/training-plan/`、`outputs/notes-import/` | 正式任务树、确认计划和导入来源 | 稳定 ID 与来源保留；被测试读取的导入文件不可清掉 |
| `outputs/stage-validation/`、`outputs/test-results/` | 测试结果与历史摘要 | 原失败/跳过/未知保留，历史 PASS 不代表当前验收 |
| `artifacts/` | 原始证据、数据副本与恢复资料，见[目录说明](artifacts/README.md) | 保留当前及必要载荷；退役原包用相邻指针追溯，不能原样恢复 |
| `outputs/storage-retirement/` | 精确清理记录 | 删除与归档事实，不是一套新框架 |
| `outputs/design/` | previews、iterations、prototypes 三类设计产出 | 历史候选与当前预览分开，由[设计入口](outputs/design/README.md)定位 |
| `outputs/refactoring/` | 本次结构迁移、等价比较和真实验证记录 | [本轮结果](outputs/refactoring/20261110-project-structure/result.json)，历史源码指纹不批量改写 |
| `outputs/archive/2026-08/` | 五份早期测试报告 | 正文保持，历史报告不代表当前验收；[正式交付入口](outputs/README.md) |
| `scripts/`、`tests/` | 原有工具和合同测试 | 不自动操作手机或访问真实服务 |
| `.git/` | 完整 Git 历史 | 本次未裁剪、重写或提交 |

当前只读状态可运行：

```bash
python3 scripts/xfit-project-loop.py status --cycle docs/operations/cycle-20260927.json
```

该原入口保留原 7/8 任务总账和原未验门；本阶段是否结束以 `cycle.current_phase_closeout` 与 R3 第 12.4 节为准，不能由旧 `overall=partial` 重新启动工作。

## 已有实现概览

以下沿用既有实现说明，不是所有功能均完成当前真机验收的声明：

- 按星期创建和编辑训练模板
- 自动生成训练安排，并支持改期、跳过、恢复和临时加练
- 按当天需求选择肌群，结合真实完成历史给出恢复与训练建议
- 推荐近期较少使用的动作，降低上一份同肌群菜单的重复权重
- 选择动作时显示上次组数、最佳组、RIR、容量和注意事项
- 把推荐动作编排成当天一次性菜单，不污染固定周计划
- 手动补录过去训练，或通过 CSV 批量同步并按 `session_id` 防重复
- 新建、编辑、搜索、归档和恢复自定义动作
- 为当前动作生成受控的标准中英文、canonical ID、置信度和歧义候选，并在设置中逐项人工审核
- 审核决定与原始动作名分开保存；已完成训练快照不改名，动作 UUID、PR 和上次重量不自动合并
- 同名动作的肌群、器械或计量单位冲突时，动作库、CSV 导入和设备合并会停止并要求审核
- 预留 DeepSeek 等模型的 HTTPS 代理合约；App 不保存 Provider API Key，未配置代理时只使用本地候选库
- 当天编排和训练中都可搜索完整动作库；没有结果时可原地“新建并加入”，当前菜单不会丢失
- 自定义动作可保存学习资料链接，开始训练后链接与动作要点会进入独立历史快照
- 首页可直接调整今天菜单，日程页可调整指定日期的计划或恢复已跳过日程
- Safari 和其他 App 可通过 Share Extension 把链接/文字交给 X-Fit，回到 App 后补全动作信息再保存
- 今日训练与后续计划总览
- 首页“今日训练”直接呈现当天唯一菜单，不显示无实际用途的“查看全部”入口
- 首页不重复底部“训练 / 进度 / 我的”导航；日程由“接下来”统一管理，历史同步收纳到“我的”
- 今日训练背景图会根据推、拉、腿、核心或综合训练目标自动切换，图片离线内置并保留许可来源
- 首页支持本周/本月进度切换，按日或自然周显示训练容量柱图、计划完成率、工作组、时长和同期对比
- 开始训练时生成独立快照，模板修改不会污染历史
- 逐组记录重量、次数和 RIR
- 训练中按当天状态增减未完成组、修改重量与次数；RIR 提供中文解释并允许不记录
- 自动带入同一动作上一次完成的重量和次数
- 组间休息支持固定倒计时（±30 秒、锁屏提醒）与 Freestyle 自由记录；下一组开始时保存真实间歇，漏记后可在历史按组补录
- 历史训练详情、训练容量、估算 1RM 与进阶建议
- 按日期记录餐食、热量、三大营养素和每日目标
- 记录体重、体脂、围度和体重趋势
- 可选写入 Apple 健康的传统力量训练，并主动读取体重/体脂
- 完整 JSON 备份/非覆盖恢复，以及逐组训练 CSV 导出
- 本机离线存储，不需要账号或服务器


## 打开与验证项目

```bash
open FitnessApp.xcodeproj
```

工程由 `project.yml` 生成。本轮已按确认映射重新生成 Xcode 工程，主 App 与分享扩展的编译输入、资源和构建设置经前后对照保持。默认构建号43和手机交付包63分别记录，目录迁移没有改版本号。

开发验证示例：使用项目外的临时 DerivedData，避免在项目中堆积构建缓存。

```bash
FITNESS_DERIVED_PATH=$(mktemp -d /tmp/fitnessapp-derived.XXXXXX)
xcodebuild -project FitnessApp.xcodeproj \
  -scheme FitnessApp \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath "$FITNESS_DERIVED_PATH" \
  test
```

阶段固化仍使用 `scripts/xfit-stage-validation.sh`，安装另核授权。本轮是文件结构迁移、追加清理与独立测试 Runner 卸载，不是新版本发布；构建、测试、原目录读取阻塞及设备回读分别见[本轮需求](docs/requirements/2026-11-10/112544_project-structure-cleanup.md)。

当前人工入口为[真机人工清单](docs/X-Fit_真机人工测试清单.md)；餐食后续按[原工作流](docs/meal-photo-workflow.md)与[R3 触发条件](outputs/planning/xfit-business-task-tree-r3.md#124-本阶段正式收尾调整后范围)。旧版本报告和测试方法在[历史资料](docs/archive/README.md)，不要求重新验收已接受的体验。

## 数据边界

- `WorkoutTemplate` / `TemplateExercise`：可修改的周计划模板。
- `ScheduledWorkout`：具体日期的训练安排。
- `WorkoutSession` / `SessionExercise`：开始训练时生成的独立历史快照，包括动作要点和参考链接。
- `SetLog`：逐组实际重量、次数、RIR、开始时间与休息等；计划组不自动算已完成组。
- `NutritionTarget` / `MealEntry`：目标与实际餐食；原照片、备注、本人估算与 AI 评估分开。
- `BodyMeasurement`：本机或主动从 Apple 健康导入的身体数据，来源日期与未知保留。

设备是实际数据真源；Share Extension 通过 App Group `group.com.edward.FitnessApp` 传递待确认草稿，不直接写 SwiftData。HealthKit 与通知按本人选择启用；不直接改手机 SQLite、不猜补缺失数据、不新增营养目标。历史签名/安装日期见归档 README，不用旧 profile 日期推断当前状态。

资料入口：[训练档案流程](docs/training/训练档案工作流.md) · [餐食工作流](docs/meal-photo-workflow.md) · [动作标准化与代理边界](docs/X-Fit_0.5.0_动作标准化审核与AI代理边界.md) · [资源许可](docs/X-Fit_训练背景图来源.md) · [历史导入模板](docs/X-Fit_历史训练导入模板.csv)。

## 存储与恢复

本轮实际清理以[需求](docs/requirements/2026-11-03/101446_aggressive-project-cleanup.md)、[精确结果](outputs/storage-retirement/20261103-aggressive-cleanup.json)和[存储说明](docs/operations/本地存储与历史测试载荷.md)为准。85个历史测试原包仅保留摘要退役后不能原样重放；另8个残缺包保留完整压缩载荷，恢复范围见存储说明。必要诊断和真实恢复资料各自保留。

设备备份集中在现用 `~/Library/Application Support/XFit/DeviceBackups/`，四个旧Documents入口已在完整数据与属性核对后移入其 `legacy-documents/`，不丢弃任何非缓存历史快照副本。后续资料继续进入现有目录，不自动重启已结束阶段。

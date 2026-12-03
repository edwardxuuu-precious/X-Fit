# 需求：渐强更名与前倾JR品牌图标及去顶部字标

- 需求 ID：`REQ-20261109-161853`
- 创建时间：`2026-11-09 16:18:53 +0800`
- 来源：用户直接请求
- 用户确认状态：`已确认`
- 用户确认时间：2026-11-09 本轮明确回复“确认”；16:18:53 为归档时间。随后附图纠正选型，范围继续有效。
- 用户确认摘要：`用户明确确认渐强更名、JR图标、全页去顶部字标及本地验证；随后附图纠正为前倾JR，以附图为唯一选型真源，不含手机安装、提交或发布。`
- 状态：`部分被取代`（显示名「渐强」与前倾 `JR` 图标条款已由 [REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md) 经用户明确确认替代为 `PeakEra`（初版暂定 `Upcrest`）与 Kinetic Stack 图标；去顶部字标与内部身份不变条款继续生效）
- 关联需求：REQ-20261018-175709、REQ-20261109-135548；显示名与图标条款已被 [REQ-20261202-081524](../2026-12-02/081524_upcrest-kinetic-stack-brand.md) 取代。
- 目标版本/阶段：渐强0.5.0 Build62已覆盖手机并完成数据回读；真机待本人验收，仍不含提交或发布。

## 用户原始需求

> 所有页面不要顶部闪电 XFIT。重新取名并明确立意与核心元素；选定“渐强”，立意“有依据地持续变强”，加入本人首字母JR。用户确认整套本地落地范围后附图说明“我选的是这个”。最终以本次附图的前倾JR为准，不使用此前误对应的圆融款。附件仅作为设计证据。

## 目标

- App对外显示名为“渐强”，使用本人附图JR形态替换图标及现用品牌资源。
- 去除所有自有页面顶部闪电字标及空占位，保留日期选择、设置和全部正常入口，原黑绿白主题继续生效。

## 非目标与边界

- Bundle ID、App Group、存储路径、偏好键、模型原始值、协议字段、历史事实、备份格式和兼容文件命名保持；不迁移数据，不改训练安排或偏好。
- 初始仅本地范围；用户后续明确“好的可以安装到手机上”，追加保留数据覆盖安装。仍不提交/tag/发布，不恢复暂停的真机自动化，不导入模拟器库到手机；正常无参数启动，云同步关闭。
- 保留选定的JR轮廓，不重新创作另一款。图像工具仅做已确认的色面整理，按App图标规格导出；原附图归档可核对。

## 当前事实

- 当前显示名为X-Fit，Info.plist、设置、分享扩展及少量提示/来源显示文案仍使用旧品牌。身份和持久化原始字段另有XFit命名，不属于显示更名范围。
- SprintBrand/SprintHomeBar仅用于四个Editorial主页；训练主页已去字标。饮食顶部日期按钮是实际功能，其他三处顶部没有真实操作。
- 根工作树含大量其他已授权任务的既有改动。本轮以当前文件作增量基线，隔离实现和构建，不从HEAD覆盖。
- 选型真源：artifacts/jianqiang-jr-brand/20261109/selected-jr-reference.png，SHA256 dbb21ac8c6aa57297fc1594a208deed513b35f2244076f1978b49156eb229bdd。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 显示品牌统一 | P1 | STATIC/BUILD/SIM-UI | 桌面显示名、设置、分享扩展和普通提示使用渐强；兼容身份不变 |
| AC-02 | 前倾JR选型正确 | P1 | ASSET/BUILD/SIM-UI | 使用最终附图形态，图标规格可构建，实际安装图标可核对；不误用圆融款 |
| AC-03 | 全页去顶部字标 | P1 | STATIC/SIM-UI | 五主页与二级页无顶部闪电XFIT，无遗留品牌空行；饮食日期与我的设置可达 |
| AC-04 | 视觉和可达性 | P1 | SIM-UI | 原主题/导航保持；正常与小屏最大辅助字号不重叠，实际操作至少44pt |
| AC-05 | 业务数据与身份守恒 | P0 | STATIC/BUILD/SIM-DATA | Bundle/AppGroup/存储/协议不变；正常主预览覆盖前备份，全部原字段/身份/关联/资源一致 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 需要用户决定的问题 | 用户决定 | 状态 |
|---|---|---|---|---|---|
| C-01 | 此前回复的款号与最终附图不一致 | 图标选型 | 以哪张为准 | 用户直接附图纠正；以附图前倾JR为唯一真源，原“第三款”序号不再作为选择依据 | 已决定 |
| C-02 | 旧X-Fit显示文案与渐强新品牌 | 显示层 | 是否变更内部身份 | 用户确认只更名显示和图标、数据存储身份保持；整体疾速极简不废弃 | 已决定 |

## 实现映射

设计合成：两个独立方案在删除无操作顶栏、饮食页面自持日期操作上收敛。采用A的本地显示文案与原状态直接复用，吸收B的真实内容断言和小屏大字验证；不为一次更名新增跨目标Brand抽象。独立交叉判断见artifacts/jianqiang-jr-brand/20261109/design-judgment.md。

| 需求/验收 ID | 代码或文档 | 测试 | 状态 |
|---|---|---|---|
| AC-01/03/04 | EditorialHomeViews、AppSettingsView、主App/分享扩展Info；BodyMeasurementsView、NotificationService、HealthKitService、ExerciseTerminologyService、DataExportService、ExternalExerciseCatalogView、ShareViewController的显示文字 | TrainingCoachUITests原五页用例；TrainingNavigationSettingsUITests正常与最大字号品牌工作流 | 本地已验证 |
| AC-02 | AppIcon、BrandMark、Logo的Contents.json及jr-jianqiang-v1.png；旧PNG移出资产集保留在previous-assets | 附图对照、1024 RGB资源、系统主屏截图、关于页截图 | 本地已验证 |
| AC-05 | 工程/Bundle/AppGroup/存储及备份格式保持；独立正常Debug模拟器包 | 两项现有备份兼容测试、源码身份比对、正常主预览覆盖及逐字段回读 | 本地已验证 |
| 全部 | README、需求档案及artifacts/jianqiang-jr-brand/20261109/validation.json | 指针与实际证据一致 | 本地已验证 |

## 分层验证

| AC ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 | 说明 |
|---|---|---|---|---|---|
| AC-01/02/03/04/05 / 静态及模拟器构建 | 品牌一致，身份兼容，实际资源可构建 | 独立测试构建及正常Debug预览构建通过；实际App和分享扩展显示名、bundle标识、Mach-O AppGroup及云关闭已核实 | PASS | artifacts/jianqiang-jr-brand/20261109/package.json、preview-build.log、source-manifest.json | 正常包0.5.0 Build61，保持主预览原build号；测试包沿工程默认Build43，截图不冒充设备版本 |
| AC-05 / 单元/服务 | 旧备份与计量兼容 | testJSONBackupImportsIntoEmptyDatabase与testLegacyBackupWithoutVolumeUnitDefaultsToKilogram两项通过 | PASS | normal.xcresult及normal-summary.json | 该bundle整体Failed，内含一项首轮UI失败；不称全套通过 |
| AC-01/03/04 / 正常原生UI | 五页、日期往返/未来禁录、设置关于可用 | 原五页用例及新增正常品牌工作流通过，44pt日程/切换/日期/关于入口保留断言 | PASS | normal.xcresult中的原五页方法；normal-complete.xcresult；normal-screens/ | 正常新工作流30.239秒；来源仅隔离fixture |
| AC-01/03/04 / 小屏最大辅助字号UI | 主要入口可滚动到达，无品牌行/新遮挡 | iPhone SE3最大辅助字号完整品牌工作流通过，截图已目视核对 | PASS | small.xcresult中最大字号方法；small-screens/ | small整体Failed，另一项主屏导航失败后独立修正复跑 |
| AC-02 / 系统主屏及图标 | 新显示名与所选前倾JR实际可见 | 独立主屏用例通过，截图已确认名称渐强和JR选型；关于页同图 | PASS | home-retry.xcresult、installed-home-icon.png、about-normal.png、artwork-manifest.json | 旧失败停在App Library，原测试仅向左划；有限条件右划修正，断言未放宽 |
| AC-05 / 主模拟器活动AppGroup | 原字段/身份/关联/资源保持 | 25类3061条逐字段哈希一致，资源0项保持；实际进程打开同一AppGroup store，正常启动无测试参数 | PASS | main-before/、main-install-readback.json、final-preview-readback.json、main-preview.png | 手机只读副本时间2026-11-09 12:22:44 +0800；手机写入0，非实时同步 |
| AC-01—05 / 通用iPhoneOS构建及iOS17运行时 | 对应环境实际验证 | 本轮未执行 | NOT_RUN | validation.json | 最低部署目标17不替代17运行时验证；未进入阶段固化 |
| AC-01—05 / 真机覆盖安装/自动化/活动数据库 | 设备实际验证 | 本轮未执行 | NOT_RUN | validation.json | 未安装手机；禁止卸载或清容器 |
| AC-01—05 / 真人体验验收 | 用户在新原生界面确认体验 | 本轮未执行 | NOT_RUN | 本需求 | 不称已验收或阶段GO |

## 已执行动作

- 完成选型纠正回读、范围确认归档与当前源码/配置只读检查，保存现有六个归属文件增量基线。
- 完成两套独立设计及交叉判断，单一代码owner隔离实现，Coordinator按当前dirty基线串行合并；指定显示文案与四处顶栏更新，训练/数据服务语义保持。
- 内置imagegen仅整理选定附图色面，sips仅做规格导出；三份新PNG为同一1024 RGB图，无透明通道。旧三图保留在previous-assets，移出资产集后无本轮unassigned-child警告。
- 新增触控检查揭示原日程14.333pt、进展切换18pt AX范围；在原44pt标签框内明确contentShape后保留原断言复跑通过。关于标签同样明确44pt范围，没有删除断言或改导航/状态。
- 正常与小屏最大字号品牌工作流、原五页用例、两项备份兼容测试及主屏图标用例均有定向通过证据。所有早期失败bundle保留，具体方法/结果见validation.json。
- 两轮独立源码复核无新增阻断项、新注释0。主预览覆盖前完整备份及签名核验，独立正常安装包覆盖后核实实际二进制、活动store和业务守恒；未提交、发布或安装手机。

## 结果与遗留项

- 当前可用结果：主模拟器已显示渐强，采用最终附图前倾JR；四处品牌顶栏及空占位已移除，功能日期/设置入口保留。正常运行与业务守恒通过，原生截图和机器证据集中于artifacts/jianqiang-jr-brand/20261109/validation.json。
- 后续已完成手机覆盖安装、正常启动及数据守恒。剩余完整分层测试、iOS17运行时与真人体验；暂停的设备XCTest未恢复，stageGO=false。


## 后续手机体验安装授权

- 用户本轮明确“好的可以安装到手机上”，授权将已选前倾JR、渐强更名及当前已确认组合版本覆盖手机；本次scope基于本轮真实授权，不复用旧安装授权。
- 采用统一device入口及安装前完整备份、签名/权限/冻结源/资源D04B绑定，安装后全字段/关联/资源/偏好核对。暂停的完整真机XCTest不恢复；未执行的完整分层验证继续列未完成，不标GO。
- 阶段计划：docs/releases/0.5.0/2026-11-09-jianqiang62/阶段固化测试计划.md。当前手机只读回读61；完整备份时手机已锁屏，安装未开始，等待本人解锁期间继续签名准备。
- 安装前独立Release62构建与实际包门PASS，468冻结输入中422生产项与已审JR版本一致；根目录后续8项动作详情变更明确排除。手机仍锁屏，完整备份/安装/守恒待执行，当前安装数0。证据：artifacts/jianqiang-jr-brand/20261109/phone-install/result.json。

## 2026-11-09 手机体验安装回读

- 依据后续明确安装授权，已作为冻结组合候选保数据覆盖至渐强0.5.0 Build62，正常启动及活动库回读通过。安装授权与完整结果集中见[品牌需求](161853_jianqiang-jr-brand.md)及artifacts/jianqiang-jr-brand/20261109/phone-install/result.json。
- 全25类3061条原业务字段、身份、关系、持久资源和偏好一致；暂停的真机XCTest未运行，人验待本人确认，未标阶段GO。原本地阶段记录保留其当时范围。

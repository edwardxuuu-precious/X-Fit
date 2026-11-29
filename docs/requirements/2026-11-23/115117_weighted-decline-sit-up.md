# 需求：负重仰卧起坐下斜凳图示、说明和今日计划备注

- 需求 ID：`REQ-20261123-115117`
- 创建与确认记录：2026-11-23 11:51:17 +0800
- 用户确认：本人在本聊天确认凳型、举片动作、说明和配图、11/23 手机计划备注。
- 2026-11-23 追加确认：本人授权保留训练数据覆盖安装，并要求在手机个人动作库打开原「负重仰卧起坐」，核对新图和说明。
- 本人追加授权本次复用手机 Build 83 的 Release 程序，仅换已校验图文并重签。
- 并行发布任务转达本人确认的设备写入顺序。首页日期标记先装，其次备注与弹力带合并版、PR 余力版。本次图文排在三项之后，以那时的实装 Release 为底座。
- 状态：`真机待验收`
- 关联需求：[当前周计划](075349_confirmed-lower-week-phone.md)、[动作教学](../2026-11-18/203903_exercise-instructions.md)、[全库配图](../2026-11-05/081618_exercise-artwork-complete.md)

## 用户原始需求

> 确认，按照片里的下斜凳更新负重仰卧起坐的说明和配图，起身时把杠铃片举过头，下去时收回胸口。今天手机计划里的备注也一起改。

来源为本人确认和本人拍摄的器械照片 `50d26c9d01663e6ec396995cb274a15f.jpg`。

## 目标

- 用实际下斜凳、腿部滚垫和举片轨迹更新原「负重仰卧起坐」的说明及离线图示。在计划、训练、个人动作目录验证。
- 手机 11/23 课次中，目标动作原备注首句「双手胸前抱一片。」拟改为「在带腿部滚垫的下斜凳上，双手持杠铃片。起身时举过头，回落时收回胸口。」

## 非目标与边界

- 原动作 UUID 为 `32A4B251-B931-49DB-9891-F72ADDCF87D2`。组次、剂量、其他日程、偏好和已完成组在保护范围内。设备数据写入限 App 提供的计划编辑入口。覆盖安装另属版本交付。

## 当前事实

- 仓库随包资源原为垫上胸前持片，旧说明还限制配重片举过脸。目标个人动作的「负重片」器械匹配键和 kg 计量适用。手机活动库没有此动作的自定义教学覆盖。
- 11/23 手机 App Group 只读副本显示「下肢前链＋核心」日程 `0747BF64-7548-4461-B205-A4DD038C195F` 与关联实际 `4C4B22AF-12EE-4992-98B1-C2C758C9A24A` 均为 `completed`。目标项有 4 个计划组和原备注。原计划采用 `TP-20261117-10`。

## 验收标准

| ID | 可检查结果 | 优先级 | 验证层 | 预期结果 |
|---|---|---|---|---|
| AC-01 | 原动作的图和文字符合本人做法 | P0 | RESOURCE/UNIT | 原 UUID 载入新图和新文案。看得到滚垫、下斜凳、低位胸前持片、高位举片过头 |
| AC-02 | 计划、训练和个人动作目录可打开同一说明 | P0 | SIM-UI | 原动作三处准确显示，返回训练时组输入原值可读 |
| AC-03 | 手机已保存计划备注更正 | P0 | DEVICE-DATA | 写前校验课次资格，写后回读精确备注和其余数据守恒 |
| AC-04 | 覆盖安装且原训练数据保全，手机动作库可查看新版图文 | P0 | DEVICE-DATA/DEVICE-UI | 实读候选版本、原会话和组记录逐字段核对，在实装 App 的个人动作说明里观察两姿势、下斜凳与配套文字 |

## 冲突与用户决定

| ID | 冲突双方 | 影响 | 用户决定及状态 |
|---|---|---|---|
| C-01 | 旧的胸前持片说明与本人的下斜凳举片动作 | 原动作图示和说明 | 确认采用照片与动作轨迹 |
| C-02 | 手机课次已完成，App 把计划编辑限定在尚未开始的课次 | 今日手机计划备注 | 用户确认的范围是计划备注，当前课次不具备编辑资格 |

## 实现映射

| ID | 代码或资源 | 状态 |
|---|---|---|
| AC-01 | `ExerciseTechniqueCatalog.json` 个人动作指南，`ExerciseArtwork-weighted-sit-up.imageset/artwork.png` | 已更新，原动作 UUID 和名称加载对应图位，打包核对通过 |
| AC-02 | 现有计划、训练详情和个人动作目录共用资源 | 独立模拟器启动迁移受阻 |
| AC-03 | `ScheduledPlanEditService.editableSchedule`、`ScheduleService.validateUnstarted` | 已完成课次受保护，手机备注未改 |

## 分层验证

| ID / 层级 | 预期结果 | 实际结果 | 状态 | 证据 |
|---|---|---|---|---|
| AC-01 / 静态及随包资源 | 正确器械和两种姿势，透明 PNG | 两个位置目视通过。说明 JSON 与验证包字节相等，Xcode 编译的 Assets.car 含指定图位 384×384、3x、非不透明条目 | PASS | `ExerciseArtwork-weighted-sit-up.imageset/artwork.png`，`/tmp/xfit-decline-situp.DdUJKR/bundled-assets-info.json` |
| AC-02 / Simulator UI | 目标动作在三个入口实际展示 | 定向构建已中断。用已构建的模拟器版和本次资源组装预览，独立模拟器停在启动数据迁移，窗口访问超时 | BLOCKED_ENV | `/tmp/xfit-decline-situp.DdUJKR/validation.log`，CoreSimulator `Waiting on Data Migration` |
| AC-03 / 活动 App Group 只读 | 课次状态和现有备注可核对 | 日程与关联实际均为已完成，实际完成于 11/23 10:20:15。原备注回读成功 | PASS | `/tmp/xfit-decline-situp.DdUJKR/phone-before-copy.json`，`quick_check=ok` |
| AC-03 / 手机计划备注落地 | 正式入口更新并回读 | 已完成计划不可编辑 | BLOCKED_ENV | `ScheduledPlanEditService.swift`、`ScheduleService.swift` |

## 已执行动作

- 读取本地资源、同期计划与手机 App Group 只读副本。落实一条原动作指南和一个离线图示。
- 使用内置 ImageGen。器械参考为用户照片，风格参考为原随包图。本地随包资源为产出图的 384×384 透明版本。

## 结果与遗留项

- 首轮本地动作图文已更新，完成静态检查和 Xcode 随包资源校验。计划、训练的模拟器入口验证仍受此前启动迁移阻塞。11/23 手机课次已经完成，原计划备注保留。
- 覆盖安装与手机检查见[阶段固化测试计划](../../releases/0.5.0/2026-11-23-weighted-sit-up-phone/阶段固化测试计划.md)。已启动其它候选装机流程，当前先完成可独立推进的验证。
- 核对 PR 余力版实装 Build 87 的签名包和冻结源码后，生成原程序逐字节相等的 Build 88 图文重签包。等待所有前序设备改动完成并明确交接。
- 11/23 确认前序会话已归档、设备 Build 87 并解锁后，按本人授权覆盖安装一次 Build 88。实机正常启动并读回 `0.5.0 (88)`。安装前后 25 表 3,469 条业务记录、76 条训练会话、1,898 条训练组、106 条日程、9 张照片与 App 设置逐项一致。[守恒回执](</Users/edward/Library/Application Support/XFit/DeviceBackups/20261123-weighted-situp-phone88.dkT9CQhJ/full-data-conservation.json>)
- 16:35 在手机镜像中从「添加训练动作」个人动作库打开「负重仰卧起坐」的「怎么做和注意事项」。页面显示带滚垫的下斜凳双姿势插图，三步说明明确写到起身时举片到头顶上方、回落时收回胸口。本次指定的真机展示核验通过。

## 图示生成提示词

> Use case: scientific-educational. Create one transparent square exercise pictogram with two examples of the same movement, for the Chinese X-Fit exercise card at 384x384. Reference image 1 is the user's exact equipment: isolate its sloping black padded sit-up deck, small black pad at the low end, short steel frame, and two pairs of cylindrical black leg rollers at the elevated end. Ignore everything else in its gym photo. Reference image 2 is the existing app style only: match the smooth graphite-black featureless 3D mannequin, subtle rim and contour lighting, restrained gray/silver hardware, and one easily seen silver weight plate with a vivid lime ring. Draw two clean, complete, side-on three-quarter depictions arranged one above the other with clear spacing, equal scale, and both benches sloping from the elevated roller end on the left to the low head end on the right. Same leg position and same exact bench in both panels. Feet/ankles secured under the rollers on the elevated left end, knees bent, hips on the bench. Upper pose (bottom of sit-up): back supported by the descending pad, head at the low right end, elbows bent and both hands holding a single round barbell weight plate at the center of the chest. Lower pose (top of sit-up): the mannequin sits up on the same bench with leg setup and hips preserved, torso raised, with both hands holding the same one plate directly above the crown of the head, visibly separated from the head and well above eye level. Show the two load endpoints clearly even in a small app thumbnail. The bench and the feet are visible in each pose. Realistic joints and contact, one plate per pose, plausible grip on opposite edges. Clean true alpha background, no visible floor, no text, no captions, no panels, no arrows or other items. Fill the square with the two subjects with modest margins.

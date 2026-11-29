# X-Fit 阶段测试摘要

- Run ID：`20261117-single-session-final`
- 模式：`non-device`
- 时间：`2026-11-17 14:28:59 +0800`
- 仓库：`/Users/edward/Documents/Fitness App`
- Xcode 工程：`/Users/edward/Library/Application Support/XFit/DeviceBackups/20261117-single-session72/source/FitnessApp.xcodeproj`
- Git：`main / cf208f5`
- Artifacts：`/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final`

| Gate | 状态 | 检查 | 证据/说明 |
|---|---|---|---|
| N01 | PASS | Git diff 空白与冲突标记检查 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N01.log` |
| N02 | PASS | Xcode 工程与 Scheme 可读 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N02.log` |
| N03 | PASS | 器械识别后端全量测试 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N03.log` |
| N03B | PASS | Mac 餐食交换安全测试 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N03B.log` |
| N04 | PASS | Simulator App 构建 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N04.log` |
| N05 | PASS | Simulator 全量单元测试 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N05.log` |
| N06 | FAIL | Simulator 全量 UI 测试 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N06.log (exit=65)` |
| N07 | PASS | 通用 iPhoneOS Release 无签名构建 | `/Users/edward/Documents/Fitness App/artifacts/single-session/20261117-093622/non-device-final/N07.log` |

## 判定边界

- 任一 FAIL 均阻断 GO。
- 真机必测项 NOT_RUN、BLOCKED_ENV 或 BLOCKED_HUMAN 时，阶段只能是 PARTIAL/BLOCKED。
- 构建、Simulator、覆盖安装、真机 XCTest、活动数据库回读和真人验收不得互相替代。

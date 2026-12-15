---
generated_from_state_version: 8
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-15T12:21:49.587Z
- 摘要: 已按确认的 Shape 完成 V2 签名全量替换与设备注册流程：8/8 验收项通过，analyze/format/全量 1372 测试均通过，lib 无 V1 签名残留。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | 新增 POST /api/v2/devices 设备注册接口：请求体为紧凑 JSON {"platform":"android","app_version":"official","app_version_number":"1.9.44"}；请求头包含 X-JD-Key: zgderkluz0、X-JD-Ts、X-JD-Nonce、X-JD-Sign，不包含 X-JD-Device 与 jdsignature；X-JD-Sign 按 apiSignV2 对 8 段 canonical（末段为 API_KEY_ID）计算。 | device_registration_service.dart 发送 POST /api/v2/devices，body 为紧凑 JSON {"platform":"android","app_version":"official","app_version_number":"1.9.44"}；SignatureInterceptor 对 registrationKey 请求注入 X-JD-Key=zgderkluz0、X-JD-Ts、X-JD-Nonce、X-JD-Sign，不注入 X-JD-Device/jdsignature；signature_test 断言 apiSignV2 对 8 段 canonical（末段 zgderkluz0）输出文档向量，device_registration_test 断言请求头/体/无业务头与无 V1 头。 |
| A2 | passed | brief.md | 应用启动时先检查持久化的 device_id 与 device_secret：任一缺失时先调用设备注册并持久化返回的配对凭据，再请求 /api/v1/startup；两者均存在时不重复注册直接启动；注册失败不继续启动请求，可重试错误按既有候选线路与启动失败重试流程处理。 | StartupProvider.load 在 fetchStartup 前调用 StartupDeviceBootstrap.ensureDeviceRegistered；StartupApiClient.ensureDeviceRegistered 读取持久化凭据，任一缺失时调用 DeviceRegistrationService.ensureRegistered 注册并持久化后再发 startup；已有完整凭据跳过注册。device_registration_test 覆盖先注册后 startup、已有凭据仅 startup、注册失败不继续 startup 且不可重试、注册连接错误按候选域名轮换后成功。 |
| A3 | passed | brief.md | 所有业务请求统一携带 V2 签名头 X-JD-Device、X-JD-Ts、X-JD-Nonce、X-JD-Sign（HMAC-SHA256，密钥 device_secret），不再发送 jdsignature；canonical 为 8 段以 \n 连接（JD2、大写 METHOD、URI path、原始 query、BODY_HASH、秒级 TS、24 位 NONCE、device_id），末尾无换行；无体/JSON/字节体/FormData 的 BODY_HASH 规则分别符合 SHA256("")、SHA256(body)、SHA256(body)、"UNSIGNED"。 | SignatureInterceptor 对业务请求按 cachedCredentials 注入 X-JD-Device/X-JD-Ts/X-JD-Nonce/X-JD-Sign（HMAC-SHA256），不再注入 V1 头；JdSignature.canonical 固定 8 段 \n 连接且无末尾换行；JdSignature.bodyHash 覆盖 null→空摘要、FormData→UNSIGNED、字节/字符串/JSON 对象→SHA256 实际字节；signature_v2_test 覆盖 GET/POST JSON/FormData/中文与空格 query 编码签名以及无凭据不回退 V1。 |
| A4 | passed | brief.md | V2 算法与测试向量符合文档：设备注册向量（ts=1760000000、nonce=AbCdEfGhIjKlMnOpQrStUvWx、示例 body）签名为 deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7；业务向量（GET /api/v1/startup 与示例 query/device_id/device_secret）签名为 720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff；nonce 为 24 位 [A-Za-z0-9] 且每次请求不同。 | signature_test 与 signature_v2_test 断言文档测试向量：设备注册签名 deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7、业务 GET /api/v1/startup 签名 720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff；nonce 测试断言 24 位 [A-Za-z0-9] 且两次不同。 |
| A5 | passed | brief.md | 签名错误恢复：收到 ClockSkew 时按 data.server_time 更新本地 clock_offset 并用新时间戳重签重试一次；收到 DeviceExpired 或 InvalidSignature 时清除本地设备凭据、重新调用设备注册并重试一次；同一请求最多自动重试一次（apiV2Retried 标记），重试后仍失败向上抛出；InvalidAppKey 不触发设备清除/重注册。 | SignatureInterceptor.onResponse/onError 对 ClockSkew 读取 data.server_time 更新 ApiV2Clock.offsetSeconds 后重试一次；对 DeviceExpired/InvalidSignature 清除凭据并 refreshDevice 重新注册后重试一次；extra 标记 apiV2Retried 防循环，重试后仍失败抛出；InvalidAppKey 不在重试 action 内。signature_v2_test 覆盖 ClockSkew 时间戳变化与偏移更新、DeviceExpired/InvalidSignature 重注册与只重试一次、InvalidAppKey 不重注册、FormData 重试克隆、经 ResponseInterceptor 重试成功。 |
| A6 | passed | brief.md | 设备凭据持久化：device_id 与 device_secret 成对写入现有安全存储（device_secret 加密保存），重新初始化客户端后可读回复用以签名；任一缺失按未注册处理；清除时成对删除。 | SecureDeviceCredentialRepository 通过 SecureValueStore 成对读写 key_device_id/key_device_secret，device_secret 加密保存，read 任一缺失或为空返回 null，clear 成对删除并带内存缓存；signature_auth_interceptor_test 验证新实例可读回及清除后为 null；device_credentials.dart 含异常降级。 |
| A7 | passed | brief.md | 既有行为不回归：Bearer 鉴权注入、accept-language/connection 通用头、响应解包与鉴权错误处理、FormData 表单请求、启动候选域名轮换与失败重试、登录验证码错误识别均保持既有表现；仓库中不再存在 V1 签名实现与 jdsignature 注入。 | 全量 1372 测试通过，覆盖 Bearer [REDACTED] 测试）、accept-language/connection 头、响应解包与鉴权错误、FormData 表单、启动域名轮换与失败重试、登录验证码错误识别；grep lib 中 jdsignature/lpw6vgqzsp/71cf27bb 为 0 处，V1 实现已删除，api-reference.md 同步更新为 V2 头说明。 |
| A8 | passed | brief.md | flutter analyze --no-pub 零告警、dart format --output=none --set-exit-if-changed lib test 无差异，相关及全量测试通过。 | 复跑 flutter analyze --no-pub 输出 No issues found；dart format --output=none --set-exit-if-changed lib test 输出 0 changed；全量 flutter test --no-pub 通过 1372 项，聚焦测试 63 项与核心 31 项均通过。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 |
| --- | --- | --- |
| flutter analyze --no-pub | passed | Analyzing Jdb_Flutter... No issues found! (ran in 2.9s) |
| dart format --output=none --set-exit-if-changed lib test | passed | Formatted 452 files (0 changed) in 0.61 seconds. |
| flutter test --no-pub (全量) | passed | All tests passed! (+1372) in 00:33 |
| 聚焦测试：V2签名/设备注册/网络/启动 | passed | 63 tests passed（device_registration_test、signature_v2_test、signature_test、signature_auth_interceptor_test、api_client_test、startup_api_client_test、startup_provider_test、startup features） |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- flutter analyze --no-pub: passed — Analyzing Jdb_Flutter... No issues found! (ran in 2.9s)
- dart format --output=none --set-exit-if-changed lib test: passed — Formatted 452 files (0 changed) in 0.61 seconds.
- flutter test --no-pub (全量): passed — All tests passed! (+1372) in 00:33
- 聚焦测试：V2签名/设备注册/网络/启动: passed — 63 tests passed（device_registration_test、signature_v2_test、signature_test、signature_auth_interceptor_test、api_client_test、startup_api_client_test、startup_provider_test、startup features）
- 已知限制: 未在真机/模拟器执行设备注册与业务接口联调；签名与服务端互通由文档测试向量及本地 FakeAdapter 测试覆盖。
- 已知限制: 未运行 Android 构建（遵循仓库默认不执行 pub get 约束）。

## 阻塞项

_无。_

## 风险与跳过的工作

- 未在真机/模拟器执行真实设备注册与业务接口联调；服务端签名互通依赖文档测试向量与本地 FakeAdapter 测试。
- 未执行 Android 构建与 pub get（按仓库约束使用 --no-pub）。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 已按确认的 Shape 完成 V2 签名全量替换与设备注册流程：8/8 验收项通过，analyze/format/全量 1372 测试均通过，lib 无 V1 签名残留。 | 2026-12-15T12:21:49.587Z |



## 结论

已按确认的 Shape 完成 V2 签名全量替换与设备注册流程：8/8 验收项通过，analyze/format/全量 1372 测试均通过，lib 无 V1 签名残留。

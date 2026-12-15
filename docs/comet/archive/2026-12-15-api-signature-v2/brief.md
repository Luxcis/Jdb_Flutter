# 目标

将 JavDB API 请求签名从 V1（`jdsignature`）全量升级到 V2：

1. 新增设备注册流程：应用启动时先检查持久化数据中是否同时存在 `device_id` 与 `device_secret`；缺失时调用 `POST /api/v2/devices` 注册设备，并将返回的 `device_id`、`device_secret` 配对持久化后再继续启动请求。
2. 全量替换 V1 签名：所有业务请求统一使用 V2 签名头（`X-JD-Device` / `X-JD-Ts` / `X-JD-Nonce` / `X-JD-Sign`），不再生成或发送 `jdsignature`。
3. 区分两套签名方式：设备注册使用内置 `API_KEY_ID` + `apiSignV2`（两级加盐 SHA-256）及 `X-JD-Key` 头；业务请求使用 `device_secret` + HMAC-SHA256 及 `X-JD-Device` 头，两套请求头与算法不可混用。
4. 覆盖签名相关的错误恢复：`ClockSkew` 校正时钟偏移后重试，`DeviceExpired`/`InvalidSignature` 清除设备凭据、重新注册后重试，同一请求最多自动重试一次。

# 范围

## 目录结构

### 新建

- `lib/core/network/device_credentials.dart` — `DeviceCredentials` 与 `DeviceCredentialRepository`：通过现有 `SecureValueStore` 成对持久化 `device_id`/`device_secret`（安全存储加密保存 secret），提供带内存缓存的读取、保存与成对清除；任一缺失视为未注册。
- `lib/core/network/device_registration_service.dart` — 设备注册服务：构造紧凑 JSON 请求体调用 `POST /api/v2/devices`，以注册专用请求头签名，解析并持久化返回的 `device_id`/`device_secret`，处理并发注册去重与强制刷新。
- `lib/core/network/signature.dart`（重写 V1 实现为 V2）— V2 常量与算法：`API_KEY_ID`、`SALT_T1`/`SALT_T2`、`apiSignV2`、HMAC-SHA256 业务签名、8 段规范化字符串、body hash（空体/字节体/FormData）、24 位 nonce、秒级时间戳与 `ApiV2Clock` 时钟偏移。
- `test/core/network/device_registration_test.dart` — 设备注册请求契约、注册签名、响应持久化、已有凭据跳过注册、启动时先注册后启动、注册失败重试。
- `test/core/network/signature_v2_test.dart` — V2 规范化字符串、body hash、签名向量、业务请求头、错误重试（`ClockSkew`/`DeviceExpired`/`InvalidSignature`）、FormData 请求与安全存储持久化。

### 修改

- `lib/core/network/interceptors/signature_interceptor.dart` — 移除 V1 `jdsignature` 注入；按请求类型注入 V2 业务签名头或设备注册签名头；实现 `ClockSkew`/`DeviceExpired`/`InvalidSignature` 自动重试一次（通过 `apiV2Retried` 标记防循环）。
- `lib/core/network/endpoints.dart` — 新增 `devices = '/api/v2/devices'`。
- `lib/core/network/api_exception.dart` — 新增 `ClockSkew`、`DeviceExpired`、`InvalidAppKey` action 常量。
- `lib/core/network/startup_api_client.dart` — 接入设备凭据仓库、注册服务与签名拦截器；实现启动前 `ensureDeviceRegistered()`（缺失则注册并持久化，已有则跳过）。
- `lib/core/providers/startup_provider.dart` — 启动加载先确保设备已注册，再请求 `/api/v1/startup`；注册失败的连接/超时类错误沿用候选域名轮换，最终失败进入既有启动失败与重试流程。
- `lib/core/network/api_client.dart` — `create` 支持注入共享的设备凭据仓库与时钟，业务 Dio 使用 V2 签名拦截器。
- `lib/core/storage/storage_keys.dart` — 新增设备凭据存储键（`key_device_id`、`key_device_secret`）。
- `lib/main.dart` — 共享安全存储、设备凭据仓库与 `ApiV2Clock`，并注入启动客户端与业务客户端。
- `docs/main/api/api-reference.md` — 更新请求签名头说明为 V2 并去除 `jdsignature` 描述（如有）。
- `test/core/network/signature_test.dart`、`test/core/network/interceptors/signature_auth_interceptor_test.dart`、`test/core/network/api_client_test.dart`、`test/core/network/startup_api_client_test.dart` — 更新为 V2 断言并移除 V1 测试。

### 明确不建

- 不新增第三方加密/签名依赖，复用现有 `crypto`、`dio` 与 `flutter_secure_storage`。
- 不新增独立的设备注册页面、弹窗或用户可见设置项。
- 不保留 V1 `jdsignature` 兼容发送分支。
- 不修改各业务接口的路径、业务参数与响应结构。

## Source coverage

覆盖边界：用户提供的两份接口签名升级资料全部内容——`docs/main/security/signature_v2/JDB_V2接口签名文档.md`（§1–§8）与 `docs/main/security/signature_v2/jdb_sign_v2.py`（模块说明、常量、签名函数、设备注册、业务调用示例与本地设备文件读写示例），以及用户消息中的三项要求。历史 V1 文档 `docs/main/security/signature/ALGORITHM.md` 仅作被替换对象参考，不作为保留需求来源。

| Source item and location | Read status | Content to preserve | Spec location | Acceptance ID | Coverage status | Reason or replacement |
| --- | --- | --- | --- | --- | --- | --- |
| S1 用户消息 · 要求 1 | complete | 新增 `/api/v2/devices` 设备注册；启动时判断持久化是否存在 `device_id`/`device_secret`，不存在先注册并持久化 | specs/api-signature-v2/spec.md「启动时设备注册流程」「设备注册接口」 | A1、A2、A6 | covered | 当前需求 |
| S2 用户消息 · 要求 2 | complete | V2 签名方法全量替换 V1 | specs/api-signature-v2/spec.md「业务请求 V2 签名」「接口改造范围」 | A3、A7 | covered | 当前需求 |
| S3 用户消息 · 要求 3 | complete | 设备注册签名方式与其他接口不同，需区分 | specs/api-signature-v2/spec.md「两套签名方式对照」 | A1、A3 | covered | 当前需求 |
| S4 文档 §1 概述：两阶段模型与拓扑 | complete | 设备注册用内置 Key ID + `apiSignV2`；业务请求用 `device_secret` + HMAC-SHA256；时间戳需支持时钟偏移 | specs/api-signature-v2/spec.md「概述」「两套签名方式对照」「错误处理与重试」 | A1、A3、A5 | covered | 当前需求 |
| S5 文档 §2.1 内置 Key ID | complete | `API_KEY_ID = "zgderkluz0"` | specs/api-signature-v2/spec.md「常量与算法」 | A1、A4 | covered | 当前需求 |
| S6 文档 §2.2 `apiSignV2` 算法与盐表 | complete | 64 字节 `SALT_T1`/`SALT_T2` 按原始字节拼接；`h1=SHA256(T1||msg)`，`sign=hex(SHA256(T2||h1))`；小写 64 位 hex | specs/api-signature-v2/spec.md「常量与算法」 | A1、A4 | covered | 当前需求 |
| S7 文档 §2.3 业务 HMAC-SHA256 | complete | `key=UTF8(device_secret)`、`msg=UTF8(canonical)`，输出小写 64 位 hex | specs/api-signature-v2/spec.md「常量与算法」 | A3、A4 | covered | 当前需求 |
| S8 文档 §2.4 摘要与空内容摘要 | complete | 统一 SHA-256 小写 hex；空内容摘要 `e3b0c442...b855` | specs/api-signature-v2/spec.md「BODY_HASH 规则」 | A3、A4 | covered | 当前需求 |
| S9 文档 §2.5 Nonce | complete | 24 位，字符集 `A-Za-z0-9`，安全随机，每请求重新生成 | specs/api-signature-v2/spec.md「常量与算法」 | A3、A4 | covered | 当前需求 |
| S10 文档 §2.6 时间戳与时钟偏移 | complete | Unix 秒级字符串；`ts = 本机秒 + clock_offset`；初始 0，`ClockSkew` 时按 `data.server_time` 更新 | specs/api-signature-v2/spec.md「时间戳与时钟偏移」「错误处理与重试」 | A3、A5 | covered | 当前需求 |
| S11 文档 §3 / §3.1 规范化字符串与字段表 | complete | 固定 8 段以 `\n` 连接：`JD2`、方法大写、PATH、QUERY、BODY_HASH、TS、NONCE、DEVICE_OR_KEY；业务为 `device_id`，注册为 `API_KEY_ID` | specs/api-signature-v2/spec.md「规范化字符串」 | A1、A3、A4 | covered | 当前需求 |
| S12 文档 §3.2 BODY_HASH 规则 | complete | 无体 `SHA256("")`；字节体 `SHA256(body_bytes)`；`FormData` 固定 `"UNSIGNED"` | specs/api-signature-v2/spec.md「BODY_HASH 规则」 | A3、A4、A7 | covered | 当前需求 |
| S13 文档 §3.3 路径与查询串约定 | complete | PATH 为 URL path 原样；QUERY 为 `?` 后原始查询串（顺序/编码不变），无参数为空串，且与真实请求一致 | specs/api-signature-v2/spec.md「PATH 与 QUERY 约定」 | A3 | covered | 当前需求 |
| S14 文档 §4.1 设备注册请求 | complete | `POST /api/v2/devices`，紧凑 JSON `{"platform":"android","app_version":"official","app_version_number":"1.9.44"}`，头 `X-JD-Key`/`X-JD-Ts`/`X-JD-Nonce`/`X-JD-Sign`，canonical 固定路径与空 query | specs/api-signature-v2/spec.md「设备注册接口」「设备注册签名」 | A1 | covered | 当前需求 |
| S15 文档 §4.1 设备注册响应与持久化 | complete | 成功返回 `device_id`、`device_secret`、`server_time`；`device_id` 格式 `zgderkluz0.<24位随机串>`、`device_secret` 64 位 hex；成对保存且 secret 加密存储 | specs/api-signature-v2/spec.md「设备注册接口」「设备凭据持久化」 | A2、A6 | covered | 当前需求 |
| S16 文档 §4.2 业务请求头 | complete | `X-JD-Device`/`X-JD-Ts`/`X-JD-Nonce`/`X-JD-Sign`；canonical 使用 `device_id`；不再使用 V1 `jdsignature` | specs/api-signature-v2/spec.md「业务请求 V2 签名」 | A3、A7 | covered | 当前需求（沿用既有通用头与 `accept-language` 约定） |
| S17 文档 §4.2 通用请求头与 startup 示例 | complete | 保留 `Accept`/`accept-language`/`connection`/`authorization` 既有行为；`/api/v1/startup` 必须带非空 `app_channel` 等既有参数 | specs/api-signature-v2/spec.md「业务请求 V2 签名」「既有行为不变量」 | A7 | covered | 当前需求（不改变既有查询参数与鉴权头） |
| S18 文档 §5 错误处理表 | complete | `ClockSkew` 更新偏移重签重试；`DeviceExpired` 清除设备、重新注册后重试；`InvalidSignature`（含设备密钥错误）清除设备、重新注册后重试；`InvalidAppKey` 不视作设备失效 | specs/api-signature-v2/spec.md「错误处理与重试」 | A5 | covered | 当前需求 |
| S19 文档 §5 重试约束 | complete | 同一请求最多自动重试 1 次，使用 `apiV2Retried` 标记避免死循环；重试后仍失败向上抛出 | specs/api-signature-v2/spec.md「错误处理与重试」 | A5 | covered | 当前需求 |
| S20 文档 §6.1 设备注册测试向量 | complete | `ts=1760000000`、`nonce=AbCdEfGhIjKlMnOpQrStUvWx`、给定 body、`key_id=zgderkluz0` 时 `X-JD-Sign=deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7` | specs/api-signature-v2/spec.md「测试要求」 | A4 | covered | 当前需求 |
| S21 文档 §6.2 业务接口测试向量 | complete | 给定 GET `/api/v1/startup`、query、device_id/device_secret/ts/nonce 时 `X-JD-Sign=720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff` | specs/api-signature-v2/spec.md「测试要求」 | A4 | covered | 当前需求 |
| S22 文档 §7 参考实现（Python） | complete | 与 §2–§5 一致的签名、注册、业务调用与错误处理流程 | specs/api-signature-v2/spec.md 全篇 | A1–A5 | covered | 当前需求（实现语义已由前述条目拆分覆盖，不复制脚本代码） |
| S23 文档 §8 实现要点清单 1–8 | complete | canonical 8 段无末尾换行；UTF-8 与小写 hex；PATH/QUERY 原样；body hash 三分支；注册与业务头/算法不可混用；秒级时间与时钟偏移；错误清理重注册重试一次；每请求新 nonce | specs/api-signature-v2/spec.md「实现要点」 | A1、A3、A4、A5 | covered | 当前需求 |
| S24 脚本模块说明与常量 | complete | 指出 `libsecurity.so` 两级加盐算法用于注册 bootstrap；`ApiSigner` 业务签名与字段来源；`SALT_T1`/`SALT_T2`/`API_KEY_ID`/UA/版本常量与文档一致 | specs/api-signature-v2/spec.md「常量与算法」「设备注册签名」 | A1、A3、A4 | covered | 当前需求（UA 沿用项目现有网络默认，不强制覆写） |
| S25 脚本 `api_sign_v2`/`make_nonce`/`_body_hash`/`build_canonical`/`sign_request` | complete | 与文档算法一致；`_api_path` 对 `/api/...` 开头路径原样返回；业务头四件套与 HMAC 生成 | specs/api-signature-v2/spec.md「规范化字符串」「业务请求 V2 签名」 | A3、A4 | covered | 当前需求 |
| S26 脚本 `register_device` 与 `get_startup` | complete | 注册请求 body/头/签名、成功判定 `success == 1`、响应取 `data`；startup 业务签名调用方式 | specs/api-signature-v2/spec.md「设备注册接口」「业务请求 V2 签名」 | A1、A2、A3 | covered | 当前需求 |
| S27 脚本 `main` 的 device.json 持久化与 `--no-register` | complete | 持久化设备凭据，存在时复用、缺失时重新注册的语义 | specs/api-signature-v2/spec.md「设备凭据持久化」「启动时设备注册流程」 | A2、A6 | covered | 当前需求（客户端改用安全存储成对保存） |
| S28 脚本模块说明 legacy `jdsignature` 备注 | complete | 官方客户端同发 legacy 头仅为兼容说明；用户明确要求全量替换 V1，故本实现不保留该兼容头 | — | A7 | superseded | 与用户「使用 V2 全量替换 V1 签名」要求冲突，按用户要求移除 |

# 非目标

- 不保留或发送 V1 `jdsignature` 请求头，也不兼容 V1 签名服务端。
- 不新增设备管理、设备列表、解绑设备或设备凭据的界面展示与手动重置入口。
- 不修改各业务接口的请求参数、响应解析、路由、页面交互与鉴权（Bearer Token）逻辑。
- 不修改服务端网络行为（不新增代理、重试框架或第三方 HTTP 客户端）。
- 不修改启动域名解密、候选线路轮换策略与业务错误提示体系。
- 不为设备注册失败新增独立弹窗；失败统一走现有启动失败页与重试流程。

# 约束与不变量

- 文案中文硬编码，Material 3；不新增依赖，不执行 `flutter pub get`（本机 Flutter 命令统一加 `--no-pub`，避免重写 `pubspec.lock`）。
- 设备凭据成对存储：`device_id` 与 `device_secret` 任一缺失即视为未注册；`device_secret` 使用现有 `SecureValueStore`（flutter_secure_storage）加密保存。
- 规范化字符串末尾不加换行；所有字段 UTF-8，签名结果小写 hex；每请求生成新 24 位 nonce。
- 设备注册与业务请求的两套请求头/签名算法严格分离；注册请求不携带 `X-JD-Device`，业务请求不携带 `X-JD-Key`。
- 业务请求的签名 QUERY 必须与真实发送 URL 的查询串完全一致（顺序与编码一致）。
- `ClockSkew` 偏移校正与设备凭据刷新后的重试对同一请求最多 1 次；重试后仍失败需按既有错误路径向上抛出。
- 启动时设备注册失败不得继续发送 `/api/v1/startup`；可重试的网络/线路错误沿用启动候选线路轮换，最终失败展示「启动失败，请检查网络后重试」并提供重试。
- 既有 Bearer 鉴权、响应解包、鉴权错误登出跳转、FormData/multipart 表单、域名轮换与失败重试行为保持不变。

# 决策

- D1：设备注册签名使用文档定义的 `apiSignV2`（`SALT_T1`/`SALT_T2` 原始字节 + 两次 SHA-256）与 `X-JD-Key` 头；业务签名使用 `HMAC-SHA256(device_secret, canonical)` 与 `X-JD-Device` 头，二者通过请求上下文显式区分。
- D2：设备凭据通过 `SecureValueStore` 成对持久化（键 `key_device_id`/`key_device_secret`），缺失任一即触发注册；`DeviceExpired`/`InvalidSignature` 时成对清除并重新注册。
- D3：启动加载时先执行设备确保流程（缺失则注册并持久化），成功后才请求 `/api/v1/startup`；注册请求与启动请求共用启动客户端的候选域名与错误轮换。
- D4：业务请求的 BODY_HASH 按实际发送体计算：JSON body 为 `jsonEncode` 后 UTF-8 字节的 SHA-256，字符串体为其 UTF-8 字节的 SHA-256，字节体为原始字节 SHA-256，`FormData` 固定为 `UNSIGNED`，无体为 `SHA256("")`。
- D5：严格按用户要求全量替换 V1，不保留 `jdsignature` legacy 兼容头。
- D6：设备注册请求体固定为文档示例的紧凑 JSON：`platform=android`、`app_version=official`、`app_version_number=1.9.44`。

# 验收示例

- A1：新增 `POST /api/v2/devices` 设备注册接口：请求体为紧凑 JSON `{"platform":"android","app_version":"official","app_version_number":"1.9.44"}`；请求头包含 `X-JD-Key: zgderkluz0`、`X-JD-Ts`、`X-JD-Nonce`、`X-JD-Sign`，不包含 `X-JD-Device` 与 `jdsignature`；`X-JD-Sign` 按 `apiSignV2` 对 8 段 canonical（末段为 API_KEY_ID）计算。
- A2：应用启动时先检查持久化的 `device_id` 与 `device_secret`：任一缺失时先调用设备注册并持久化返回的配对凭据，再请求 `/api/v1/startup`；两者均存在时不重复注册直接启动；注册失败不继续启动请求，可重试错误按既有候选线路与启动失败重试流程处理。
- A3：所有业务请求统一携带 V2 签名头 `X-JD-Device`、`X-JD-Ts`、`X-JD-Nonce`、`X-JD-Sign`（HMAC-SHA256，密钥 `device_secret`），不再发送 `jdsignature`；canonical 为 8 段以 `\n` 连接（`JD2`、大写 METHOD、URI path、原始 query、BODY_HASH、秒级 TS、24 位 NONCE、`device_id`），末尾无换行；无体/JSON/字节体/FormData 的 BODY_HASH 规则分别符合 `SHA256("")`、`SHA256(body)`、`SHA256(body)`、`"UNSIGNED"`。
- A4：V2 算法与测试向量符合文档：设备注册向量（`ts=1760000000`、`nonce=AbCdEfGhIjKlMnOpQrStUvWx`、示例 body）签名为 `deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7`；业务向量（GET `/api/v1/startup` 与示例 query/device_id/device_secret）签名为 `720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff`；nonce 为 24 位 `[A-Za-z0-9]` 且每次请求不同。
- A5：签名错误恢复：收到 `ClockSkew` 时按 `data.server_time` 更新本地 `clock_offset` 并用新时间戳重签重试一次；收到 `DeviceExpired` 或 `InvalidSignature` 时清除本地设备凭据、重新调用设备注册并重试一次；同一请求最多自动重试一次（`apiV2Retried` 标记），重试后仍失败向上抛出；`InvalidAppKey` 不触发设备清除/重注册。
- A6：设备凭据持久化：`device_id` 与 `device_secret` 成对写入现有安全存储（`device_secret` 加密保存），重新初始化客户端后可读回复用以签名；任一缺失按未注册处理；清除时成对删除。
- A7：既有行为不回归：Bearer 鉴权注入、`accept-language`/`connection` 通用头、响应解包与鉴权错误处理、FormData 表单请求、启动候选域名轮换与失败重试、登录验证码错误识别均保持既有表现；仓库中不再存在 V1 签名实现与 `jdsignature` 注入。
- A8：`flutter analyze --no-pub` 零告警、`dart format --output=none --set-exit-if-changed lib test` 无差异，相关及全量测试通过。

# 待解决问题

（无）

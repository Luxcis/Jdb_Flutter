# Capability: api-signature-v2（JavDB API V2 签名与设备注册）

本能力描述 JavDB App API 的 V2 请求签名机制：设备注册获取 `device_id`/`device_secret`、凭据持久化、启动时设备注册流程、所有业务请求的 V2 签名头，以及签名相关错误的重试恢复。V1 `jdsignature` 签名全量移除。文案中文硬编码，不新增第三方依赖。

## 概述

- 采用「设备注册 + 每请求 HMAC」两阶段模型：
  - 设备注册：应用内置 `API_KEY_ID` 作为身份，`apiSignV2` 计算 `X-JD-Sign`，调用 `POST /api/v2/devices` 换取设备身份。
  - 业务请求：使用持久化的 `device_id`/`device_secret`，以 HMAC-SHA256 计算 `X-JD-Sign`，携带 `X-JD-*` 头调用业务 API（含 `/api/v1/startup`）。
- 时间戳基于服务端时间校验，客户端维护 `clock_offset`，在收到 `ClockSkew` 时校正。
- 设备注册请求与业务请求使用不同的请求头与签名算法，两套头与方法不可混用。

## 两套签名方式对照

| 阶段 | 用途 | 凭据/密钥 | 请求头 | 签名算法 |
| --- | --- | --- | --- | --- |
| 设备注册 | 获取设备身份 | App 内置 `API_KEY_ID` | `X-JD-Key`、`X-JD-Ts`、`X-JD-Nonce`、`X-JD-Sign` | `apiSignV2`（两级加盐 SHA-256） |
| 业务请求 | 调用业务接口 | `device_secret` | `X-JD-Device`、`X-JD-Ts`、`X-JD-Nonce`、`X-JD-Sign` | HMAC-SHA256 |

- 设备注册请求所在上下文必须显式标记为注册请求，业务请求不得误用注册签名；业务请求不得携带 `X-JD-Key`，注册请求不得携带 `X-JD-Device`。
- 全量移除 V1：不生成、不注入、不发送 `jdsignature`。

## 常量与算法

- 内置 Key ID：`API_KEY_ID = "zgderkluz0"`。
- 盐表（各 64 字节，按原始字节数组参与拼接，不是十六进制字符串文本）：
  - `SALT_T1` hex：`5307070e02520e03530e530e04530200005355550052000f050402000453535753065350000e0300500703040e0e040404040502520706015407500e07045400`
  - `SALT_T2` hex：`396d6d6468386469396439646e39686a6a393f3f6a386a656f6e686a6e39393d396c393a6a64696a3a6d696e64646e6e6e6e6f68386d6c6b3e6d3a646d6e3e6a`
- `apiSignV2(message)`：
  - `h1 = SHA256(SALT_T1 || UTF8(message))`（32 字节）
  - `h2 = SHA256(SALT_T2 || h1)`（32 字节）
  - 输出 `h2` 的小写十六进制字符串（64 位）。
- 业务请求 HMAC：
  - `key = UTF8(device_secret)`
  - `msg = UTF8(canonical)`
  - 输出 `HMAC-SHA256(key, msg)` 的小写十六进制字符串（64 位）。
- 摘要统一使用 SHA-256 小写十六进制；空内容摘要为 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`。
- Nonce：长度 24，字符集 `A-Z`、`a-z`、`0-9`，使用安全随机数生成，每次请求重新生成。
- 时间戳：Unix 秒级整数字符串；`ts = 本机当前 Unix 秒 + clock_offset`；`clock_offset` 初始为 0。

## 时间戳与时钟偏移

- `ApiV2Clock` 维护 `offsetSeconds`，提供 `nowSeconds()` 与按服务端秒级时间更新的能力。
- 正常请求使用 `nowSeconds()` 生成 `X-JD-Ts` 并参与签名。
- 收到 `ClockSkew` 时从响应 `data.server_time` 读取服务端时间，计算 `offsetSeconds = server_time - 本机当前秒`，使用新时间戳重新签名。
- 本机时间可注入以便测试生成确定性签名。

## 规范化字符串

- 固定 8 段，以换行符 `\n`（LF，无 `\r`）连接，末尾不加换行：
  1. 固定协议前缀 `JD2`
  2. HTTP 方法大写（`GET` / `POST` / …）
  3. PATH
  4. QUERY
  5. BODY_HASH
  6. 秒级时间戳字符串
  7. 24 位 Nonce
  8. 业务请求为 `device_id`；设备注册为 `API_KEY_ID`

### PATH 与 QUERY 约定

- PATH 使用实际请求 URL 的 path 部分原样参与签名（例如 `/api/v1/startup`、`/api/v2/devices`），不做 URL 解码、不去除前缀。
- QUERY 使用实际请求 URL 中 `?` 之后的原始查询串（不含前导 `?`，保留参数顺序与编码），无参数时为空字符串。
- 签名的 QUERY 必须与最终发出请求的查询串字节级一致（顺序、编码、空值写法均不可改动）。

### BODY_HASH 规则

| 请求体类型 | BODY_HASH 取值 |
| --- | --- |
| 无请求体（如 GET） | `SHA256("")`（空内容摘要） |
| 字节体（`List<int>` / `Uint8List`） | `SHA256(body_bytes)` 的 hex |
| 字符串体（如设备注册的紧凑 JSON 字符串） | `SHA256(UTF8(string))` 的 hex |
| JSON 对象/列表体（如业务 POST JSON） | `SHA256(UTF8(jsonEncode(data)))` 的 hex，与真实发送字节一致 |
| `FormData`（multipart 表单） | 固定字符串 `"UNSIGNED"` |

## 设备注册接口

- 方法/路径：`POST /api/v2/devices`（`Endpoints.devices`）。
- 请求体：紧凑 JSON（无多余空白），字段与值固定为：
  ```json
  {"platform":"android","app_version":"official","app_version_number":"1.9.44"}
  ```
- 请求头（注册专用）：
  - `X-JD-Key`: `zgderkluz0`（`API_KEY_ID`）
  - `X-JD-Ts`: 秒级时间戳字符串
  - `X-JD-Nonce`: 24 位随机串
  - `X-JD-Sign`: `apiSignV2(canonical)`
- 注册 canonical：
  - 第 1 段 `JD2`，第 2 段 `POST`，第 3 段 `/api/v2/devices`，第 4 段空 query `""`，第 5 段请求体 SHA-256 hex，第 6 段时间戳，第 7 段 nonce，第 8 段 `API_KEY_ID`。
- 成功响应（经统一响应解包后的 `data`）：
  - `device_id`：设备标识（格式 `zgderkluz0.<24位随机串>`）
  - `device_secret`：64 位十六进制 HMAC 密钥
  - `server_time`：服务端当前秒级时间戳
- 响应缺少非空 `device_id` 或 `device_secret` 时视为注册失败（抛出格式错误，不覆盖已有凭据）。
- 设备注册成功判定与统一信封一致：`success == 1` 取 `data`；`success == 0` 按既有错误路径抛出。

## 设备凭据持久化

- `device_id` 与 `device_secret` 成对保存；`device_secret` 使用现有 `SecureValueStore`（flutter_secure_storage）加密存储。
- 存储键为 `key_device_id` 与 `key_device_secret`。
- 读取时任一为空或缺失即视为未注册，返回未注册状态；不得只返回单独一半凭据。
- 保存时成对写入并更新内存缓存；读取结果带内存缓存，避免每次请求访问安全存储。
- 清除时成对删除两键并清空内存缓存。
- 重新初始化客户端（新进程/新实例）后能够从持久化读回已保存凭据并用于业务签名。
- 安全存储读取异常时按未注册处理且不阻断启动，由启动流程重新注册。

## 启动时设备注册流程

- 应用启动进入启动加载流程时，在请求 `/api/v1/startup` 之前先判断持久化数据中是否同时存在 `device_id` 与 `device_secret`：
  - 缺失（任一不存在或为空）：先调用 `POST /api/v2/devices`，将返回的 `device_id` 与 `device_secret` 持久化，再继续请求 `/api/v1/startup`。
  - 两者均存在：跳过设备注册，直接请求 `/api/v1/startup`。
- 设备注册请求与启动请求共用启动客户端当前线路与候选域名轮换；注册失败时不得继续发送启动请求。
- 注册过程中出现连接级错误、超时或 HTTP 608 时按启动候选域名轮换重试；最终失败进入既有启动失败状态（展示「启动失败，请检查网络后重试」与重试按钮，重试重新执行设备确保与启动流程）。
- 设备注册的业务失败（如 `InvalidAppKey`、缺少字段）视为不可重试失败，不轮换候选域名，进入启动失败状态。
- 并发触发启动加载时保持既有「加载期间忽略重复触发」行为，并保证设备注册并发去重（同一时刻只发起一次注册请求）。

## 业务请求 V2 签名

- 所有业务请求（启动接口、首页/详情/搜索/登录/评论等全部经 `ApiClient` 与启动客户端发出的请求）统一由签名拦截器注入 V2 请求头：
  - `X-JD-Device`: `device_id`
  - `X-JD-Ts`: 秒级时间戳字符串
  - `X-JD-Nonce`: 24 位随机串
  - `X-JD-Sign`: `HMAC-SHA256(UTF8(device_secret), UTF8(canonical))` 小写 hex
- 业务 canonical 8 段：`JD2`、方法大写、PATH、QUERY、BODY_HASH、TS、NONCE、`device_id`。
- 签名基于最终请求选项计算：PATH 与 QUERY 取实际请求 URI（查询串编码与顺序与发送一致），BODY_HASH 按实际发送体计算；JSON 对象体按发送时的 `jsonEncode` 字节计算，字符串体按 UTF-8 字节计算，`FormData` 固定 `"UNSIGNED"`。
- 保留既有通用请求头行为：`accept-language: zh-CN`、`connection: keep-alive`、`Authorization: Bearer <token>`（由鉴权拦截器注入，未登录不注入）。
- 移除 V1：签名拦截器不再生成 `jdsignature`，其他代码不得残留 V1 签名常量或头名。
- 业务请求未读取到设备凭据（例如未走启动流程的降级/测试场景）时不发送 V1 头，也不阻断请求；生产路径由启动设备注册流程保证凭据存在。
- 请求重试或线路切换（域名轮换）时重新生成时间戳、nonce 与签名，保证新请求的签名与实际 URL 一致。

## 错误处理与重试

| action | 含义 | 客户端处理 |
| --- | --- | --- |
| `ClockSkew` | 时间戳偏差超限 | 取响应 `data.server_time`，更新 `clock_offset = server_time - 本机当前秒`，用新时间戳重新签名并重试一次 |
| `DeviceExpired` | 设备凭据失效/过期 | 清除本地 `device_id`/`device_secret`，重新调用 `POST /api/v2/devices` 注册并持久化，再重试一次 |
| `InvalidSignature` | 签名无效 | 已持有设备凭据时按设备密钥错误处理：清除设备凭据、重新注册并重试一次 |
| `InvalidAppKey` | 注册时 `X-JD-Key` 或注册签名无效 | 不触发设备清除/重注册、不轮换域名，向上抛出业务错误 |

- 重试约束：同一请求最多自动重试 1 次，通过请求 `extra` 上的 `apiV2Retried` 标记避免死循环；重试后仍失败时向上抛出真实错误。
- 重试依据统一响应信封的 `success == 0` 与 `action`；同时兼容 HTTP 200 业务失败与非 2xx 携带同一信封的响应。
- 无设备凭据时收到 `InvalidSignature`/`DeviceExpired` 不触发设备注册重试，保留原业务错误交由既有错误处理（避免改变未注册场景的既有业务错误表现）。
- 错误响应仍按既有响应拦截器链路解包/抛错，鉴权类错误（`JWTVerificationError`/`NonExistentUser`/HTTP 401）的登出与跳转行为不变。
- 重试请求如携带 `FormData` 时需可重复发送（克隆 `FormData`），避免重发时「已 finalized」错误。

## 接口改造范围

- `SignatureInterceptor` 负责：按请求上下文区分设备注册签名与业务签名、注入对应 `X-JD-*` 头、移除 `jdsignature`、执行 `ClockSkew`/`DeviceExpired`/`InvalidSignature` 单次重试。
- `DevicesRegistrationService` 负责设备注册请求构造、调用、响应解析与持久化，并保证并发注册去重与强制刷新。
- `StartupApiClient` 开启启动前设备确保流程，并在候选域名轮换期间复用当前线路；`StartupProvider.load` 在抓取 startup 前等待设备确保完成。
- `ApiClient` 业务 Dio 与 `StartupApiClient` 启动 Dio 共享同一设备凭据仓库与时钟对象（由 `main.dart` 装配），确保注册后的凭据与时钟校正对后续业务请求生效。
- 所有业务服务与页面代码不做逐接口改造，统一通过拦截器获得 V2 签名。

## 既有行为不变量

- `/api/v1/startup` 的既有查询参数（`last_ad_id`、`platform`、`app_channel`、`app_version`、`app_version_number`）与域名解密/写入逻辑不变。
- 启动候选域名重置/轮换、启动失败页与重试、启动会话校验与关注标签同步逻辑不变。
- 登录 multipart 表单、验证码接口契约、`InvalidCaptcha` 错误识别与清空换图行为不变。
- 响应日志脱敏、鉴权候选 Token 抑制全局登出、评论等既有接口路径与请求体不变。
- 不新增界面、路由与设置项。

## 实现要点

1. canonical 固定 8 段以 `\n` 连接，末尾不得追加换行。
2. 所有字段 UTF-8 编码；签名结果统一小写 hex。
3. PATH 原样取 URL path；QUERY 原样取 `?` 后字符串且必须与真实请求完全一致（顺序、编码、空值写法均不可改动）。
4. 无 body 请求 BODY_HASH 为 `SHA256("")`；`FormData` 为 `"UNSIGNED"`；JSON/字符串/字节体为实际发送字节的 `SHA256`。
5. 设备注册使用 `apiSignV2`（加盐双 SHA-256）+ `X-JD-Key`；业务请求使用 `HMAC-SHA256(device_secret)` + `X-JD-Device`；两套头与方法不可混用。
6. 时间戳为秒级；发生 `ClockSkew` 用 `data.server_time` 修正偏移后重试。
7. 发生 `DeviceExpired`/`InvalidSignature` 时清除设备凭据、重新注册并重试一次；`InvalidAppKey` 不重试设备注册。
8. 每次请求重新生成 `X-JD-Nonce`，同一 nonce 不重复使用。

## 测试要求

- 单元测试覆盖参考向量：
  - 设备注册：`ts=1760000000`、`nonce=AbCdEfGhIjKlMnOpQrStUvWx`、body 为 `{"platform":"android","app_version":"official","app_version_number":"1.9.44"}` 时，`X-JD-Sign = deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7`。
  - 业务请求：GET `/api/v1/startup`，query `last_ad_id=&platform=android&app_channel=official&app_version=official&app_version_number=1.9.44`，`device_id=zgderkluz0.exampleDeviceId0123456789`，`device_secret=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef`，`ts=1760000000`，`nonce=AbCdEfGhIjKlMnOpQrStUvWx` 时，`X-JD-Sign = 720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff`。
- 覆盖启动流程：无持久化凭据时先调用设备注册（注册请求使用 `X-JD-Key` 且无 `X-JD-Device`/`jdsignature`）并持久化，再调用 startup；已有凭据时仅调用 startup；注册失败不发送 startup 且可重试。
- 覆盖业务请求头：全部采用 `X-JD-Device`/`X-JD-Ts`/`X-JD-Nonce`/`X-JD-Sign`，不包含 `jdsignature`；GET 空体、JSON body、`FormData` 的 BODY_HASH 与签名正确；query 含中文/空格编码时与真实 URI 一致。
- 覆盖错误恢复：`ClockSkew` 更新偏移并重试一次；`DeviceExpired` 清除并重新注册后重试一次；`InvalidSignature` 在已有凭据时同样刷新重试；重试只发生一次；`InvalidAppKey` 不触发注册重试。
- 覆盖持久化：凭据成对写入 `SecureValueStore`，新实例可读回；任一缺失视为未注册；清除后成对删除。
- 既有测试更新后通过，无 V1 残留断言；`flutter analyze --no-pub` 零告警，`dart format --output=none --set-exit-if-changed lib test` 无差异。

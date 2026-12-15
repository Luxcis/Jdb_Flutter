# JavDB App API V2 签名规范

本文档描述 JavDB App API 的 **V2 请求签名机制**，包括密钥/设备注册流程、签名算法、请求头与规范化字符串格式。

---

## 1. 概述

V2 签名基于「设备注册 + 每请求 HMAC」的两阶段模型：

| 阶段 | 用途 | 凭据/密钥 | 签名算法 |
| --- | --- | --- | --- |
| 设备注册 | 获取设备身份（`device_id`、`device_secret`） | App 内置 Key ID | `apiSignV2`（两级加盐 SHA-256） |
| 业务请求 | 调用各类业务接口（如 `/api/v1/startup`） | `device_secret` | HMAC-SHA256 |

拓扑关系：

```
App 内置 Key ID ──(apiSignV2)──> POST /api/v2/devices ──> device_id + device_secret
                                                              │
                                                              └──(HMAC-SHA256)──> 业务 API（带 X-JD-* 请求头）
```

- 所有带 V2 签名头的请求均由服务端按 V2 规则校验。
- `device_secret` 建议加密保存在本地存储中，`device_id` 与 `device_secret` 配对使用。
- 时间戳基于服务端时间校验，客户端需支持时钟偏移（`clock offset`）修正。

---

## 2. 常量与算法

### 2.1 内置 Key ID

```
API_KEY_ID = "zgderkluz0"
```

### 2.2 apiSignV2 —— 设备注册签名算法

设备注册阶段没有 `device_secret`，使用应用内置密钥材料对规范化字符串做两级加盐 SHA-256。

**输入**：`message`（UTF-8 字符串）

**常量表**（各 64 字节）：

```
SALT_T1 (hex) =
  5307070e02520e03530e530e0453020000
  5355550052000f05040200045353575306535000
  0e0300500703040e0e040404040502520706015407500e07045400

SALT_T2 (hex) =
  396d6d6468386469396439646e39686a6a393f3f6a386a656f6e686a6e39393d
  396c393a6a64696a3a6d696e64646e6e6e6e6f68386d6c6b3e6d3a646d6e3e6a
```

**算法**：

```
h1  = SHA256( SALT_T1 || UTF8(message) )        # 32 字节
h2  = SHA256( SALT_T2 || h1 )                   # 32 字节
sign = lowercase_hex(h2)                        # 64 位十六进制字符串
```

> 注意：拼接的是原始字节（`SALT_T1`/`SALT_T2` 为字节数组，不是十六进制字符串）。

### 2.3 HMAC-SHA256 —— 业务请求签名算法

业务请求使用注册得到的 `device_secret` 作为 HMAC 密钥：

```
key    = UTF8(device_secret)
msg    = UTF8(canonical_string)
sign   = lowercase_hex( HMAC-SHA256(key, msg) )   # 64 位十六进制字符串
```

### 2.4 摘要算法

统一使用 SHA-256，输出为小写十六进制字符串（64 字符）。

- 空内容摘要（无 body 的 GET 请求使用）：
  `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`

### 2.5 Nonce

- 长度：24 位
- 字符集：`A-Z`、`a-z`、`0-9`（共 62 个字符）
- 使用安全随机数生成，每次请求重新生成

### 2.6 时间戳

- 单位：Unix 秒级整数（字符串形式发送）
- 实际使用值：`ts = 本机当前 Unix 秒 + clock_offset`
- `clock_offset` 初始为 0，收到服务端 `ClockSkew` 响应时按 `data.server_time` 更新（见 §5）

---

## 3. 规范化字符串（Canonical String）

V2 签名的核心是 8 段字段以换行符 `\n`（LF，无 `\r`）拼接成的规范化字符串：

```
canonical = join("\n", [
    "JD2",          # 固定协议版本前缀
    METHOD,         # 大写 HTTP 方法，如 "GET" / "POST"
    PATH,           # 请求路径，取自 URL 的 path 部分，如 "/api/v1/startup"
    QUERY,          # 查询串（不含前导 '?'），无参数时为空字符串
    BODY_HASH,      # 请求体摘要，规则见下
    TS,             # 秒级时间戳字符串
    NONCE,          # 24 位随机串
    DEVICE_OR_KEY,  # 业务请求为 device_id；设备注册为 API_KEY_ID
])
```

### 3.1 字段说明

| 字段 | 业务请求 | 设备注册 |
| --- | --- | --- |
| 第 1 段 | 固定 `JD2` | 固定 `JD2` |
| 第 2 段 | 大写 HTTP 方法（`GET`/`POST`/…） | `POST` |
| 第 3 段 | 请求路径，如 `/api/v1/startup`（完整 `uri.path`） | `/api/v2/devices` |
| 第 4 段 | `uri.query` 原样字符串（不含 `?`，保留参数顺序与编码），无则为 `""` | `""` |
| 第 5 段 | 请求体摘要，见 §3.2 | JSON body 的 SHA-256 hex |
| 第 6 段 | 时间戳（秒） | 时间戳（秒） |
| 第 7 段 | Nonce（24 位） | Nonce（24 位） |
| 第 8 段 | `device_id` | `API_KEY_ID`（`zgderkluz0`） |

### 3.2 BODY_HASH 规则

| 请求体类型 | BODY_HASH 取值 |
| --- | --- |
| 无请求体（如 GET） | `SHA256("")`，即 `e3b0c442...b855` |
| 字节体（`List<int>` / `Uint8List`，含 JSON 字符串字节） | `SHA256(body_bytes)` 的 hex |
| `FormData`（multipart 表单） | 固定字符串 `"UNSIGNED"` |

### 3.3 路径与查询串约定

- **PATH**：使用 URL 的 path 部分，原样保留（正常 API 请求即以 `/api/...` 开头）。不做 URL 解码、不去除前缀。
- **QUERY**：使用 URL 中 `?` 之后的原始查询串（`Uri.query`），不做排序、不重新编码。签名时的 query 必须与最终发出请求的 query **完全一致**（字节级），参数顺序也需一致。

---

## 4. 接口与流程

### 4.1 设备注册

**请求**

```
POST /api/v2/devices
Content-Type: application/json
```

请求体（JSON 紧凑格式，无多余空白）：

```json
{"platform":"android","app_version":"official","app_version_number":"1.9.44"}
```

请求头：

| Header | 值 |
| --- | --- |
| `X-JD-Key` | `zgderkluz0`（API_KEY_ID） |
| `X-JD-Ts` | 秒级时间戳字符串 |
| `X-JD-Nonce` | 24 位随机串 |
| `X-JD-Sign` | `apiSignV2(canonical)` |

其中：

```
canonical = "JD2\nPOST\n/api/v2/devices\n\n<SHA256(body_bytes)>\n<ts>\n<nonce>\nzgderkluz0"
```

**成功响应**

```json
{
  "success": 1,
  "action": null,
  "message": null,
  "data": {
    "device_id": "zgderkluz0.xxxxxxxxxxxxxxxxxxxxxxxx",
    "device_secret": "64位十六进制字符串",
    "server_time": 1760000000
  }
}
```

- `device_id`：设备标识，格式为 `zgderkluz0.<24位随机串>`
- `device_secret`：64 位十六进制 HMAC 密钥
- `server_time`：服务端当前秒级时间戳

**持久化**：将 `device_id` 与 `device_secret` 配对保存；`device_secret` 应加密存储。

### 4.2 业务接口请求

每个业务请求携带以下请求头：

| Header | 值 |
| --- | --- |
| `X-JD-Device` | `device_id` |
| `X-JD-Ts` | 秒级时间戳字符串 |
| `X-JD-Nonce` | 24 位随机串 |
| `X-JD-Sign` | `HMAC-SHA256(device_secret, canonical)` 的小写 hex |

其中：

```
canonical = "JD2\n<METHOD>\n<PATH>\n<QUERY>\n<BODY_HASH>\n<ts>\n<nonce>\n<device_id>"
```

**通用请求头（推荐）**

| Header | 值 |
| --- | --- |
| `Accept` | `application/json` |
| `accept-language` | 语言标签，如 `en-US` / `zh-TW`（下划线转连字符） |
| `User-Agent` | `Dart/3.14 (dart:io)` |
| `connection` | `keep-alive` |
| `authorization` | `Bearer <token>`（登录后接口需要，未登录可省略） |

**示例：`GET /api/v1/startup`**

```
GET /api/v1/startup?last_ad_id=&platform=android&app_channel=official&app_version=official&app_version_number=1.9.44
X-JD-Device: zgderkluz0.xxxxxxxxxxxxxxxxxxxxxxxx
X-JD-Ts: 1760000000
X-JD-Nonce: AbCdEfGhIjKlMnOpQrStUvWx
X-JD-Sign: <64位hex>
```

canonical（换行以 `\n` 表示）：

```
JD2
GET
/api/v1/startup
last_ad_id=&platform=android&app_channel=official&app_version=official&app_version_number=1.9.44
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
1760000000
AbCdEfGhIjKlMnOpQrStUvWx
zgderkluz0.xxxxxxxxxxxxxxxxxxxxxxxx
```

> 说明：`/api/v1/startup` 的 `app_channel` 参数不能为空（通常传 `official`），否则服务端返回 `ParameterInvalid: Parameter cannot be empty: app_channel`。

---

## 5. 错误处理与重试

服务端响应统一信封：

```json
{"success": 0, "action": "<错误类型>", "message": "<描述>", "data": null}
```

与签名相关的错误码及客户端处理建议：

| `action` | 含义 | 处理方式 |
| --- | --- | --- |
| `ClockSkew` | 时间戳偏差超限 | 取 `data.server_time`，计算 `clock_offset = server_time - 本机当前秒`，用新时间戳重新签名并重试一次 |
| `DeviceExpired` | 设备凭据失效/过期 | 清除本地 `device_id`/`device_secret`，重新调用 `POST /api/v2/devices` 注册，再重试一次 |
| `InvalidSignature` | 签名无效（密钥错误/串格式错误/参数被改动） | 检查 canonical 拼接、路径、query 顺序、body hash、密钥；设备密钥错误时同样可清除设备并重新注册后重试一次 |
| `InvalidAppKey` | 注册时 `X-JD-Key` 或注册签名无效 | 核对 `API_KEY_ID`、注册 body 及 canonical |

重试约束：同一请求建议最多自动重试 1 次（通过 `apiV2Retried` 标记避免死循环）；若重试后仍失败，向上层抛出错误。

---

## 6. 测试向量

以下为固定输入下的参考输出（便于实现自测）。

### 6.1 设备注册

输入：

```
ts      = "1760000000"
nonce   = "AbCdEfGhIjKlMnOpQrStUvWx"
body    = {"platform":"android","app_version":"official","app_version_number":"1.9.44"}
key_id  = "zgderkluz0"
```

中间值：

```
SHA256(body) = aadcd3048b21493b2dc194ff06e5add1cea71cf0c18a84faaf2176c3ba4d7cdb

canonical =
JD2
POST
/api/v2/devices

aadcd3048b21493b2dc194ff06e5add1cea71cf0c18a84faaf2176c3ba4d7cdb
1760000000
AbCdEfGhIjKlMnOpQrStUvWx
zgderkluz0
```

输出：

```
X-JD-Sign = deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7
```

### 6.2 业务接口（GET /api/v1/startup）

输入：

```
method         = "GET"
path           = "/api/v1/startup"
query          = "last_ad_id=&platform=android&app_channel=official&app_version=official&app_version_number=1.9.44"
device_id      = "zgderkluz0.exampleDeviceId0123456789"
device_secret  = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
ts             = "1760000000"
nonce          = "AbCdEfGhIjKlMnOpQrStUvWx"
```

中间值：

```
BODY_HASH = SHA256("") = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855

canonical =
JD2
GET
/api/v1/startup
last_ad_id=&platform=android&app_channel=official&app_version=official&app_version_number=1.9.44
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
1760000000
AbCdEfGhIjKlMnOpQrStUvWx
zgderkluz0.exampleDeviceId0123456789
```

输出：

```
X-JD-Sign = 720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff
```

---

## 7. 参考实现（Python）

```python
import hashlib, hmac, json, random, string, time
import requests

SALT_T1 = bytes.fromhex(
    "5307070e02520e03530e530e0453020000"
    "5355550052000f05040200045353575306535000"
    "0e0300500703040e0e040404040502520706015407500e07045400"
)
SALT_T2 = bytes.fromhex(
    "396d6d6468386469396439646e39686a6a393f3f6a386a656f6e686a6e39393d"
    "396c393a6a64696a3a6d696e64646e6e6e6e6f68386d6c6b3e6d3a646d6e3e6a"
)
API_KEY_ID = "zgderkluz0"
BASE_URL = "https://jdforrepam.com"
UA = "Dart/3.14 (dart:io)"
ALPHABET = string.ascii_uppercase + string.ascii_lowercase + string.digits


def api_sign_v2(message: str) -> str:
    h1 = hashlib.sha256(SALT_T1 + message.encode("utf-8")).digest()
    return hashlib.sha256(SALT_T2 + h1).hexdigest()


def make_nonce(length: int = 24) -> str:
    return "".join(random.SystemRandom().choice(ALPHABET) for _ in range(length))


def body_hash(body: bytes | None) -> str:
    return hashlib.sha256(body or b"").hexdigest()


def canonical(method: str, path: str, query: str, bhash: str,
              ts: int, nonce: str, device_or_key: str) -> str:
    return "\n".join(["JD2", method.upper(), path, query, bhash,
                      str(ts), nonce, device_or_key])


# 1) 设备注册
def register_device(session: requests.Session) -> dict:
    ts = int(time.time())
    nonce = make_nonce()
    body = json.dumps(
        {"platform": "android", "app_version": "official",
         "app_version_number": "1.9.44"},
        separators=(",", ":"),
    ).encode("utf-8")
    canonical_str = canonical("POST", "/api/v2/devices", "",
                              body_hash(body), ts, nonce, API_KEY_ID)
    headers = {
        "Accept": "application/json",
        "accept-language": "en-US",
        "User-Agent": UA,
        "Content-Type": "application/json",
        "X-JD-Key": API_KEY_ID,
        "X-JD-Ts": str(ts),
        "X-JD-Nonce": nonce,
        "X-JD-Sign": api_sign_v2(canonical_str),
    }
    resp = session.post(BASE_URL + "/api/v2/devices", data=body,
                        headers=headers, timeout=20)
    data = resp.json()
    if data.get("success") != 1:
        raise RuntimeError(data)
    return data["data"]


# 2) 业务请求签名
def signed_headers(device_id: str, device_secret: str, method: str,
                   path: str, query: str = "", body: bytes | None = None) -> dict:
    ts = int(time.time())
    nonce = make_nonce()
    canonical_str = canonical(method, path, query, body_hash(body),
                              ts, nonce, device_id)
    sign = hmac.new(device_secret.encode("utf-8"),
                    canonical_str.encode("utf-8"), hashlib.sha256).hexdigest()
    return {
        "X-JD-Device": device_id,
        "X-JD-Ts": str(ts),
        "X-JD-Nonce": nonce,
        "X-JD-Sign": sign,
    }


if __name__ == "__main__":
    s = requests.Session()
    dev = register_device(s)
    query = ("last_ad_id=&platform=android&app_channel=official"
             "&app_version=official&app_version_number=1.9.44")
    headers = {
        "Accept": "application/json",
        "accept-language": "en-US",
        "User-Agent": UA,
        **signed_headers(dev["device_id"], dev["device_secret"],
                         "GET", "/api/v1/startup", query),
    }
    r = s.get(BASE_URL + "/api/v1/startup?" + query, headers=headers)

    # 错误处理示例
    if r.json().get("action") == "ClockSkew":
        server_time = r.json()["data"]["server_time"]
        # clock_offset = server_time - int(time.time())
        # 用 ts + clock_offset 重新签名后重试一次
    elif r.json().get("action") in ("DeviceExpired", "InvalidSignature"):
        # 清除本地设备并重新调用 register_device()，然后重试一次
        ...
```

---

## 8. 实现要点清单

1. canonical 固定 8 段，以 `\n` 连接，**末尾不加换行**。
2. 所有字段均为 UTF-8 编码；签名结果统一小写 hex。
3. `PATH` 原样取 URL path；`QUERY` 原样取 `?` 后字符串且**必须与真实请求完全一致**（顺序、编码、空值写法均不可改动）。
4. GET 等无 body 请求的 `BODY_HASH` 为 `SHA256("")`；multipart `FormData` 为 `"UNSIGNED"`；JSON/字节体为 `SHA256(body)`。
5. 设备注册用 `apiSignV2`（加盐双 SHA-256）+ `X-JD-Key`；业务请求用 `HMAC-SHA256(device_secret)` + `X-JD-Device`。两套头与方法不可混用。
6. 时间戳为秒级；发生 `ClockSkew` 用 `data.server_time` 修正偏移后重试。
7. 发生 `DeviceExpired`/`InvalidSignature` 时清除设备凭据、重新注册并重试一次。
8. 每次请求都重新生成 `X-JD-Nonce`，同一 `nonce` 不重复使用。

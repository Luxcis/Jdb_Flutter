# 目标

登录页增加动态图形验证码校验：

1. 进入登录页自动请求验证码接口 `POST /api/v1/auth/captcha`，在密码输入框下方展示验证码图片与验证码输入框；点击图片可刷新验证码。
2. 登录请求体（multipart）新增 `captcha_key`（最近一次验证码响应的 key）与 `captcha`（用户输入）。
3. 验证码错误（`action=InvalidCaptcha`）时展示服务端提示，清空验证码输入并自动刷新验证码图片；验证码为空时前端提示且不发请求。

# 范围

## 目录结构

### 新建

- `lib/features/auth/models/captcha_challenge.dart` — 验证码响应模型：`captcha_type`、`captcha_key`、`image`（base64）、`expires_in`；把 `image` 解码为图片字节，对缺失字段与可选 `data:*;base64,` 前缀宽容处理。
- `test/features/auth/login_captcha_test.dart` — 登录页验证码用例：自动获取与展示、点击图片刷新、空验证码阻止提交、提交携带 captcha_key/captcha、InvalidCaptcha 清空并刷新。

### 修改

- `lib/core/network/endpoints.dart` — 新增 `authCaptcha = '/api/v1/auth/captcha'`。
- `lib/core/network/api_exception.dart` — `ApiErrorActions` 新增 `invalidCaptcha = 'InvalidCaptcha'`。
- `lib/features/auth/services/auth_session_service.dart` — 新增 `fetchCaptcha()`；`login()` 增加必填 `captchaKey`、`captcha` 并写入 `FormData`。
- `lib/features/auth/screens/login_screen.dart` — 密码框下方新增验证码行（输入框 + 可点击刷新的图片）；进入页面自动获取；空验证码阻止提交；服务端返回错误时清空并刷新验证码；密码框回车焦点流转到验证码、验证码回车直接登录。
- `test/features/auth/login_screen_test.dart`、`test/features/auth/login_register_error_test.dart`、`test/features/auth/login_screen_following_tags_test.dart`、`test/features/auth/auth_form_scroll_test.dart` — 同步验证码字段索引、请求体断言与验证码接口 stub。

### 不创建

- 不新增第三方验证码 SDK、全局验证码组件或验证码弹窗。
- 不修改注册页、启动会话校验与换 token 流程。

# 非目标

- 不修改注册页表单与注册接口契约。
- 不修改登录成功后的路由跳转（`from` 回跳或 `/home`）与已保存凭据的读写逻辑。
- 不增加验证码过期倒计时或定时自动刷新；仅由用户点击、服务端错误响应触发刷新。
- 不改变接口鉴权错误（`JWTVerificationError`/`NonExistentUser`/HTTP 401）的统一登出与跳转处理。
- 不修改后端接口契约以外的其它接口。

# 约束与不变量

- 文案中文硬编码；Material 3；不新增依赖。
- 复用 `ApiClient` 与既有拦截器：`jdsignature` 由 `SignatureInterceptor` 统一添加；验证码接口无需 Bearer Token。
- 验证码图片只用 `Image.memory` 渲染本地解码字节，不做网络图片请求；base64 解码失败按验证码获取失败处理。
- 已保存用户名/密码的自动填充、错误提示区、登录按钮加载态、窄屏与大字号下可滚动布局保持既有行为。
- 本机 Flutter 命令统一加 `--no-pub`，避免 `pub get` 重写 `pubspec.lock`。

# 决策

- D1：验证码在进入登录页时自动获取并常驻展示（不仅限于服务端要求时），与官方客户端一致；获取失败展示「点击重试」占位，不阻塞用户名/密码输入。
- D2：验证码为前端必填：为空时提示「请输入验证码」且不发起登录请求；验证码未获取成功时提示先刷新验证码且不发请求。
- D3：验证码通常一次性有效；登录收到服务端错误响应（`ApiException`）时清空验证码输入并重新获取；纯网络/超时类错误保留当前验证码，避免断网时图片消失。
- D4：点击验证码图片即刷新（`onTap`），刷新期间展示加载占位并忽略并发旧响应，保证提交时使用最新 `captcha_key`。
- D5：`captcha` 提交值为输入框文本 `trim()` 后的内容，不做大小写转换或额外校验。

# 验收示例

- A1：进入登录页自动请求 `POST /api/v1/auth/captcha`；成功后在密码框下方展示验证码图片（base64 解码）与验证码输入框；请求失败时展示可点击重试的占位与失败提示。
- A2：点击验证码图片重新请求验证码接口，成功后替换为新图片与新的 `captcha_key`；刷新中忽略旧响应；重复点击不产生并发错序。
- A3：登录提交的 multipart 请求体包含 `captcha_key`（最近一次验证码响应的 key）与 `captcha`（输入文本 trim 后）；验证码为空时提示「请输入验证码」且不发起请求。
- A4：服务端返回 `success=0` 且 `action=InvalidCaptcha` 时展示服务端提示（缺省「验证码错误，请重新输入」），清空验证码输入并自动刷新验证码图片；登录态与已保存凭据不被修改。
- A5：既有登录行为不变：已保存用户名密码进入自动填充、成功登录后保存凭据并按 `from` 回跳或进入 `/home`、错误提示不影响已保存凭据、窄屏与大字号下表单可滚动且不被键盘遮挡。
- A6：相关静态分析与格式检查通过（`flutter analyze --no-pub` 零告警、`dart format` 无差异），登录页/会话服务/错误处理/滚动布局/关注标签既有测试与新增验证码测试全部通过。

# 待解决问题

（无）

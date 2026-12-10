# Capability: login-captcha（登录验证码校验）

本能力描述登录页的动态图形验证码：进入登录页即获取验证码，在密码输入框下方展示图片与输入框；登录请求携带验证码 key 与用户输入；验证码错误时清空并自动换图。验证码接口与登录接口的其它契约、登录成功后的跳转与凭据缓存保持既有行为。

## 验证码接口

- 方法/路径：`POST /api/v1/auth/captcha`（`Endpoints.authCaptcha`）；无请求体。
- 请求头由既有拦截器统一补充（`jdsignature`、`accept-language`）；接口无需 Bearer Token，未登录也可调用。
- 响应经 `ResponseInterceptor` 解包后的 `data`：`captcha_type`（string，当前为 `image`）、`captcha_key`（string）、`image`（base64 字符串，当前为 GIF）、`expires_in`（int，秒）。
- 客户端把 `image` 按 base64 解码为字节用于渲染；容忍可选的 `data:image/...;base64,` 前缀；`captcha_key` 为空、`image` 为空或解码失败时视为获取失败。
- 客户端不实现本地过期倒计时：`expires_in` 仅作数据保留，不驱动自动刷新。

### Scenario: 获取验证码

Given 用户进入登录页且网络可用
When 页面请求 `POST /api/v1/auth/captcha`
Then 请求经既有拦截器发送（含 `jdsignature`），不携带 Bearer Token 也成功
And 解析 `captcha_type`、`captcha_key`、`image`、`expires_in`，图片以 `Image.memory` 展示

验收：A1

### Scenario: 验证码获取失败

Given 验证码接口超时、网络错误或返回不可用的 `image`/`captcha_key`
When 页面尝试获取验证码
Then 密码框下方展示「点击重试」占位与失败提示，用户名与密码输入不受影响
And 点击占位重新发起验证码请求

验收：A1

## 登录页验证码控件

- 位置：密码输入框下方、登录按钮上方。一行内左侧为验证码输入框（`TextField`，`labelText`「验证码」，去掉首尾空白提交），右侧为验证码图片；图片区域固定宽高比例，加载失败或未获取时显示可点击重试的占位。
- 进入登录页（`initState`）自动获取一次验证码；已保存用户名/密码的自动填充与其并行执行，互不阻塞。
- 点击验证码图片重新获取验证码：刷新期间图片区域显示加载占位；并发或过期的旧响应不得覆盖新响应（最新请求生效），保证提交时使用的是最新 `captcha_key`。
- 键盘行为：密码框 `textInputAction` 为 `next`，回车焦点移到验证码输入框；验证码框回车直接触发登录。
- 登录进行中禁用登录按钮，验证码图片点击刷新不阻塞已提交的登录请求。

### Scenario: 展示与刷新验证码

Given 登录页已成功获取验证码
When 页面渲染完成
Then 密码框下方同时显示验证码图片与验证码输入框，登录按钮位于其下
And 点击验证码图片重新请求接口，成功后替换为新图片与新 `captcha_key`
And 刷新期间显示加载占位，旧响应不会覆盖新响应

验收：A2

## 登录提交

- 登录请求仍为 multipart 表单，在既有设备参数与 `username`、`password` 之外新增：
  - `captcha_key`：最近一次成功获取的验证码响应的 `captcha_key`；
  - `captcha`：验证码输入框文本 `trim()` 后的值。
- 前端必填校验：验证码为空时提示「请输入验证码」，不发起登录请求，不改变登录按钮之外的既有状态；验证码尚未获取成功（无 `captcha_key`）时提示先获取验证码，不发起请求。
- 提交过程中不额外请求验证码；成功登录后的凭据保存、`following_tags` 同步与 `from` 回跳/`/home` 跳转保持既有行为。

### Scenario: 提交携带验证码

Given 登录页已获取验证码，用户填写邮箱、密码与验证码
When 点击「登录」
Then 请求 `POST /api/v1/sessions` 的 multipart 字段包含 `captcha_key`（最近一次响应）与 `captcha`（输入文本 trim 后）
And 登录成功时保存凭据并按既有规则跳转

验收：A3

### Scenario: 验证码为空

Given 登录页已获取验证码，用户未填写验证码
When 点击「登录」
Then 展示「请输入验证码」，不发起登录请求
And 已填写内容保持可见

验收：A3

## 验证码错误处理

- 登录响应 `success=0` 且 `action=InvalidCaptcha` 时：展示服务端 `message`（缺失或为空时用「验证码错误，请重新输入」），清空验证码输入框并自动重新获取验证码；用户名与密码保留。
- 其它服务端业务错误（如账号不存在、密码错误、未激活）：展示服务端 `message`，不修改已保存凭据。
- 纯网络/超时类错误：展示统一网络文案，保留当前验证码图片与输入，避免断网时图片消失。
- 失败后登录按钮恢复可用，可再次提交。

### Scenario: 验证码错误自动换图

Given 用户填写了错误的验证码并点击登录
When 服务端返回 `success=0`、`action=InvalidCaptcha`
Then 页面展示「验证码错误，请重新输入」
And 验证码输入框被清空，并自动重新获取验证码图片
And 用户名与密码输入保持不变，登录按钮恢复可用

验收：A4

## 既有登录行为不变量

- 进入登录页自动填充已保存用户名与密码，但不自动登录；异步恢复不覆盖用户已编辑的输入。
- 登录成功：保存用户名与密码到安全存储（缓存失败不回滚登录）、同步 `following_tags`（解析失败视为空列表）、按 `from` 回跳来源页或进入 `/home`。
- 登录失败不覆盖已保存凭据；`reason=expired` 的过期提示条与 `from` 的「请登录后继续」提示保持既有展示条件。
- 表单在窄屏、大字号与键盘弹出时上下可滚动，内容不被截断；验证码行不破坏既有滚动与避让布局。

### Scenario: 既有登录流程不变

Given 用户之前保存过用户名与密码
When 进入登录页并成功登录
Then 用户名与密码被自动填充且不自动登录
And 登录成功后保存凭据并按 `from` 或 `/home` 跳转
And 登录失败时不清除已保存凭据
And 窄屏、大字号与键盘弹出时表单可滚动、内容可完整访问

验收：A5

## 测试要求

- 新增登录页验证码用例：进入自动获取并展示、点击图片刷新、空验证码阻止提交、提交 body 含 `captcha_key`/`captcha`、`InvalidCaptcha` 清空并刷新、获取失败可重试。
- 既有登录用例同步：字段索引（新增验证码输入框）与 multipart 断言；验证码接口在测试中以 `FakeAdapter` stub，未配置时按失败处理不影响登录断言。
- `flutter analyze --no-pub` 零告警；`dart format --output=none --set-exit-if-changed lib test` 通过。

### Scenario: 静态分析与测试通过

Given 完成登录验证码改造
When 运行 `flutter analyze --no-pub`、`dart format` 与登录相关测试
Then analyze 零告警、format 无差异、相关测试全部通过

验收：A6

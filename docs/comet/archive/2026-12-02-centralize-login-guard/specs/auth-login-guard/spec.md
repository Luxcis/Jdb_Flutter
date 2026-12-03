# Capability: auth-login-guard（统一登录鉴权：接口驱动）

本能力描述应用统一的登录鉴权入口：页面可达性不做路由拦截，未登录可进入任意页面并正常发起请求；任意接口返回鉴权错误时，由网络层统一清除会话并跳转登录页。各业务模块不再自行判断登录态、显示登录引导或抑制全局鉴权错误。

## 页面可达性

- 路由不判断页面是否需要登录、不拦截任何页面；未登录可进入 `/lucky-movies`、`/profile/**` 等任意页面。
- 页面进入后照常发起接口请求；接口返回正常数据时正常展示，返回鉴权错误时按「接口鉴权错误的统一处理」执行。
- 已登录访问 `/login` 或 `/register` 时重定向到 `/home`；登录成功后路由重新求值并离开登录页。
- 路由不提供「未登录不能停留在某页」的强制限制。

### Scenario: 未登录不被路由拦截

Given 应用处于未登录状态
When 用户进入 `/lucky-movies` 或 `/profile/favorites` 等需要登录才能取数的页面
Then 路由不重定向，目标页面正常构建
And 页面发起对应接口请求；接口返回数据时正常展示

验收：A1

### Scenario: 登录页与已登录状态

Given 应用处于已登录状态
When 访问 `/login` 或 `/register`
Then 重定向到 `/home`
And 登录成功后离开登录页

验收：A2

## 接口鉴权错误的统一处理

- `ResponseInterceptor` 在响应 `success=0` 且 `action` 为 `JWTVerificationError` 或 `NonExistentUser` 时触发全局 `onAuthError`；错误响应无 action 但 HTTP 状态为 401 时同样触发。
- 全局处理：清除登录态（`AuthProvider.logout`）、清理关注标签缓存、调用 `AppRouter.goLoginForAuthError()`。
- `goLoginForAuthError` 使用 `router.push('/login?from=<当前 location>')` 打开登录页，来源页保留在返回栈中；当前已在 `/login` 或 `/register` 时不重复跳转。
- 业务页面与服务不针对鉴权错误做登录判断或抑制；错误仍以 `ApiException` 抛给调用方，页面可展示通用错误态，但跳转由全局处理完成。
- 例外：候选 token 校验请求通过 `AuthRequestContext.candidateTokenOptions` 在请求级抑制全局登出与跳转，避免影响当前会话；该抑制不对业务请求开放。

### Scenario: 接口返回鉴权错误自动跳转登录

Given 用户处于任意页面
When 任意接口返回 `success=0` 且 `action` 为 `JWTVerificationError` 或 `NonExistentUser`（或 HTTP 401）
Then 应用清除登录态并清理关注标签缓存
And 使用 push 打开 `/login`，from 为触发时所在页面
And 来源页保留在返回栈中，返回可回到来源页（已登出状态）

验收：A3

### Scenario: 匿名请求鉴权错误同样跳转登录

Given 应用处于未登录状态
When 用户主动触发的接口返回鉴权错误
Then 按同一全局规则跳转登录页
And 页面无需预先判断登录态或显示登录提示

验收：A3

## 例外：登录入口页

- 「我的」Tab（`/profile`）在未登录时展示登录按钮与设置入口；设置页保持匿名可达。
- 登录/注册页、启动页会话校验（过期提示）与换 token 校验流程保持既有行为。

### Scenario: 未登录的我的 Tab 保持入口页

Given 应用处于未登录状态
When 用户进入 `/profile`
Then 展示登录入口页（登录按钮与设置入口）
And 可进入 `/profile/settings` 及其子路径

验收：A1

## 测试要求

- 路由测试：未登录进入 `/lucky-movies`、`/profile/**` 不被重定向；已登录访问 `/login`、`/register` 重定向 `/home`；登录成功后离开登录页；`/profile/settings` 匿名可达。
- 网络测试：鉴权 action 与 401 触发 `onAuthError`；候选 token 抑制不触发；业务请求不再提供匿名抑制入口。
- `flutter analyze --no-pub` 零告警；`dart format --output=none --set-exit-if-changed lib test` 通过。

### Scenario: 静态分析与路由/网络测试通过

Given 完成统一鉴权改造
When 运行 `flutter analyze --no-pub`、`dart format` 与路由/网络相关测试
Then analyze 零告警、format 无差异、测试通过

验收：A8

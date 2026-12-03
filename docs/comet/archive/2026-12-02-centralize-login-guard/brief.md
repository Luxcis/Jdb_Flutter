# 目标

把登录鉴权集中到「接口请求」层，删除各模块自行实现的登录拦截与路由层的受保护页判断：

1. 路由层不再判断页面是否需要登录：未登录可进入任意页面，页面照常发起请求；是否跳转登录页完全由接口返回决定。路由仅保留「已登录访问登录/注册页 → 首页」与登录成功离开登录页的处理。
2. 网络层统一处理鉴权失败：任意接口返回 `success=0` 且 `action` 为 `JWTVerificationError` / `NonExistentUser`（或 HTTP 401）时，自动清除登录态、清理关注缓存，并用 `push` 打开登录页（保留来源页在返回栈中）；页面与服务不再自行判断登录态、不再显示登录引导、不再抑制该跳转。
3. 删除因此不再需要的模块级拦截实现：`_AuthGuard`、`LoginGuideCard`、Top250 Tab 登录引导、近期浏览登录引导、短评点赞「请先登录」前置检查、随机短评匿名抑制。

# 范围

## 目录结构

### Modified

- `lib/router/app_router.dart` — 删除 `_isProtectedLocation` 及 `_redirect` 中的受保护路径分支（不再拦截 `/lucky-movies`、`/profile/**`）；删除 `_AuthGuard` 及其全部路由包装；`goLoginForAuthError` 改为 `push` 进入登录页（保留来源页），保留登录页去重与 `_redirect` 的 from 传递。
- `lib/core/network/api_client.dart` — 删除仅供匿名抑制使用的 `isAuthenticated` 与 `get(suppressGlobalAuthError:)` 参数。
- `lib/core/network/auth_request_context.dart` — 删除 `suppressGlobalAuthErrorOptions()`；保留候选 token 校验的请求级抑制。
- `lib/features/rankings/widgets/top250_tab.dart` — 删除登录引导分支与 `_wasLoggedIn` 登录态监听；进入即请求，鉴权失败交给全局跳转。
- `lib/features/profile/screens/profile_recent_viewed_screen.dart` — 删除 `LoginGuideCard` 分支与 `_wasLoggedIn` 监听；进入即请求，鉴权失败交给全局跳转。
- `lib/core/widgets/review_tile.dart` — 删除点赞前 `AuthProvider` 登录检查与「请先登录」SnackBar，直接发起点赞请求。
- `lib/features/reviews/services/reviews_service.dart` — 删除 discover 请求的匿名抑制，统一走全局鉴权错误处理。
- `lib/core/widgets/login_guide_card.dart` — 删除（无剩余引用）。
- `test/core/router/app_router_auth_test.dart`、`test/core/widgets/review_tile_test.dart`、`test/features/reviews/reviews_service_test.dart`、`test/features/reviews/reviews_screen_test.dart`、`test/features/home/lucky_movies_page_test.dart`、`test/features/rankings/rankings_screen_test.dart` — 同步鉴权行为断言；`test/core/widgets/login_guide_card_test.dart` 随组件删除。
- `docs/comet/changes/centralize-login-guard/specs/` — 新增 `auth-login-guard` 目标规格，并更新 `top250-list`、`reviews-discover`、`lucky-movies`、`review-text-selection` 的完整目标规格。

### Not created

- 不新增鉴权中间层、拦截器或全局事件总线：复用既有 `ResponseInterceptor` + `onAuthError` + `AppRouter`。
- 不新增登录页路由或登录弹窗。

# 非目标

- 不修改登录/注册表单、凭据缓存、启动会话校验、换 token 流程。
- 不改变公开页面（首页、排行榜 Top250 以外的 Tab、分类、演员、文章、看短评周期 Tab 等）的匿名浏览能力。
- 不修改后端接口契约。
- 不新增全局 401 弹窗、静默重试或自动重新登录。
- 不改变 `_allowAuthErrorLoginOnce` 现有的「登录页放行一次」语义。

# 验收示例

- A1：路由不再拦截页面：未登录可进入 `/lucky-movies`、`/profile/want-watch` 等任意页面，页面照常发起请求、不被重定向；是否跳转登录页完全由接口返回决定。
- A2：登录成功触发路由重新求值并离开登录页；已登录访问 `/login` 或 `/register` 重定向 `/home`。
- A3：任意接口返回 `success=0` 且 `action=JWTVerificationError`/`NonExistentUser`（或 HTTP 401）时，自动清除登录态、清理关注缓存，并用 `push` 打开登录页（`from` 为触发时所在页面）；来源页保留在返回栈中，返回可回到来源页；页面无需自行判断或抑制。
- A4：Top250 Tab 删除登录引导卡与登录态监听：未登录进入直接请求 Top250 接口，鉴权失败按 A3 自动跳转登录页；已登录进入自动加载，筛选、分页、刷新行为不变。
- A5：看短评「随机」Tab 删除匿名鉴权抑制：未登录切换到该 Tab 时，接口鉴权失败按 A3 自动跳转登录页；已登录时行为不变。
- A6：近期浏览页删除登录引导与登录态监听：未登录进入直接请求，鉴权失败按 A3 跳转登录页；已登录进入正常加载、清空操作不变。
- A7：短评点赞删除「请先登录」前置检查：未登录点击点赞直接发起请求，鉴权失败按 A3 跳转登录页；已登录点赞成功与失败提示不变。
- A8：`_AuthGuard` 与 `LoginGuideCard` 删除且无残留引用；`AppRouter` 不再包含受保护路径判定；`flutter analyze --no-pub` 零告警、`dart format` 无差异。
- A9：Top250 既有非登录行为（名次徽章、封面取图、点击跳转、筛选、触底分页、下拉刷新）保持不变。
- A10：随便看页面既有行为（入口、请求契约、3 列网格、换一批、空态与失败重试）保持不变。
- A11：看短评既有非登录行为（Tab 顺序与默认选中、请求契约、列表状态、下拉刷新、保活、周期 Tab 匿名浏览）保持不变。
- A12：评论卡片文本选择能力（长按选择、复制、搜索、展开/收起共存）保持不变。
- A13：相关测试全部通过（路由、Top250、随便看、看短评、近期浏览、评论点赞等既有与新增用例）。

# 约束与不变量

- 文案中文硬编码；Material 3；不新增依赖。
- 接口鉴权错误使用 `router.push` 打开登录页（保留来源页在返回栈中）；登录成功后按 `from` 回到来源页。
- 已在 `/login` 或 `/register` 时，鉴权错误处理不重复跳转。
- 候选 token 校验请求（`AuthRequestContext.candidateTokenOptions`）继续抑制全局登出与跳转，避免影响当前会话。
- 本机 flutter 命令统一加 `--no-pub`，避免 `pub get` 重写 `pubspec.lock`。
- 路由不判断页面是否需要登录，也不拦截任何页面；仅在已登录时把 `/login`、`/register` 重定向到 `/home`。

# 决策

- D1：删除模块级登录拦截与路由层受保护页判断；是否登录跳转完全由接口鉴权结果决定，页面只负责请求与渲染。
- D2：删除 `_AuthGuard` 与 `_isProtectedLocation`；不做「未登录不能停留在某页」的强制限制，页面先正常展示/请求，鉴权失败再由全局跳转登录页。
- D3：`suppressGlobalAuthError` 仅保留给候选 token 校验；删除业务请求的匿名抑制参数与 `isAuthenticated` 便捷属性。
- D4：随机短评「未登录可匿名浏览」例外取消，改为鉴权失败自动跳登录页（与统一规则一致，覆盖旧 reviews-discover 规格）。
- D5（用户确认，2026-12-02）：保留「我的」Tab 的未登录入口页（登录按钮 + 设置入口），设置等本地功能保持匿名可用。
- D6（用户要求，2026-12-02）：删除受保护页逻辑，是否跳转进入登录页统一由接口返回判断；接口返回正常数据时照常展示。
- D7（用户要求，2026-12-02）：接口返回需登录时使用 `push` 进入登录页，保留来源页在返回栈中，用户可返回来源页；不再使用 `go` 替换导航栈。

# 待解决问题

（无）

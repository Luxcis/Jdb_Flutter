# 目标

在首页顶部豆腐块「看热播」右侧新增「随便看」入口，打开独立的「随便看」二级页面：进入页面即调用 `GET /api/v1/movies/lucky`（无查询参数、无分页、服务端固定返回 20 条）展示影片网格；列表底部提供「换一批」按钮与图标，点击重新获取一整批影片并回到列表顶部。

# 范围

- 首页豆腐块在「看热播」之后、「AV资讯」之前插入「随便看」入口，点击以 push 进入二级页面并保留返回。
- 新增顶层路由 `/lucky-movies`：页面标题「随便看」；沿用项目对需登录页面的 `_AuthGuard` 模式，未登录进入时自动引导登录。
- 新增 lucky 影片数据源：`GET /api/v1/movies/lucky`，请求不携带任何查询参数；响应解包后按影片集合解析为整批 `MovieSummary`，不使用分页字段。
- 页面以 3 列网格展示整批影片，复用 `MovieCard`（点击进入影片详情）；包含首次加载、首次失败重试与空状态。
- 列表底部「换一批」按钮（文字 + 图标）：点击重新请求并整批替换列表，成功后滚动到顶部；请求期间按钮禁用并显示进度、重复点击不重复请求；失败时保留现有列表并提示「换一批失败，请重试」。
- 更新豆腐块既有回归测试，并新增 lucky 服务与页面测试。

## 目录结构

### 新建

- `lib/features/home/services/lucky_movies_service.dart`：lucky 数据源接口、真实实现（调用 `Endpoints.moviesLucky` 并解析整批 `MovieSummary`）与不可用兜底实现（无 API 客户端时返回空批），沿用现有服务装配点判空模式。
- `lib/features/home/screens/lucky_movies_screen.dart`：「随便看」二级页面，负责首次加载、错误/空状态、3 列网格、「换一批」交互与滚动到顶部。
- `test/features/home/lucky_movies_service_test.dart`：请求路径与无查询参数、响应解析、错误传播。
- `test/features/home/lucky_movies_page_test.dart`：自动加载、网格展示、换一批替换与滚顶、请求中禁用、失败保留列表、首次失败重试。
- `docs/comet/changes/home-lucky-movies/specs/lucky-movies/spec.md`：本能力完整目标规格。

### 修改

- `lib/core/network/endpoints.dart`：新增 `moviesLucky = '/api/v1/movies/lucky'`。
- `lib/features/home/widgets/tofu_scroll.dart`：入口列表在「看热播」后插入「随便看」（图标 `Icons.casino`、颜色 `Colors.purpleAccent`、路由 `/lucky-movies`、push）。
- `lib/router/routes.dart`：新增 `luckyMovies = '/lucky-movies'`。
- `lib/router/app_router.dart`：注册 `/lucky-movies` 路由到 `LuckyMoviesScreen`，并用 `_AuthGuard` 包装。
- `lib/features/home/index.dart`：导出 `LuckyMoviesScreen`。
- `test/features/home/tofu_scroll_test.dart`：更新卡片顺序/间距断言，新增「随便看」存在与点击跳转断言。
- `docs/comet/changes/home-lucky-movies/specs/home-tofu-scroll/spec.md`：豆腐块能力的完整目标规格（入口表新增「随便看」、序号顺延为 8 项，归档时发布到项目 specs）。

### 明确不建

- 不新建独立 feature 目录：入口与页面归属 `features/home`，与「最新影片」二级页一致。
- 不新增查询参数、分页、加载更多、下拉刷新或缓存；「换一批」始终是一次整批请求。
- 不修改服务端接口、签名或认证逻辑。

# 非目标

- 不实现本地随机打乱：「换一批」必须重新请求接口。
- 不实现无限滚动、分页、收藏、筛选、排序等额外能力。
- 不改动首页其他分区行为与其他豆腐块入口的跳转方式。
- 不新增国际化（文案中文硬编码，遵循项目 RULES）。

# 验收示例

- 首页豆腐块第二项为「随便看」，位于「看热播」右侧、「AV资讯」左侧；点击后以 push 进入 `/lucky-movies`，可返回首页。
- 进入页面自动发起 `GET /api/v1/movies/lucky`，请求未携带任何查询参数。
- 页面以 3 列网格展示该批 20 条影片，点击卡片进入对应影片详情页。
- 列表底部显示「换一批」按钮与图标；点击后重新请求，成功后整批替换为新一批并滚动回列表顶部。
- 「换一批」请求进行中按钮禁用并显示进度指示，重复点击不发起新请求；失败时保留当前列表并提示「换一批失败，请重试」。
- 首次加载失败显示错误与重试入口；接口成功返回空列表时显示空状态。

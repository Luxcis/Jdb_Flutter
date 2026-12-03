# 目标

在首页豆腐块「看短评」页面（`ReviewsScreen`）的 Tab 栏中新增「随机」Tab，并放在第一个位置：进入页面默认展示「随机」，请求 `GET /api/v1/reviews/discover` 获取一整批随机短评（接口无查询参数、无分页、服务端固定返回 20 条），以现有短评卡片列表展示；其余 6 个周期 Tab（最新、上周热评、月度热评、季度热评、年度热评、全部）的功能与行为保持不变。

# 范围

- 新增「随机」Tab：位置在现有全部周期 Tab 之前；Tab 文案为「随机」。
- 「随机」Tab 使用独立的一批式数据加载：请求 `GET /api/v1/reviews/discover`，不携带 `period/page/limit` 等任何查询参数；一次响应即完整一批，不触发分页/加载更多。
- 「随机」列表复用现有短评列表 UI（`ReviewTile`、分隔线、空状态、错误重试、下拉刷新、顶部刷新进度条、Tab 保活）。
- 接口 `/api/v1/reviews/discover` 匿名请求返回 `JWTVerificationError`（请登录帐号）；但按用户决定，随机 Tab 与其余 Tab 一致保持匿名浏览：不显示登录引导、不跳转登录页、不加路由守卫，直接发起请求，鉴权失败按统一错误 UI 展示与重试。
- 服务层新增 discover 数据获取方法；现有 `getHotReviews` 的周期/分页契约不变。
- 补充/更新服务单测与页面测试。

## 目录结构

### Modified

- lib/core/network/endpoints.dart — 新增 `reviewsDiscover = '/api/v1/reviews/discover'` 端点常量。
- lib/features/reviews/services/reviews_service.dart — 新增获取随机短评整批的方法：无查询参数，解析 `reviews` 集合（兼容 `items`/`data` 数组键），复用 `normalizeReviewJson` 与 `Review.fromJson`。
- lib/features/reviews/screens/reviews_screen.dart — Tab 栏与 TabBarView 新增首个「随机」Tab；随机列表走一批式加载（单页），周期列表保持原有 `_HotReviewList` 行为；随机 Tab 不加登录前置，与其他 Tab 一致匿名请求。
- test/features/reviews/reviews_service_test.dart — 新增 discover 请求与解析测试。
- test/features/reviews/reviews_screen_test.dart — 更新默认 Tab 与 Tab 顺序断言；新增随机 Tab 的加载、未登录、下拉刷新与无分页测试。
- docs/comet/changes/reviews-random-tab/specs/reviews-discover/spec.md — 新增「看短评·随机」能力完整目标规格。

### Not created

- 不新增短评卡片组件、模型或依赖：复用 `ReviewTile` 与现有 `Review` 模型。
- 不新增「换一批」按钮或分页组件：随机接口无分页，刷新通过下拉完成。

# 非目标

- 不修改 `/api/v1/reviews/hotly` 的周期参数、分页推断与既有 Tab 的顺序/文案/交互（除在末尾断言其保持外）。
- 不修改短评卡片 `ReviewTile` 的展示内容、点赞、举报、文字选择等行为。
- 不修改首页豆腐块「看短评」入口的图标、颜色、路由与跳转方式。
- 不实现「加载更多/触底分页」或「换一批」按钮；不引入新依赖、不改主题/字体/文案硬编码约定。
- 不处理 discover 接口返回条数为 0 之外的特殊数据格式（按现有 reviews 集合解析口径）。

# 验收示例

- A1：「看短评」页面 Tab 顺序为：随机、最新、上周热评、月度热评、季度热评、年度热评、全部；打开页面默认选中「随机」。
- A2：「随机」Tab 请求 `GET /api/v1/reviews/discover`，不携带任何查询参数（无 `period/page/limit`）；一次响应整批展示（固定 20 条），滚动到底部不发起任何分页请求。
- A3：进入「随机」Tab 时自动加载并以短评卡片列表展示；下拉刷新重新请求整批数据并整体替换列表，刷新过程中保留现有列表并显示顶部进度条；刷新失败保留现有列表并提供重试，首次加载失败显示错误与重试。
- A4：未登录/无 token 时「随机」Tab 与其余 Tab 一致保持匿名浏览：不显示登录引导、不跳转登录页、不添加路由守卫；直接发起 discover 请求，鉴权失败时按统一错误 UI 展示并可重试。
- A5：其余 6 个周期 Tab 行为与现状一致：`latest/weekly/monthly/quarterly/yearly/all` 请求参数、满 20 条推断下一页、下拉刷新、空状态「暂无短评」、错误重试均保持不变。
- A6：切换 Tab 后「随机」列表保持已加载内容（已加载过则不重复请求）；列表请求成功但返回空数组时显示「暂无短评」空状态。
- A7：服务层解析 discover 响应：从 `reviews` 集合读取（兼容 `items`/`data` 数组键），`movie` 等字段沿用 `normalizeReviewJson` + `Review.fromJson` 解析，不新增模型字段。
- A8：`flutter analyze --no-pub` 零告警；`dart format --output=none --set-exit-if-changed lib test` 通过；`test/features/reviews/reviews_service_test.dart` 与 `test/features/reviews/reviews_screen_test.dart` 全部通过。

# 约束与不变量

- 文案中文硬编码；Material 3；不改主题与字体（遵循 RULES.md）。
- 本机执行 flutter 命令统一加 `--no-pub`，避免 `pub get` 重写 `pubspec.lock`。
- 现有周期 Tab 的顺序（最新→全部）、`ReviewPeriod` 取值与 `getHotReviews` 契约不变；`endpoints.dart` 不改已有常量。
- 随机列表复用现有列表交互：`ListView.separated` + `ReviewTile`、`RefreshIndicator`、顶部 `LinearProgressIndicator`（key `reviews-refreshing`）、触底加载失败重试入口、`EmptyState('暂无短评')`、`ErrorRetryWidget`。
- 随机 Tab 与其他 Tab 一样使用 `AutomaticKeepAliveClientMixin` 保活。
- 测试不得依赖真实网络；沿用 `FakeAdapter` / 注入假 AuthProvider 的现有测试模式。

# 决策

- D1：「随机」放在 Tab 栏第一个并作为默认选中项（TabController 初始 index 0），打开看短评即展示随机短评。
- D2：随机 Tab 的刷新方式为下拉刷新整批替换（不加「换一批」按钮），与其余 Tab 的手势保持一致。
- D3：随机 Tab 不参与分页：首次请求后即视为完整列表，滚动到底不请求下一页。
- D4：随机短评与热门短评使用同一套卡片和列表状态 UI，仅数据获取与分页策略不同。
- D5（用户决定）：未登录时「随机」Tab 与其余 6 个 Tab 一致保持匿名浏览：不显示登录引导卡、不跳转登录、`/reviews` 不加全局登录守卫；直接请求 discover，若服务端返回鉴权错误则使用现有统一错误 UI（错误文案 + 重试）。未登录请求抑制全局鉴权错误处理，避免被全局登出/登录跳转打断；已登录时鉴权失败仍按全局会话失效处理。

# 开放问题

- Q1：未登录用户打开「看短评」时，「随机」Tab 应如何表现？——已由用户决定：与其他 Tab 一致匿名浏览（见 D5）。

# 验证预期

- `flutter analyze --no-pub` 零问题。
- `dart format --output=none --set-exit-if-changed lib test` 通过。
- `flutter test --no-pub test/features/reviews/reviews_service_test.dart test/features/reviews/reviews_screen_test.dart` 通过。
- 独立只读 Verifier 逐项核对 A1–A8；UI 条目以 widget 测试作为可执行证据。

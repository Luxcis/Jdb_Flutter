# Capability: reviews-discover（看短评·随机 Tab）

本能力描述「看短评」页面（`ReviewsScreen`）首位新增的「随机」Tab：页面默认选中「最新」，用户切换到「随机」时请求随机短评接口（服务端可能要求登录），一次获取一整批（服务端固定 20 条）并以现有短评卡片列表呈现；同时保持其余 6 个热门短评周期 Tab 的现有行为不变。文案中文硬编码，Material 3，遵循项目 RULES。

## Tab 结构与默认选中

- 页面顶部 Tab 栏使用可滚动 `TabBar`，Tab 顺序固定为：随机、最新、上周热评、月度热评、季度热评、年度热评、全部。
- 「随机」位于第一位；`TabController` 初始选中索引为 1（最新），打开「看短评」页面默认显示最新短评。
- 「随机」Tab 在首次切换到该页时才发起 discover 请求并展示随机短评；默认页不提前请求。
- 其余 6 个 Tab 的文案、顺序、`ReviewPeriod` 取值（`latest/weekly/monthly/quarterly/yearly/all`）与现有实现一致。
- 所有 Tab 页面保持 `AutomaticKeepAliveClientMixin` 保活：切换离开再返回不重建、不重复请求，保留已加载内容与滚动位置。

### Scenario: Tab 顺序与默认选中

Given 用户打开「看短评」页面
Then 顶部 Tab 依次显示「随机、最新、上周热评、月度热评、季度热评、年度热评、全部」
And 默认选中「最新」
And 「随机」位于第一位但不发起 discover 请求

验收：A1

## 随机短评请求契约

- 请求方法：`GET`。
- 路径：`/api/v1/reviews/discover`（`Endpoints.reviewsDiscover`）。
- 查询参数：无。请求不得携带 `period`、`page`、`limit` 或其他任何参数。
- 响应：沿用 `ResponseInterceptor` 解包后的 `data`；从 `reviews` 集合读取（兼容 `items`、`data` 数组键），单条经 `normalizeReviewJson` 与 `Review.fromJson` 解析为 `Review`，不新增模型字段。
- 一次响应即完整一批（服务端固定 20 条）；不读取分页字段、不推断下一页、不提供加载更多或触底分页。
- 无 API 客户端（未初始化）时按可重试错误处理，复用现有「网络客户端未初始化」路径。

### Scenario: 随机 Tab 只发一次整批请求

Given 用户从默认的「最新」Tab 切换到「随机」Tab
When 「随机」Tab 首次构建
Then 自动发起一次 `GET /api/v1/reviews/discover`
And 该请求不携带任何查询参数
And 响应中的短评以短评卡片列表展示

验收：A2

### Scenario: 滚动到底不请求下一页

Given 「随机」Tab 已展示完整一批短评
When 用户滚动到列表底部
Then 不发起任何分页请求
And 不追加重复内容

验收：A2

## 匿名访问与鉴权错误

- 「随机」Tab 与其余周期 Tab 一致保持匿名浏览：不显示登录引导卡、不跳转登录页、`/reviews` 路由不添加登录守卫。
- 未登录/无 token 时同样直接发起 `GET /api/v1/reviews/discover`；若服务端返回鉴权错误（`JWTVerificationError` 等），按现有统一错误 UI 展示（`ErrorRetryWidget` + 统一中文文案）并可重试，不额外增加登录提示或自动跳转。
- 未登录时该请求抑制全局鉴权错误处理（不触发全局登出与登录页跳转），使看短评页保持匿名可浏览；已登录时鉴权失败仍走全局会话失效处理。
- 已登录与未登录使用相同的加载、刷新与错误状态逻辑，仅由接口结果决定展示。

### Scenario: 未登录保持匿名浏览

Given 应用处于未登录状态
When 用户打开「看短评」页面
Then 「随机」Tab 不显示登录引导、不跳转登录页
And 直接发起 `GET /api/v1/reviews/discover` 请求
And 若服务端返回鉴权错误，则显示统一错误提示与重试入口
And 用户仍可切换到其他周期 Tab 匿名浏览热门短评

验收：A4

## 列表状态与刷新

- 首次进入「随机」Tab：立即发起整批请求；加载中且无数据时居中显示 `CircularProgressIndicator`。
- 首次加载失败且无数据：显示 `ErrorRetryWidget` 与统一中文错误文案，点击重试重新发起请求。
- 请求成功但结果为空：显示 `EmptyState`「暂无短评」。
- 请求成功且有条目：使用与热门短评一致的 `ListView.separated` 渲染：`ReviewTile` 卡片、16 水平缩进的 `Divider` 分隔线、`AlwaysScrollableScrollPhysics`。
- 下拉刷新：重新请求整批随机短评并整体替换当前列表；刷新过程中保留现有列表，并在列表顶部显示 `LinearProgressIndicator`（key `reviews-refreshing`）。
- 刷新失败且已有数据：保留现有列表，底部显示「加载失败，点击重试」入口；再次触发时按整体替换处理，不追加重复条目。
- 条目展示复用 `ReviewTile` 既有能力（影片信息区、点赞等），不修改其行为。

### Scenario: 下拉刷新整批替换

Given 「随机」Tab 已展示一批短评
When 用户下拉刷新
Then 重新发起一次 `GET /api/v1/reviews/discover`（仍无查询参数）
And 刷新过程中保留现有列表并显示顶部进度条
And 成功后列表整体替换为新一批短评

验收：A3

### Scenario: 首次加载失败可重试

Given 「随机」Tab 首次请求失败且当前无数据
Then 显示错误提示与重试入口
When 用户点击重试
Then 重新发起请求

验收：A3

### Scenario: 空结果展示空状态

Given 随机短评接口成功返回空数组
Then 「随机」Tab 显示「暂无短评」空状态

验收：A6

## 周期 Tab 回归

- 「最新、上周热评、月度热评、季度热评、年度热评、全部」继续请求 `/api/v1/reviews/hotly`，携带 `period`、`page`、`limit=20`。
- 满 20 条时按「不足一页即到底」推断下一页；触底追加；下拉刷新保留现有条目并替换首页；首次失败可重试；空列表显示「暂无短评」。
- 周期 Tab 无需登录即可浏览。

### Scenario: 周期 Tab 行为保持不变

Given 用户切换到任一周热评周期 Tab
Then 请求路径与 `period/page/limit` 参数与改动前一致
And 分页、下拉刷新、错误重试、空状态与未登录浏览行为与改动前一致

验收：A5

## 切换保活

- 从「随机」Tab 切换到其他 Tab 再切回，不重新请求 discover，保留已加载列表与滚动位置。

### Scenario: 切换 Tab 后返回不重复请求

Given 「随机」Tab 已成功加载一批短评
When 用户切换到「最新」Tab 后再切回「随机」
Then 不发起新的 `GET /api/v1/reviews/discover` 请求
And 原有短评列表保持展示

验收：A6

## 测试与静态检查

- 服务单测：discover 请求方法/路径正确，`queryParameters` 为空；解析 `reviews` 集合（含 `movie` 字段）并兼容 `items`/`data` 数组键；请求错误向上抛出。
- 页面测试：Tab 顺序与默认选中「最新」；默认请求 latest 且不提前请求 discover；切换到随机后请求 discover 且无查询参数；未登录不显示登录引导、直接匿名请求并按错误 UI 处理；其他 Tab 匿名可用；下拉刷新整批替换与顶部进度条；滚动到底无分页请求；切换 Tab 保活；空状态。
- `flutter analyze --no-pub` 零告警；`dart format --output=none --set-exit-if-changed lib test` 通过；相关测试文件全部通过。

### Scenario: 相关检查通过

Given 完成随机 Tab 实现与测试
When 运行 `flutter analyze --no-pub`、`dart format --output=none --set-exit-if-changed lib test` 与 reviews 相关测试
Then analyze 零告警、format 无差异、全部测试通过

验收：A8

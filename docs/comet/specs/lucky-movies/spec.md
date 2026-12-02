# Capability: lucky-movies（随便看随机影片页）

本能力描述首页豆腐块「随便看」入口打开的二级页面：进入即请求服务端随机影片接口，以 3 列网格展示整批影片；列表底部「换一批」重新获取一整批并回到顶部。文案中文硬编码，Material 3，遵循项目 RULES。

## 入口与路由

- 首页豆腐块入口列表在「看热播」之后新增「随便看」：图标 `Icons.casino`、固定颜色 `Colors.purpleAccent`、路由 `/lucky-movies`、跳转方式 `push`（保留返回栈）。
- 顶层路由常量 `AppRoutes.luckyMovies = '/lucky-movies'`，由 `AppRouter` 注册，页面为 `LuckyMoviesScreen`。
- 路由不拦截登录态：未登录进入时页面正常构建并发起请求；接口返回鉴权错误时由统一鉴权（auth-login-guard）跳转登录页，接口返回数据时正常展示。
- 页面 `AppBar` 标题为「随便看」。
- 每次进入页面创建新实例并自动加载；不依赖首页数据，不使用跨页面缓存。

## 请求契约

- 请求方法：`GET`。
- 路径：`/api/v1/movies/lucky`（`Endpoints.moviesLucky`）。
- 查询参数：无。请求不得携带 `page`、`limit`、类型或其他任何参数。
- 响应：沿用 `ResponseInterceptor` 解包后的 `data`；从 `movies` 集合读取（兼容 `items`、`data` 数组键），单条经 `normalizeMovieSummaryJson` 与 `MovieSummary.fromJson` 解析为 `MovieSummary`。
- 一次响应即整批完整数据（服务端固定 20 条）；不读取、不依赖分页字段，不提供加载更多。
- 数据源通过接口注入以便测试；无 API 客户端（未初始化）时使用不可用数据源返回空批，页面按空状态处理。

## 页面展示

- 页面主体为可滚动的 3 列网格：外边距 8，行/列间距 8，`childAspectRatio` 0.56，条目复用 `MovieCard`（封面、标题、番号）；点击卡片进入 `/movie/:id`。
- 网格之后（列表末尾）为「换一批」操作区：水平居中，高度 72。
- 首次加载中：页面居中显示 `CircularProgressIndicator`。
- 首次加载失败（当前无数据）：显示 `ErrorRetryWidget` 与统一中文错误文案；点击重试重新请求。
- 请求成功但结果为空：显示 `EmptyState`。

## 换一批

- 按钮内容：文本「换一批」+ `Icons.refresh` 图标；样式与首页「换一组」一致（`TextButton` 行内排布，文字与图标间距 6）。
- 点击后重新发起一次与首次加载相同的整批请求。
- 请求进行中：按钮禁用（`onPressed == null`），原图标位置显示 18×18 `CircularProgressIndicator`（strokeWidth 2）；重复点击不发起新请求。
- 成功：用新一批数据整体替换当前列表（不追加、不去重、不清空旧数据造成闪烁），并将列表滚动位置立即回到顶部（存在滚动客户端时 `jumpTo(0)`）。
- 失败：当前列表保持不变，显示 SnackBar「换一批失败，请重试」，按钮恢复可用。

### Scenario: 豆腐块入口进入二级页

Given 首页已展示豆腐块且入口顺序为「看热播」之后紧跟「随便看」
When 用户点击「随便看」
Then 以 push 方式进入 `/lucky-movies` 二级页面
And 页面标题显示「随便看」
And 返回操作回到首页

验收：A10

### Scenario: 进入页面自动请求整批数据

Given 用户进入「随便看」页面
When 页面首次构建
Then 自动发起一次 `GET /api/v1/movies/lucky`
And 该请求不携带任何查询参数
And 响应中的影片以 3 列网格展示

验收：A10

### Scenario: 未登录进入不被路由拦截

Given 应用处于未登录状态
When 用户进入 `/lucky-movies`
Then 页面正常构建并发起 `GET /api/v1/movies/lucky`
And 若接口返回鉴权错误，由统一鉴权跳转登录页
And 已登录进入时正常展示页面

验收：A1

### Scenario: 点击影片卡片进入详情

Given 「随便看」页面已展示影片网格
When 用户点击任一影片卡片
Then 进入对应影片的 `/movie/:id` 详情页

验收：A10

### Scenario: 换一批成功替换并回到顶部

Given 页面已展示一批影片且列表已向下滚动
When 用户点击列表底部「换一批」
Then 重新发起一次 `GET /api/v1/movies/lucky`
And 成功后列表整体替换为新一批影片
And 列表滚动位置回到顶部

验收：A10

### Scenario: 换一批请求中防重入

Given 「换一批」请求正在进行
When 请求完成前再次点击「换一批」
Then 不发起新的请求
And 按钮保持禁用并显示进度指示

验收：A10

### Scenario: 换一批失败保留现有列表

Given 页面已展示一批影片
When 「换一批」请求失败
Then 当前列表保持原有影片不变
And 显示提示「换一批失败，请重试」
And 按钮恢复可用

验收：A10

### Scenario: 首次加载失败可重试

Given 页面首次请求失败且当前无任何数据
Then 显示错误提示与重试入口
When 用户点击重试
Then 重新发起请求

验收：A10

### Scenario: 空结果展示空状态

Given 接口成功返回空列表
Then 页面显示空状态

验收：A10

## 测试要求

- 服务单测：断言请求路径为 `/api/v1/movies/lucky` 且 `queryParameters` 为空；解析影片摘要字段（含 `thumb_url` 回退）；请求错误向上抛出。
- 页面测试：首次自动请求且仅一次；20 个 `MovieCard`；点击「换一批」触发第二次请求并整批替换；成功后滚动位置为 0；请求中按钮禁用且重复点击不新增请求；失败保留旧列表并出现 SnackBar；首次失败显示重试入口。
- 路由测试：未登录进入 `/lucky-movies` 不被路由拦截（页面正常构建）；已登录进入正常渲染。

### Scenario: 相关测试通过

Given 完成随便看路由保护方式调整
When 运行 lucky movies 相关测试与路由鉴权测试
Then 全部通过

验收：A13

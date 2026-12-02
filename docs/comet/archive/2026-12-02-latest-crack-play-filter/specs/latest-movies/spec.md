# Capability: latest-movies（最新影片 / 磁链更新列表页）

本能力描述「最新影片」二级页（`/latest-movies`）的完整行为：页面标题与六个类型 Tab、每个 Tab 的筛选栏（筛选项与排序）、筛选/排序即时刷新、影片网格与分页，以及各 Tab 的保活与独立状态。同一页面通过 `section` 参数复用于「磁链更新」入口；两个入口的筛选栏选项不同。

## 页面结构与数据

- 路由为 `/latest-movies`，读取查询参数 `section`（默认 `latest`）与 `title`（默认「最新影片」）；「磁链更新」入口传 `section=magnets`、`title=磁链更新`。
- 页面 AppBar 显示标题，底部为可滚动的 `TabBar`，共 6 个 Tab：全部（`all`）、有码（`0`）、无码（`1`）、欧美（`2`）、FC2（`3`）、动漫（`4`）。
- 每个 Tab 对应独立的 `LatestTypeTab`，使用 `PageStorageKey` 与 `AutomaticKeepAliveClientMixin` 保活；切换 Tab 不销毁其它 Tab 的筛选、排序、列表与滚动状态。
- 数据源接口为 `GET /api/v1/movies/latest`，查询参数：`type`（当前 Tab 值）、`filter_by`（当前筛选值）、`sort_by`（排序值）、`page`、`limit`（固定 48）；响应按 `movies`/`items` 集合解析为 `MovieSummary` 分页结果。
- 每个 Tab 使用 `PaginationController<MovieSummary>`：首次进入请求第 1 页；滚动到底部加载下一页；筛选或排序变化时重置到第 1 页并清空旧列表后重新加载。
- 影片以 `MovieGridView` 网格展示（复用 `MovieCard`），点击卡片进入对应影片详情页。

## 筛选栏

- 筛选栏位于每个 Tab 顶部，水平内边距 8、上边距 8；行内左侧为筛选标签行（占据剩余宽度），间距 8 后右侧为排序下拉（`SortSelect`，键 `latest-tab-sort`）。
- 筛选项为独立圆角标签（`ChoiceChip`，无勾选图标、紧凑密度），标签行放入横向 `SingleChildScrollView`（键 `latest-tab-filter`）：内容超宽时可通过左右滑动查看与选择，窄屏（390dp、320dp）不出现 overflow；排序下拉固定在行右侧，不随标签行滑动。
- 「最新影片」页（`section=latest`）筛选项共 5 个，按顺序为：全部（`all`）、可播放（`can_play`）、LTX可播放（`crack_play`）、含磁链（`magnets`）、含字幕（`subtitle`）。
- 「磁链更新」页（`section=magnets`）筛选项共 4 个，不含 LTX可播放：全部（`all`）、可播放（`can_play`）、含磁链（`magnets`）、含字幕（`subtitle`）。
- 排序下拉选项为：发布日期（`release`）、更新时间（`update`）。
- 默认筛选与排序：`section=latest` 默认筛选 `can_play`、排序 `update`；`section=magnets` 默认筛选 `magnets`、排序 `update`。
- 筛选为「全部」（`all`）时，排序值强制显示并请求 `release`，排序下拉禁用（不可改）；筛选为其它任意值时，排序下拉可用，请求使用当前所选排序。

## 筛选与排序交互

- 点击筛选项：仅当值变化时更新状态，并触发当前 Tab 的第 1 页重新加载；请求参数 `filter_by` 为新筛选值，`type` 保持不变。
- 选择「LTX可播放」后，请求携带 `filter_by=crack_play`；服务端仅返回 `crack_model.key=ltx` 的影片（接口行为，客户端不额外过滤）。
- 切换排序：仅当值变化时更新状态，并触发当前 Tab 的第 1 页重新加载；仅当筛选不是 `all` 时排序可交互。
- 筛选/排序变化只影响当前 Tab；其它 Tab 已加载的筛选、排序与列表保持不变。

### Scenario: 最新影片页新增 LTX可播放筛选项

Given 用户进入「最新影片」页（`/latest-movies?section=latest`）
When 查看筛选栏
Then 显示「全部」「可播放」「LTX可播放」「含磁链」「含字幕」5 个圆角标签
And 「LTX可播放」位于「可播放」之后

验收：A1

### Scenario: 磁链更新页不显示 LTX可播放

Given 用户进入「磁链更新」页（`/latest-movies?section=magnets`）
When 查看筛选栏
Then 显示「全部」「可播放」「含磁链」「含字幕」4 个标签
And 不显示「LTX可播放」

验收：A1

### Scenario: 选择 LTX可播放触发筛选请求

Given 用户在「最新影片」页的任意 Tab，当前筛选不是「LTX可播放」
When 点击「LTX可播放」
Then 当前 Tab 重置到第 1 页并重新请求
And 请求参数 `filter_by=crack_play`，`type` 保持当前 Tab 值，`sort_by` 保持当前排序
And 排序下拉保持可用

验收：A2

### Scenario: 筛选标签横向滑动

Given 用户处于任意窄屏宽度（390dp 或 320dp）
When 查看并左右滑动筛选栏的标签行
Then 页面不出现 overflow 异常
And 所有筛选项均可通过滑动查看并点击选择
And 右侧排序下拉固定显示，不随标签行滑动

验收：A3

### Scenario: 既有筛选与排序行为保持不变

Given 用户进入「最新影片」页或「磁链更新」页
When 使用筛选项与排序下拉
Then 最新影片页默认 `can_play`+`update`，「磁链更新」页默认 `magnets`+`update`
And 选择「全部」时排序强制 `release` 且下拉禁用
And 选择其它筛选时排序可选并立即生效
And 切换 Tab 时各 Tab 的筛选、排序与列表状态独立保留

验收：A4

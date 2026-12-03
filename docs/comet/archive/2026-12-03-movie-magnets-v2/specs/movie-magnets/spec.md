# Capability: movie-magnets（影片详情磁链列表）

本能力描述影片详情页「磁链下载」Tab 的完整行为：通过 V2 接口拉取磁链、按字段展示条目信息与徽章、点击复制完整链接，以及 ed2k 类型条目的专属标识。文案中文硬编码，样式遵循项目 RULES（Material 3）。

## 概述

- 磁链列表位于影片详情页「磁链下载」Tab（`MovieMagnetList`），数据来源为 `MovieDetailService.getMagnets`。
- 每个条目展示名称、徽章行、文件数与大小、日期；点击条目复制该条目的完整下载链接并给出提示。
- `type` 为 `ed2k` 的条目在徽章行首位显示 `ED2K` 徽章，复制目标为接口返回的 `ed2k://` 完整链接。

## 请求契约

- 请求方法：`GET`。
- 路径：`/api/v2/movies/{movie_id}/magnets`，`movie_id` 为当前影片详情页的影片 ID。
- 查询参数：无。
- 鉴权：沿用全局 `ApiClient` 拦截器注入的 BearerAuth 与 `jdsignature`；页面不做路由级登录拦截，接口鉴权错误由统一鉴权机制处理。
- 响应：解析 `data.magnets` 数组；`magnets` 缺失或为空时按空列表处理。
- 切到「磁链下载」Tab 时按现有懒加载策略发起请求；同一页面内不重复请求已成功加载的数据。
- 加载中展示进度指示；空列表展示「暂无磁链」。
- 请求失败展示「磁链加载失败」与「重试」；重试只重新请求磁链接口，不重新请求主详情、短评与相关清单。

## 字段映射

| V2 字段 | 类型 | 映射与用途 |
| --- | --- | --- |
| `name` | string | 条目名称（标题） |
| `hash` | string | 磁链标识；仅在 `url` 缺失时用于构造磁力链接 |
| `size` | integer | 大小，单位 MB；按现有规则格式化：≥1024 换算为 GB，整数不带小数，否则保留两位小数 |
| `cnsub` | boolean | 为 true 时展示「字幕」徽章 |
| `hd` | boolean | 为 true 时展示「高清」徽章 |
| `files_count` | integer | 文件数，展示为「N 个文件」；值为 0 时展示「0 个文件」 |
| `created_at` | string | 发布日期，原样展示 |
| `type` | string | 链接类型；`ed2k` 表示 ed2k 链接，其余（含 `magnet`）按磁力链接处理 |
| `url` | string | 完整下载链接（磁力或 ed2k），点击复制时优先使用 |
| `pikpak_url` | string | 不展示、不使用 |

- 字段缺失时的容错：`name` 缺失时以 `hash` 作为标题；`size` 缺失时不展示大小；`created_at` 缺失时不展示日期；`files_count` 缺失时按 1 处理（沿用现有默认值）。

## 列表展示

- 每个条目从上到下为：图标 + 标题行、徽章行、副标题行（「N 个文件 / 大小」在左，日期在右）。
- 徽章行使用 `Wrap` 布局，水平间距 8、垂直间距 6，顺序固定为：
  1. `ED2K`（仅 `type == ed2k` 时展示，始终位于首位）；
  2. 「高清」（`hd` 为 true）；
  3. 「字幕」（`cnsub` 为 true）。
- `ED2K` 徽章使用青绿色系样式（前景 `Colors.teal.shade700` 一类、浅色背景），与蓝色「高清」、粉色「字幕」区分。
- 列表条目之间使用现有 `MagnetListDivider`（高度 1、左右缩进 16）。
- 列表使用 `PageStorageKey('movie-detail-magnets')` 保持滚动位置，沿用现有行为。

## 复制行为

- 点击条目（`InkWell`）将链接写入系统剪贴板，并展示 SnackBar 提示。
- 复制目标按以下优先级确定：
  1. 条目 `url` 非空：原样复制 `url`（完整 URI，不重新编码、不裁剪）；
  2. `url` 为空：按 hash 构造 `magnet:?xt=urn:btih:<hash>`；若 hash 本身已以 `magnet:?` 开头则原样复制。
- `type == ed2k` 的条目必须复制接口返回的 `ed2k://` `url`，不得按 MD5 hash 拼成磁力链接。
- 提示文案：
  - 磁力条目：「磁力链接已复制」；
  - ed2k 条目：「ED2K 链接已复制」。
- 无障碍语义：磁力条目为「复制磁力链接 <名称>」，ed2k 条目为「复制 ED2K 链接 <名称>」。

## 与磁链搜索页共享

- `MagnetListTile` 与 `MagnetListDivider` 同时被磁链搜索结果页（`/search/magnet/results`）使用。
- 搜索页接口不变；其数据不含 `type`/`url` 时，条目行为与改造前一致：不展示 `ED2K` 徽章、按 hash 构造磁力链接、提示「磁力链接已复制」。
- 徽章顺序与复制规则在两类页面使用同一实现，不复制第二套逻辑。

## 不变量

- 详情页各 Tab 的加载与重试彼此独立，磁链加载不影响主详情、短评与相关清单。
- 不新增网络依赖、本地化资源、主题配置或状态管理方案。
- 不改变影片详情页路由、Tab 结构与其它 Tab 的 UI。

## 场景

### Scenario: 详情磁链列表请求 V2 接口

Given 用户打开影片详情页并切换到「磁链下载」Tab
When 磁链数据开始加载
Then 客户端向 `/api/v2/movies/{movie_id}/magnets` 发起 GET 请求，且不再请求 `/api/v1/movies/{id}/magnets`
And 请求沿用现有 BearerAuth 与 jdsignature

验收：A1

### Scenario: 磁链加载失败可独立重试

Given V2 磁链接口首次返回失败
When 用户点击「重试」
Then 仅重新请求磁链接口并按新响应展示
And 主详情、短评与相关清单不重新请求

验收：A1

### Scenario: V2 字段映射展示

Given V2 响应包含 `name`、`size`（整数 MB）、`hd`、`cnsub`、`files_count`、`created_at`
When 磁链列表渲染
Then 名称、格式化后的大小、「高清」/「字幕」徽章、文件数与日期按字段展示
And `files_count` 为 0 时展示「0 个文件」

验收：A2

### Scenario: ed2k 条目的 ED2K 徽章位于首位

Given 某磁链条目 `type` 为 `ed2k`，且 `hd` 与 `cnsub` 均为 true
When 列表渲染该条目
Then 徽章行从左到右依次为 `ED2K`、「高清」、「字幕」

验收：A3

### Scenario: 点击 ed2k 条目复制完整 ed2k 链接

Given ed2k 条目返回以 `ed2k://` 开头的完整 `url`
When 用户点击该条目
Then 剪贴板内容等于该 `url`，不按 hash 构造磁力链接
And 提示「ED2K 链接已复制」

验收：A4

### Scenario: 点击磁力条目复制完整磁力链接

Given 磁力条目返回完整磁力 `url`，或 `url` 缺失仅有 hash
When 用户点击该条目
Then 剪贴板内容为 `url` 或按 hash 构造的磁力链接
And 提示「磁力链接已复制」

验收：A4

### Scenario: 磁链搜索页无回归

Given 磁链搜索结果数据不含 `type`/`url` 字段
When 列表渲染并点击条目
Then 不展示 `ED2K` 徽章，剪贴板内容为按 hash 构造的磁力链接，提示「磁力链接已复制」

验收：A5

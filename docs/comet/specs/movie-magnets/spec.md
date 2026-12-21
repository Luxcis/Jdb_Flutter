# Capability: movie-magnets（影片详情磁链列表）

本能力描述影片详情页「磁链下载」Tab 的完整行为：通过 V2 接口拉取磁链、按字段展示条目信息与徽章、点击条目弹出底部操作面板（复制 / 使用 PikPak 打开），以及 ed2k 类型条目的专属标识。文案中文硬编码，样式遵循项目 RULES（Material 3）。

## 概述

- 磁链列表位于影片详情页「磁链下载」Tab（`MovieMagnetList`），数据来源为 `MovieDetailService.getMagnets`。
- 每个条目展示名称、徽章行、文件数与大小、日期；点击条目从底部弹出操作面板，提供「复制」与「使用 PikPak 打开」两项操作。
- `type` 为 `ed2k` 的条目在徽章行首位显示 `ED2K` 徽章，复制与传给 PikPak 的目标为接口返回的 `ed2k://` 完整链接。
- `MagnetListTile` 同时被磁链搜索结果页使用，两处共享同一操作面板与复制/PikPak 打开逻辑。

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
| `url` | string | 完整下载链接（磁力或 ed2k），复制与交给 PikPak 时优先使用 |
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

## 条目操作面板

- 点击条目（`InkWell`）不再直接复制，而是调用 `showModalBottomSheet` 从底部弹出操作面板（带拖拽把手），面板内提供两项操作：
  1. 「复制」；
  2. 「使用 PikPak 打开」。
- 面板项按上述顺序纵向排列；点击遮罩或下滑关闭面板时不执行任何操作。
- 选择任一操作后先关闭面板，再执行对应动作；结果提示通过当前页面的 `ScaffoldMessenger` 以 SnackBar 展示，并先隐藏当前已有 SnackBar。
- 条目无障碍语义：磁力条目为「磁力链接操作 <名称>」，ed2k 条目为「ED2K 链接操作 <名称>」，按钮语义为 true。

## 复制行为

- 选择「复制」后，将链接写入系统剪贴板，并展示 SnackBar 提示；复制逻辑与改造前完全一致。
- 复制目标按以下优先级确定：
  1. 条目 `url` 非空：原样复制 `url`（完整 URI，不重新编码、不裁剪）；
  2. `url` 为空：按 hash 构造 `magnet:?xt=urn:btih:<hash>`；若 hash 本身已以 `magnet:?` 开头则原样复制。
- `type == ed2k` 的条目必须复制接口返回的 `ed2k://` `url`，不得按 MD5 hash 拼成磁力链接。
- 提示文案：
  - 磁力条目：「磁力链接已复制」；
  - ed2k 条目：「ED2K 链接已复制」。

## 使用 PikPak 打开

- 选择「使用 PikPak 打开」后，把该条目的完整链接（与复制目标一致，按 `url` 优先、hash 回退、ed2k 使用完整 `ed2k://` 链接的规则确定）通过 Android 系统 Intent 交给 PikPak。
- 目标应用包名：`com.pikcloud.pikpak`。
- Intent 契约：`Intent.ACTION_SEND`，MIME 类型 `text/plain`，`Intent.EXTRA_TEXT` 为完整链接，`setPackage("com.pikcloud.pikpak")` 限定只交给 PikPak，并带 `FLAG_ACTIVITY_NEW_TASK`。
- 安装检测：通过 Android `PackageManager` 查询 `com.pikcloud.pikpak` 是否已安装；Manifest 的 `<queries>` 中声明该包名以保证 Android 11+ 包可见性。
- 结果处理：
  - 未安装 PikPak：不启动任何 Activity，SnackBar 提示「未安装 PikPak」；
  - 已安装但 Intent 调起失败（如 `ActivityNotFoundException`）：SnackBar 提示「无法打开 PikPak」；
  - 调起成功：不额外提示。
- 跨平台通道：Dart 侧通过 `MethodChannel('io.github.luxcis.jade/pikpak')` 调用方法 `openLink`（参数 `link` 为完整链接），原生返回 `opened`、`not_installed` 或 `failed`；Dart 侧将结果映射为对应提示。

## 与磁链搜索页共享

- `MagnetListTile` 与 `MagnetListDivider` 同时被磁链搜索结果页（`/search/magnet/results`）使用。
- 搜索页接口不变；点击搜索页磁链条目同样弹出底部操作面板，复制规则与使用 PikPak 打开规则与详情页完全一致。
- 搜索页数据不含 `type`/`url` 时，复制与 PikPak 打开目标为按 hash 构造的 `magnet:?xt=urn:btih:<hash>`，不展示 `ED2K` 徽章，提示「磁力链接已复制」。
- 操作面板、复制与 PikPak 打开逻辑在两类页面使用同一实现，不复制第二套逻辑。

## 不变量

- 详情页各 Tab 的加载与重试彼此独立，磁链加载不影响主详情、短评与相关清单。
- 不新增网络依赖、本地化资源、主题配置或状态管理方案。
- 不改变影片详情页路由、Tab 结构与其它 Tab 的 UI。
- 不改变磁链列表接口、字段映射、徽章样式、列表排版与滚动位置保持行为。
- 未安装 PikPak 时不跳转应用商店，仅提示未安装。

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

### Scenario: 点击条目从底部弹出操作面板

Given 影片详情页或磁链搜索结果页展示磁链条目
When 用户点击该条目
Then 从底部弹出操作面板，面板包含「复制」与「使用 PikPak 打开」两项
And 点击遮罩或下滑关闭面板不执行复制或打开操作

验收：A4

### Scenario: 选择复制保持原有复制逻辑

Given 磁力条目返回完整磁力 `url`，或 `url` 缺失仅有 hash
When 用户在操作面板选择「复制」
Then 面板关闭，剪贴板内容为 `url` 或按 hash 构造的磁力链接，提示「磁力链接已复制」
And ed2k 条目选择「复制」时剪贴板内容等于完整 `ed2k://` `url`，提示「ED2K 链接已复制」

验收：A5

### Scenario: 使用 PikPak 打开交给 PikPak

Given 设备已安装 PikPak（包名 `com.pikcloud.pikpak`）
When 用户在操作面板选择「使用 PikPak 打开」
Then 面板关闭，客户端通过系统 Intent（`ACTION_SEND`、`text/plain`、`EXTRA_TEXT` 为条目完整链接、限定包名 `com.pikcloud.pikpak`）调起 PikPak
And ed2k 条目传入的 `EXTRA_TEXT` 为完整 `ed2k://` 链接

验收：A6

### Scenario: 未安装 PikPak 提示未安装

Given 设备未安装 PikPak
When 用户在操作面板选择「使用 PikPak 打开」
Then 不启动任何 Activity，并展示 SnackBar「未安装 PikPak」

验收：A7

### Scenario: 已安装但调起失败提示无法打开

Given 设备已安装 PikPak 但系统 Intent 调起失败
When 用户在操作面板选择「使用 PikPak 打开」
Then 展示 SnackBar「无法打开 PikPak」

验收：A7

### Scenario: 磁链搜索页共享操作面板且无回归

Given 磁链搜索结果数据不含 `type`/`url` 字段
When 列表渲染并点击条目
Then 不展示 `ED2K` 徽章，弹出操作面板；选择「复制」时剪贴板内容为按 hash 构造的磁力链接并提示「磁力链接已复制」
And 选择「使用 PikPak 打开」时传给 PikPak 的链接同样为按 hash 构造的磁力链接

验收：A8

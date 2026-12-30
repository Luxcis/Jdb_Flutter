# Capability: top250-list（Top250 排行榜列表）

本能力描述 Top250 排行榜 Tab 的列表项呈现：名次徽章（含三位数名次）、封面图来源选择与兜底、筛选底部弹窗（类型/年份/起始排名/未标看过），以及列表交互（名次来源、点击跳转、筛选与分页）；登录状态由统一鉴权（auth-login-guard）负责，Tab 自身不显示登录引导。文案中文硬编码，Material 3，遵循项目 RULES。

## 名次徽章

- 徽章叠放在封面左上角（`top: 2, left: 2`）；前三名金/银/铜底色配深色前景，其余半透明黑底配白字；文字与底色对比度不低于 WCAG AA 4.5:1。
- 徽章最小尺寸 22×22；一、两位数名次保持该尺寸。
- 三位数名次（100–250）时徽章宽度随文字自适应扩展（水平内边距），数字单行完整显示，不换行、不裁剪、不溢出。
- 名次文字跟随系统文字缩放，徽章随缩放增大，不通过缩小字号规避溢出。
- 语义：读屏朗读「第 N 名」，不重复朗读数字本身。

### Scenario: 三位数名次单行完整显示

Given Top250 列表项的服务端名次为三位数（100–250）
When 列表项渲染名次徽章
Then 徽章宽度可大于 22，名次数字以单行完整显示
And 无溢出错误、无文字裁剪

验收：A4

### Scenario: 一两位名次徽章与配色语义保持

Given 名次为 1–99
When 渲染名次徽章
Then 徽章尺寸不小于 22×22
And 前三名金银铜配色、前景对比度与「第 N 名」读屏语义与改动前一致

验收：A4

## 封面图来源

- 封面槽位为 80×100、圆角 4，槽位尺寸与圆角不随取图规则变化。
- 取图规则：`thumb_url` 非空时使用小封面缩略图；`thumb_url` 缺失或为空串时回退大封面 `cover_url`。
- 兜底：地址为空或加载失败时显示 `assets/images/noimage_147x200.jpg`（缩略图变体兜底）。
- 解码尺寸上限保持 `memCacheWidth: 180` / `memCacheHeight: 220`。

### Scenario: 优先使用小封面

Given 影片数据携带非空 `thumb_url`
When Top250 列表项渲染封面
Then 封面使用 `thumb_url` 小封面

验收：A4

### Scenario: 小封面缺失时回退大封面

Given 影片数据的 `thumb_url` 缺失或为空串
When Top250 列表项渲染封面
Then 封面改用大封面 `cover_url`
And 加载失败时兜底图仍为 `noimage_147x200.jpg`

验收：A4

## 筛选弹窗

- 入口：排行榜页 AppBar 的筛选图标按钮（仅选中 Top250 Tab 时显示），点击从底部弹出固定高度为屏幕高度 2/3 的 `Top250FilterSheet`。
- 类型筛选项按以下顺序展示为 `CompactChoiceChip`：
  1. 全部（`type=all`，`type_value` 为空）；
  2. 有码（`type=video_type`，`type_value=0`）；
  3. 无码（`type=video_type`，`type_value=1`）；
  4. 欧美（`type=video_type`，`type_value=2`）；
  5. FC2（`type=video_type`，`type_value=3`）；
  6. VR（`type=vr`，`type_value=4`）；
  7. LTX破解（`type=ltx`，`type_value=5`）。
- 年份筛选项：当前年份倒序至 2008；选择后 `type=year`，`type_value=年份`。
- 起始排名：1 / 51 / 101 / 151 / 201，对应 `start_rank`。
- 「未标『看过』」开关对应 `ignore_watched`。
- 任一筛选项变化立即触发 Top250 列表刷新，弹窗保持打开；选中态按当前筛选值展示（比较 `type` 与 `type_value`；既有四类类型选项的 `type` 仍为 `video_type`，VR 为 `vr`，LTX破解 为 `ltx`）。

### Scenario: 类型筛选项包含 VR 与 LTX破解

Given 用户打开 Top250 筛选弹窗
When 查看类型筛选项
Then 依次显示「全部」「有码」「无码」「欧美」「FC2」「VR」「LTX破解」
And 「VR」「LTX破解」位于「FC2」之后

验收：A1

### Scenario: 选择 VR 发起 type=vr 请求

Given Top250 筛选弹窗已打开
When 点击「VR」
Then 以 `type=vr`、`type_value=4` 重新请求 Top250 列表
And 弹窗保持打开且「VR」为选中态

验收：A2

### Scenario: 选择 LTX破解 发起 type=ltx 请求

Given Top250 筛选弹窗已打开
When 点击「LTX破解」
Then 以 `type=ltx`、`type_value=5` 重新请求 Top250 列表
And 弹窗保持打开且「LTX破解」为选中态

验收：A3

## 列表既有行为

- 名次来源：优先使用服务端 `ranking`，缺失时按筛选起始排名 + 序号推导；「未标看过」过滤后允许名次跳号。
- 点击列表项进入影片详情 `/movie/{id}`。
- 未登录进入 Top250 Tab 直接发起请求；接口返回鉴权错误时由统一鉴权（auth-login-guard）自动跳转登录页，Tab 自身不显示登录引导、不判断登录态。
- 已登录进入自动加载并保持当前筛选。
- 筛选（类型、年份、起始排名、未标看过）立即刷新；触底按 `start_rank` 追加分页，追加失败可重试，下拉刷新保留现有条目。

### Scenario: 未登录进入直接请求并由全局鉴权跳转

Given 应用处于未登录状态
When 用户切换到 Top250 Tab
Then Tab 不显示登录引导卡
And 直接发起 Top250 请求
And 接口返回鉴权错误时由统一鉴权自动跳转登录页

验收：A4

### Scenario: 登录后列表交互保持不变

Given 用户已登录并进入 Top250 列表
When 点击列表项、切换筛选或滚动触底
Then 跳转、筛选刷新、触底追加、下拉刷新与自动加载行为与改动前一致

验收：A4

## 回归保障

### Scenario: 静态分析与相关测试通过

Given 完成 Top250 筛选弹窗类型选项的更新
When 运行 `flutter analyze --no-pub` 与相关测试
Then analyze 零告警，`rankings_screen_test.dart` 中 Top250 筛选与列表相关用例通过

验收：A4

# Capability: top250-list（Top250 排行榜列表）

本能力描述 Top250 排行榜 Tab 的列表项呈现：名次角标（含三位数名次）、封面图来源选择与兜底、右栏预览图轮播、可播放标签、标题与元信息状态标签、筛选底部弹窗（类型/年份/起始排名/未标看过），以及列表交互（名次来源、点击跳转、筛选与分页）；登录状态由统一鉴权（auth-login-guard）负责，Tab 自身不显示登录引导。文案中文硬编码，Material 3，遵循项目 RULES。

## 列表项布局

- Top250 列表项为卡片式两栏布局：
  - 左侧封面栏：147:200（宽高比）竖版封面，圆角 8；叠放左上角名次角标与右下角可播放标签。
  - 右侧预览图栏：与封面等高、3:2 比例（宽约为封面 2 倍），圆角 8；两栏间距 12；预览图底部叠加居中圆点指示器（当前页圆点为高亮色，其余为半透明白色，点数等于预览图数量，仅当预览图数量大于 1 时显示可滑动圆点）。
  - 卡片左右外边距 16（与参考图比例一致），上下间距适当，窄屏 320dp 下无 overflow。
  - 封面与预览图下方依次为标题（`bodyMedium` 中等字重，最多 2 行省略）与元信息行（单行 `RichText`）。
  - 点击整个列表项进入影片详情 `/movie/{id}`；预览图左右滑动切换图片不触发详情跳转。

### Scenario: 卡片两栏布局与窄屏适配

Given Top250 列表项带封面与至少 2 张预览图
When 在 320dp 宽屏渲染列表项
Then 左侧为 147:200 封面、右侧为等高 3:2 预览图、两栏间距 12
And 预览图底部显示与图片数量一致的圆点指示器
And 无 overflow 异常

验收：A1
### Scenario: 无预览图占位

Given Top250 影片数据没有可用预览图
When 渲染列表项
Then 右侧预览区显示 `assets/images/noimage_600x404.jpg` 占位图
And 不显示圆点指示器

验收：A1
## 名次角标

- 名次角标叠放在封面左上角（约 `top: 6, left: 6`），使用盾形资源：第 1 名 `assets/images/ranking_1.png`、第 2 名 `ranking_2.png`、第 3 名 `ranking_3.png`、第 4 名及以后 `ranking_4.png`。
- 名次数字以白色粗体居中叠加在盾形上方，单行完整显示，不换行、不裁剪、不溢出；三位数名次（100–250）随文字宽度自适应扩展（最小尺寸不低于 22×22），文字跟随系统文字缩放。
- 语义：读屏朗读「第 N 名」，不重复朗读数字本身。
- 无 `rank` 参数时不渲染名次角标。

### Scenario: 三位数名次单行完整显示

Given Top250 列表项的服务端名次为三位数（100–250）
When 列表项渲染名次角标
Then 名次数字以单行完整显示且不超出角标边界
And 无溢出错误、无文字裁剪

验收：A2
### Scenario: 前三名与其余名次资源

Given 名次分别为 1、2、3、4、12
When 渲染名次角标
Then 分别使用 `ranking_1.png`、`ranking_2.png`、`ranking_3.png`、`ranking_4.png`、`ranking_4.png`
And 读屏语义为「第 N 名」且不单独朗读数字

验收：A2
## 可播放标签

- 当 `can_play=true` 时，封面右下角显示橙色圆角标签（填充色约 `#FC6A01`，白色文字与圆点/文字边距与参考图一致，贴齐封面右下角并在封面上内缩或贴边裁剪圆角）：
  - `play_subtitle` 非 0 时显示「中字可播放」；
  - `play_subtitle` 为 0 或缺省时显示「可播放」。
- `can_play=false` 时不显示该标签。
- 标签文字单行显示，不溢出；随系统字号放大时允许标签随之增大但在封面上不被裁剪。

### Scenario: 可播放标签文案

Given 影片 `can_play=true` 且 `play_subtitle=1` / `play_subtitle=0`
When 渲染列表项封面
Then 分别显示「中字可播放」/「可播放」标签

验收：A3
### Scenario: 不可播放时不显示标签

Given 影片 `can_play=false`
When 渲染列表项封面
Then 不渲染可播放标签

验收：A3
## 标题与元信息行

- 标题位于封面与预览图下方，最多 2 行，超出省略。
- 元信息行以 `RichText` 单行显示，依次为：
  1. 番号 `movie.number`（蓝色强调色，约 `#4878C0`）；
  2. 分隔符 ` / `（次要灰色，仅当后面存在日期或状态标签时显示）；
  3. 上映日期 `movie.releaseDate`（次要灰色，非空时显示）；
  4. 状态标签（金色/橙色强调色，约 `#D58C2A` / `#A07A0F`，亮暗主题下保持可读对比度）：
     - 有磁链（`magnetsCount > 0`）：
       - 若 `crackMagnetModelName` 非空（如 `LTX`），显示「含{name}磁链」（如「含LTX磁链」）；
       - 否则若 `hasCnsub=true`，显示「含中字磁链」；
       - 否则显示「含磁链」；
       - 若 `hasCnsub=true` 且已显示「含{name}磁链」或「含磁链」，追加「字幕」（中间以空格分隔）。
     - 无磁链（`magnetsCount == 0`）：若 `hasCnsub=true` 显示「字幕」，否则不显示状态标签。
- 日期为空时不显示日期与多余分隔符；状态标签为空时不显示末尾分隔符。

### Scenario: 含中字磁链

Given 影片 `magnetsCount > 0`、`hasCnsub=true`、`crackMagnetModelName` 为空
When 渲染元信息行
Then 依次显示蓝色番号、` / `、日期、` / `、金色「含中字磁链」

验收：A4
### Scenario: 含 LTX 磁链与字幕

Given 影片 `magnetsCount > 0`、`hasCnsub=true`、`crackMagnetModelName=LTX`
When 渲染元信息行
Then 显示「含LTX磁链」并追加「字幕」

验收：A4
### Scenario: 仅含磁链或仅字幕

Given 影片 `magnetsCount > 0`、`hasCnsub=false`
When 渲染元信息行
Then 显示「含磁链」
And 影片 `magnetsCount == 0`、`hasCnsub=true` 时显示「字幕」
And 影片 `magnetsCount == 0`、`hasCnsub=false` 时不显示状态标签

验收：A4
## 封面图来源

- 封面槽位圆角 8，尺寸按 147:200 比例自适应；槽位底色为 `#AA9084`（浅棕），图片以 `BoxFit.fitWidth` 按宽度等比缩放并垂直居中显示，不裁切、不拉伸、不变形。
- 取图规则：`thumb_url` 非空时使用小封面缩略图；`thumb_url` 缺失或为空串时回退大封面 `cover_url`。
- 兜底：地址为空或加载失败时显示 `assets/images/noimage_147x200.jpg`（缩略图变体兜底）。

### Scenario: 优先使用小封面

Given 影片数据携带非空 `thumb_url`
When Top250 列表项渲染封面
Then 封面使用 `thumb_url` 小封面

验收：A5
### Scenario: 小封面缺失时回退大封面

Given 影片数据的 `thumb_url` 缺失或为空串
When Top250 列表项渲染封面
Then 封面改用大封面 `cover_url`
And 加载失败时兜底图仍为 `noimage_147x200.jpg`

验收：A5
## 预览图来源

- 预览图数据来自 `MovieSummary.previewImages`，由 `normalizeMovieSummaryJson` 解析 `preview_images`：
  - 列表条目为 `{ large_url, thumb_url }` 时优先取 `large_url`，缺失取 `thumb_url`；
  - 兼容条目为字符串 URL；
  - 兼容 `preview_images` 为对象/数组/空值；无法解析出有效 URL 时视为空列表。
- 预览图槽位底色为 `#F2F2F2`（浅灰），图片以 `BoxFit.fitHeight` 按高度等比缩放并水平居中显示，不拉伸、不变形，圆角 8；底部叠加半透明渐变或阴影以提升圆点可读性（可选，不遮挡主体）。
- 封面与预览图的内存解码只指定高度维度（`memCacheHeight`，随容器渲染高度与设备像素比自适应），不指定宽度，避免 `ResizeImage` 默认的 `exact` 策略将原图强制解码为固定宽高而拉伸。
- 预览图数量大于 1 时支持左右滑动切换并更新圆点；只有 1 张时显示图片但不显示圆点或圆点仅 1 个（按最终实现统一为仅 >1 显示）。

### Scenario: 预览图字段解析

Given Top250 接口返回 `preview_images: [{large_url, thumb_url}, ...]`
When `normalizeMovieSummaryJson` + `MovieSummary.fromJson` 解析
Then `previewImages` 按顺序得到各条目的 `large_url`（缺失回退 `thumb_url`）
And 缺失/空值/非列表时 `previewImages` 为空列表

验收：A5
### Scenario: 预览图左右滑动

Given 列表项有 2 张以上预览图
When 在预览图上左右滑动
Then 切换当前预览图并更新圆点高亮
And 不触发进入影片详情

验收：A6
## 字段解析

- `MovieSummary` 新增可选字段（带默认值，不破坏现有构造调用）：
  - `previewImages`：`List<String>`，默认空列表；
  - `canPlay`：`bool`，默认 `false`（兼容数字/字符串布尔）；
  - `playSubtitle`：`int`，默认 `0`（兼容数字字符串）；
  - `hasCnsub`：`bool`，默认 `false`（兼容数字/字符串布尔）；
  - `magnetsCount`：`int`，默认 `0`（兼容数字字符串）；
  - `crackMagnetModelName`：`String?`（来自 `crack_magnet_model.name`，对象缺失或 name 为空时为 `null`）。
- `normalizeMovieSummaryJson` 对以上字段做类型规范化并保留原始兜底；`toJson`/`fromJson` 同步更新 `movie.g.dart`。

### Scenario: 兼容缺失与类型转换

Given 响应缺少上述字段或字段为 `"1"`、`"0"`、`"12"` 等数字字符串或 `crack_magnet_model: null`
When 解析为 `MovieSummary`
Then 字段取默认值或正确转换后的数值/布尔
And 解析不抛异常

验收：A5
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

验收：A6
### Scenario: 选择 VR 发起 type=vr 请求

Given Top250 筛选弹窗已打开
When 点击「VR」
Then 以 `type=vr`、`type_value=4` 重新请求 Top250 列表
And 弹窗保持打开且「VR」为选中态

验收：A6
### Scenario: 选择 LTX破解 发起 type=ltx 请求

Given Top250 筛选弹窗已打开
When 点击「LTX破解」
Then 以 `type=ltx`、`type_value=5` 重新请求 Top250 列表
And 弹窗保持打开且「LTX破解」为选中态

验收：A6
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

验收：A6
### Scenario: 登录后列表交互保持不变

Given 用户已登录并进入 Top250 列表
When 点击列表项、切换筛选或滚动触底
Then 跳转、筛选刷新、触底追加、下拉刷新与自动加载行为与改动前一致

验收：A6
## 回归保障

### Scenario: 静态分析与相关测试通过

Given 完成 Top250 卡片样式改造
When 运行 `flutter analyze --no-pub` 与相关测试
Then analyze 零告警，`movie_card_test.dart`、`rating_badge_test.dart`、`rankings_screen_test.dart`、`api_data_test.dart`、`movie_model_test.dart` 全部通过
And `dart format --output=none --set-exit-if-changed lib test` 通过

验收：A7

# 目标

参考用户提供的官方 App 排行榜 TOP250 截图，改造 Top250 排行榜列表项（`MovieListTile`）的展示样式：

1. 列表项改为「左封面 + 右预览图轮播」布局：左侧为 147:200 竖版封面，叠放左上角名次角标与右下角可播放标签；右侧为与封面等高、3:2 比例的预览图轮播（底部圆点指示器，支持左右滑动）。封面与预览图均圆角。
2. 名次角标显示在封面左上角，按名次区分金/银/铜/灰（与截图一致），名次数字单行完整显示（含 100–250 三位数）。
3. 封面右下角在影片可在线播放时显示橙色圆角标签：「中字可播放」（`can_play` 为真且 `play_subtitle` 非 0）或「可播放」（`can_play` 为真且 `play_subtitle` 为 0）。
4. 封面与预览图下方为标题（最多两行省略）与元信息行（富文本）：
   - 番号（蓝色）
   - 分隔符 ` / `
   - 上映日期（灰色，存在时显示）
   - 状态标签（金色/橙色）：展示「含中字磁链」「含磁链」「含LTX磁链」「字幕」等组合（规则见 Spec）
5. 预览图数据来自 Top250 接口返回的 `preview_images[]`（`{ large_url, thumb_url }`），`MovieSummary` 新增预览图与卡片所需字段并在 `normalizeMovieSummaryJson` 中解析；无预览图时右侧显示 `noimage_600x404` 占位图且不显示圆点。
6. 点击列表项仍进入 `/movie/{id}`；预览图左右滑动切换图片不触发跳转，左右滑动不改变原有列表交互。

# 范围

## 目录结构

### 修改

- `lib/core/models/movie.dart`：`MovieSummary` 新增 `previewImages`、`canPlay`、`playSubtitle`、`hasCnsub`、`magnetsCount`、`crackMagnetModelName` 等可选字段，同步更新 `lib/core/models/movie.g.dart`。
- `lib/core/network/api_data.dart`：`normalizeMovieSummaryJson` 解析 `preview_images`、`can_play`、`play_subtitle`、`has_cnsub`、`magnets_count`、`crack_magnet_model` 等字段，兼容缺失/空值/数字字符串/布尔数字；新增 `previewImages` 规范化列表。
- `lib/core/widgets/movie_list_tile.dart`：重写 Top250 列表项布局（封面 + 名次角标 + 可播放标签 + 预览轮播 + 标题 + 元信息行）。
- `lib/core/widgets/rating_badge.dart`：按最终决策调整名次角标视觉（使用 `assets/images/ranking_1..4.png` 资源或保留配色）。
- `test/core/widgets/movie_card_test.dart`、`test/core/widgets/rating_badge_test.dart`、`test/features/rankings/rankings_screen_test.dart`、`test/core/network/api_data_test.dart`、`test/core/models/movie_model_test.dart`：更新与新增样式、字段解析、交互测试。
- `docs/comet/specs/top250-list/spec.md`：同步能力规格（通过本 change 的完整目标 Spec）。

### 明确不建

- 不新增第三方依赖：预览轮播使用 Flutter 自带 `PageView` / `PageController`。
- 不修改其他页面的卡片（`MovieCard`、`MovieGridView`、推荐卡片等）与排行榜其他 Tab（看热播/有码/无码/欧美/FC2 仍沿用现有网格卡片）。
- 不新增图片资源：复用仓库已有 `assets/images/ranking_1.png` ~ `ranking_4.png`、`noimage_147x200.jpg`、`noimage_600x404.jpg`。
- 不改 Top250 接口路径/请求参数/分页/筛选/统一鉴权/名次数据来源。
- 不引入本地化文件（文案中文硬编码，遵循 RULES）。
- 不实现点击预览图放大、自动轮播、视频播放。

# 非目标

- 不改造影片详情页、搜索页、首页等其他列表的卡片样式。
- 不改变图片模糊开关的既有全局行为（`CachedImage`）。
- 不展示参考图未出现的角标（如 `first_magnets`/`new_magnets`/`crack_status` 等）。
- 不调整排行榜顶部 Tab、筛选入口与搜索入口。

# 验收示例

- A1：Top250 列表项采用「左封面（147:200、圆角） + 右预览图轮播（等高、3:2、圆角、底部圆点指示器，支持左右滑动）」布局；320dp 窄屏无 overflow；无预览图时右侧显示 `noimage_600x404` 占位图且不显示圆点。
- A2：名次角标叠放在封面左上角，按名次展示金/银/铜/灰盾形角标，白色名次数字单行完整显示（含三位数 100–250），读屏语义仍为「第 N 名」。
- A3：封面右下角在 `can_play=true` 且 `play_subtitle` 非 0 时显示橙色「中字可播放」标签；`can_play=true` 且 `play_subtitle=0` 时显示橙色「可播放」标签；`can_play=false` 时不显示播放标签。
- A4：标题最多两行省略；元信息行依次展示蓝色番号、灰色日期与状态标签（金色/橙色）：有磁链且 `crack_magnet_model.name=LTX` 时显示「含LTX磁链」，并在 `has_cnsub=true` 时追加「字幕」；无破解模型且有磁链且 `has_cnsub=true` 时显示「含中字磁链」；有磁链且 `has_cnsub=false` 时显示「含磁链」；无磁链且 `has_cnsub=true` 时显示「字幕」；无磁链且无字幕时不显示状态标签。
- A5：`MovieSummary` 正确解析 Top250 的 `preview_images`、`can_play`、`play_subtitle`、`has_cnsub`、`magnets_count`、`crack_magnet_model`（兼容缺失/空值/数字字符串）；`preview_images` 条目同时兼容 `large_url`/`thumb_url`/`url` 字符串或对象。
- A6：点击列表项进入 `/movie/{id}`；左右滑动预览图切换图片不触发跳转；名次来源（服务端 `ranking` 优先、缺失按起始排名推导）、筛选刷新、触底分页、下拉刷新与鉴权行为不变。
- A7：`flutter analyze --no-pub` 零告警；相关测试全部通过；`dart format --output=none --set-exit-if-changed lib test` 通过。

# 约束与不变量

- 文案中文硬编码；Material 3；不新增主题扩展或自定义字体（遵循 RULES.md）。
- 图片组件沿用 `MovieCoverImage` / `MovieScreenshotImage` / `CachedImage`，模糊设置继续生效。
- 封面槽位不再是固定 80×100，按参考图比例自适应；封面兜底 `noimage_147x200.jpg`，预览兜底 `noimage_600x404.jpg`。
- 名次角标语义：`Semantics(label: '第 N 名', excludeSemantics: true)`。
- 名次数据来源不变：优先 `movie.ranking`，缺失时 `widget.filter.startRank + index`。
- `MovieSummary` 新增字段全部可选并带默认值，不破坏既有构造调用；`movie.g.dart` 同步手写/生成。
- 本机执行 flutter 命令统一加 `--no-pub`，避免 `pub get` 重写 `pubspec.lock`。

# 决策

- D1（用户确认）：改造范围仅限 Top250 列表项；排行榜其他 Tab（看热播/有码/无码/欧美/FC2）的网格卡片与其他页面卡片不变。
- D2（用户确认）：名次角标改用官方盾形资源 `assets/images/ranking_1.png` ~ `ranking_4.png`（1/2/3 名金/银/铜、4 名及以后灰色，白色名次数字叠加），替换现有 `RatingBadge` 圆角矩形配色视觉，保留「第 N 名」读屏语义与三位数自适应宽度。
- D3：预览图轮播使用 Flutter 自带 `PageView` + 自定义圆点指示器，不引入新依赖，不复用 `carousel_slider` 的自动轮播行为。
- D4：卡片高度按内容宽度自适应（根据 147:200 封面与 3:2 预览图比例及间距由 `LayoutBuilder` 计算），避免窄屏溢出。
- D5：元信息状态标签颜色采用金色/橙色强调色（亮/暗主题下均保持可读对比度），番号蓝色、日期为次要灰色。
- D6：字段解析规则遵循项目 `normalizeMovieSummaryJson` 既有约定（缺失字符串兜底空串、数字字符串转数值、布尔数字转布尔）。

# Open questions

（无；两处决策已由用户确认：仅 Top250 列表项；名次角标采用盾形资源 `ranking_1..4`。）

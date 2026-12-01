# 目标

修复排行榜 Top250 列表项的两处样式问题：

1. 封面图左上角名次徽章固定为 22×22，名次进入三位数（100–250）后文字在徽章内换行，导致名次显示不全。徽章需随位数自适应加宽，三位数名次单行完整显示。
2. 列表封面当前直接使用大封面图 `cover_url`（横向大图）填充 80×100 竖版槽位，导致封面比例异常。改为与项目现有列表卡片一致：优先使用小封面 `thumb_url`，缺失时回退 `cover_url`。

# 范围

- 修改通用名次徽章 `RatingBadge`：由固定 22×22 改为最小 22×22、宽度随文字自适应（水平内边距），名次文本单行显示，不换行不裁剪；前三名金银铜配色、读屏「第 N 名」语义、对比度保持。
- 修改 Top250 列表项 `MovieListTile` 封面取图规则：`thumbUrl` 非空时使用小封面，否则使用 `coverUrl`；封面槽位尺寸（80×100）、圆角、徽章叠放位置不变。
- 补充/更新测试：三位数名次徽章单行完整显示；`MovieListTile` 优先 `thumb_url`、缺失时回退 `cover_url`。

## 目录结构

### Modified

- lib/core/widgets/rating_badge.dart — 徽章容器改为最小尺寸 + 水平内边距自适应宽度，文本单行（softWrap 关闭 / maxLines 1），保持配色与语义。
- lib/core/widgets/movie_list_tile.dart — 封面 URL 选择：`thumbUrl` 非空优先，否则回退 `coverUrl`（与 `MovieCard` 规则一致）。
- test/core/widgets/rating_badge_test.dart — 新增三位数名次单行完整显示、一两位名次徽章尺寸不缩小、无溢出异常断言。
- test/core/widgets/movie_card_test.dart — `MovieListTile` 新增小封面优先与大封面回退的封面 URL 断言。
- test/features/rankings/rankings_screen_test.dart — 仅在既有用例受徽章/封面调整影响时做最小同步（保持名次、分页、筛选断言）。

### Not created

- 不新增组件或文件：徽章与列表项均为既有通用组件，就地修改。
- 不新增图片资源：沿用 `assets/images/noimage_147x200.jpg` 兜底图。

# 非目标

- 不改 Top250 接口、分页、筛选（类型/年份/起始排名/未标看过）与登录引导逻辑。
- 不改 `MovieCard`、`MovieGridView` 等其他列表/网格的封面行为，不统一改造全项目图片组件。
- 不调整封面槽位尺寸、圆角、行间距、文字样式或点击跳转。
- 不改变名次数据来源（仍优先服务端 `ranking`，缺失时按起始排名 + 序号推导）。
- 不引入新依赖，不做图片缓存策略调整。

# 验收示例

- A1：Top250 列表中名次为三位数（如 100、101、250）时，封面左上角徽章内数字单行完整显示，不换行、不被裁剪、无溢出错误。
- A2：一、两位数名次徽章尺寸不小于 22×22，前三名金银铜底色与深色前景、WCAG AA 对比度及「第 N 名」读屏语义保持不变。
- A3：影片数据含非空 `thumb_url` 时，Top250 列表封面使用小封面图（`thumb_url`）。
- A4：`thumb_url` 缺失或为空串时，Top250 列表封面回退使用大封面 `cover_url`，兜底占位图保持 `noimage_147x200.jpg`。
- A5：`flutter analyze --no-pub` 零告警；`rating_badge_test.dart`、`movie_card_test.dart`、`rankings_screen_test.dart` 全部通过。
- A6：Top250 既有行为不变：服务端 `ranking` 优先并允许跳号、点击进入影片详情、筛选刷新、登录前后加载与触底分页均与改动前一致。

# 约束与不变量

- 文案中文硬编码；Material 3；不改主题与字体（遵循 RULES.md）。
- `RatingBadge` 语义保持：`Semantics(label: '第 N 名', excludeSemantics: true)`。
- 徽章视觉位置保持：封面 Stack 内 `Positioned(top: 2, left: 2)`。
- 封面槽位保持 `80×100`、圆角 4、`memCacheWidth: 180` / `memCacheHeight: 220`。
- 封面 URL 选择规则与 `MovieCard` 一致：`thumbUrl != null && thumbUrl.isNotEmpty` 时优先。
- 本机执行 flutter 命令统一加 `--no-pub`，避免 `pub get` 重写 `pubspec.lock`。
- 不新增依赖；不改 `MovieSummary` 模型与序列化。

# 决策

- D1：三位数名次采用「最小尺寸 + 水平内边距自适应宽度」方案，而不是缩小字号或固定加宽到统一尺寸：一两位名次视觉尺寸不变，三位数完整显示，并保留系统文字缩放可访问性。
- D2：封面取图在 `MovieListTile` 内按 `thumbUrl` 优先、`coverUrl` 回退，复用既有 `MovieCoverImage` 与 `MovieImageVariant.thumbnail` 兜底图，不新增参数或模型字段。

# 验证预期

- `flutter analyze --no-pub` 零问题。
- `flutter test --no-pub test/core/widgets/rating_badge_test.dart test/core/widgets/movie_card_test.dart test/features/rankings/rankings_screen_test.dart` 通过。
- `dart format --output=none --set-exit-if-changed lib test` 通过。
- 独立只读 Verifier 逐项核对 A1–A6；UI 条目以 widget 测试作为可执行证据。

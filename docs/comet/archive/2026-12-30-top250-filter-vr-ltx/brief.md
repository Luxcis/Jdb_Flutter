# 目标

在排行榜 Top250 的「筛选」底部弹窗（`Top250FilterSheet`）中，在类型筛选项「FC2」之后依次新增「VR」「LTX破解」两个选项：选择「VR」时以 `type=vr&type_value=4` 请求 Top250 列表，选择「LTX破解」时以 `type=ltx&type_value=5` 请求 Top250 列表。

# 范围

- 在 `lib/features/rankings/widgets/top250_filter_sheet.dart` 的类型筛选项列表末尾追加两项：「VR」（`type='vr'`，`type_value='4'`）、「LTX破解」（`type='ltx'`，`type_value='5'`），使类型筛选项顺序为：全部、有码、无码、欧美、FC2、VR、LTX破解。
- 复用现有选中/刷新逻辑：选择 VR / LTX破解 时分别设置 `type='vr'`、`typeValue='4'` 与 `type='ltx'`、`typeValue='5'`，立即触发 Top250 列表刷新并保持弹窗打开；选中态按 `type == 选项 type && typeValue == value` 判定（既有四类仍为 `type='video_type'`）。
- 其余筛选项（年份、起始排名、未标看过）与弹窗布局、样式、交互保持不变。
- 补充 widget 测试：断言筛选弹窗中类型标签顺序包含 FC2 之后的 VR / LTX破解，以及点击两项分别发出 `type=vr&type_value=4`、`type=ltx&type_value=5` 的请求。

## 目录结构

### 修改

- `lib/features/rankings/widgets/top250_filter_sheet.dart`：类型筛选项新增「VR」（`type=vr`，`4`）与「LTX破解」（`type=ltx`，`5`）。
- `test/features/rankings/rankings_screen_test.dart`：补充新增类型筛选项的展示顺序与请求参数断言。

### 明确不建

- 不新增排行榜 Tab：综合排行榜 Tab 仍为 Top250/看热播/有码/无码/欧美/FC2。
- 不改动其他页面的视频类型筛选项与接口参数。

# 非目标

- 不改动「看热播」或综合排行榜（有码/无码/欧美/FC2）Tab 的内容与接口参数。
- 不改动其他页面（最新影片、搜索、高级检索、类别、片商等）的视频类型选项。
- 不改动 Top250 接口路径、查询参数结构、分页、统一鉴权、名次徽章与封面取图等既有行为。
- 不新增依赖，不引入本地化。

# 决策

- D1：「VR」请求使用 `type=vr`、`type_value=4`；「LTX破解」请求使用 `type=ltx`、`type_value=5`（用户明确指示：选择时切换请求中的 `type` 值，不再使用既有的 `type=video_type`）。
- D2：仅追加到 Top250 筛选弹窗的类型筛选项，顺序在「FC2」之后；既有类型选项（全部/有码/无码/欧美/FC2）的 `type=video_type` 请求参数保持不变。
- D3：沿用现有 `CompactChoiceChip` 与 `_emit` 立即刷新机制，不新增交互。

# 验收示例

- A1: 排行榜 Top250 筛选弹窗的类型筛选项在「FC2」之后依次新增「VR」与「LTX破解」两个选项，完整顺序为「全部 / 有码 / 无码 / 欧美 / FC2 / VR / LTX破解」；新增选项沿用既有 `CompactChoiceChip` 样式，其余筛选项（年份、起始排名、未标看过）与弹窗布局不变。
- A2: 选择「VR」后，立即以 `type=vr`、`type_value=4` 重新请求 Top250 列表并刷新，弹窗保持打开，VR 显示为选中态。
- A3: 选择「LTX破解」后，立即以 `type=ltx`、`type_value=5` 重新请求 Top250 列表并刷新，弹窗保持打开，LTX破解 显示为选中态。
- A4: 筛选弹窗既有类型选项（全部/有码/无码/欧美/FC2）、年份、起始排名、未标看过及 Top250 列表既有行为（名次徽章、封面取图、分页、统一鉴权）保持不变；相关 widget 测试通过，`flutter analyze --no-pub` 无告警。

# 约束与不变量

- 文案中文硬编码；Material 3；不新增依赖，不修改 `pubspec.yaml`。
- 只改筛选弹窗的类型选项，不修改 Top250 接口路径与查询参数结构；VR / LTX破解 通过 `type=vr/ltx` 与 `type_value=4/5` 传递，既有类型选项仍走 `type=video_type`。
- 保持筛选立即刷新、弹窗保持打开的既有交互。

# 待解决问题

（无 `[blocking]` 项。）

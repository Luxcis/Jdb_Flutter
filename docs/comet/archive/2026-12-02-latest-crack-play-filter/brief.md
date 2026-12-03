# 目标

在「最新影片」页（`/latest-movies?section=latest`）新增「LTX可播放」筛选项，请求 `filter_by=crack_play`；同时把筛选栏改为可横向左右滑动的样式，避免新增选项后窄屏拥挤或溢出。

# 范围

- 「最新影片」页筛选栏在「可播放」之后新增「LTX可播放」选项（`filter_by=crack_play`）。
- 筛选栏改为横向可滑动：筛选项以独立圆角标签（ChoiceChip）组成横向滚动行，排序下拉固定在行右侧；新增第 5 个选项后在 320dp 窄屏也无溢出。
- 新增/保持筛选行为：选中「LTX可播放」后以 `type=<当前Tab>&filter_by=crack_play&sort_by=<当前排序>&page=1&limit=48` 重新加载当前 Tab；排序控件在非「全部」筛选下可用；「全部」仍强制 `sort_by=release` 且禁用排序。
- 「磁链更新」页（section=magnets）筛选栏不显示「LTX可播放」，其余行为不变。
- 更新页面测试覆盖新选项、横向滚动与既有行为回归。

## 目录结构

### 新建

- `docs/comet/changes/latest-crack-play-filter/specs/latest-movies/spec.md`：`latest-movies` 能力的完整目标规格。

### 修改

- `lib/features/home/widgets/latest_type_tab.dart`：筛选项按页面来源区分（最新影片 5 项 / 磁链更新 4 项）；筛选控件改为横向滚动 ChoiceChip 标签行 + 固定排序下拉。
- `lib/features/home/screens/latest_movies_screen.dart`：向 `LatestTypeTab` 传递是否包含「LTX可播放」选项（仅 section=latest 为真）。
- `test/features/home/latest_movies_page_test.dart`：更新筛选控件断言；新增 LTX 选项请求、横向滚动、窄屏无溢出与磁链更新页不含该选项的用例。

### 明确不建

- 不修改共享 `SortSegmented` 组件及其它使用页面（搜索、榜单、演员等）。
- 不新增服务/接口：`LatestMoviesService` 已直传 `filter_by`，`crack_play` 无需新端点。
- 不新增本地化文件（文案中文硬编码，遵循项目 RULES）。

# 非目标

- 不改变任何其它页面的筛选样式或筛选逻辑。
- 不新增排序字段、分页大小或接口参数。
- 不改变 Tab 保活与各 Tab 独立状态语义。

# 决策

- Q1（用户确认）：筛选项采用独立圆角标签（ChoiceChip）横向滚动样式，与搜索页筛选条一致；不保留连体分段按钮外观。
- Q2（用户确认）：「LTX可播放」仅在「最新影片」页（section=latest）显示，「磁链更新」页（section=magnets）筛选栏保持不变。
- 新选项位置：「可播放」之后、「含磁链」之前。
- 事实核验：`GET /api/v1/movies/latest?filter_by=crack_play` 实测可用（2026-12-02 匿名探测），返回影片的 `crack_model.key` 均为 `ltx`，与「LTX可播放」语义一致。

# 验收示例

- A1：「最新影片」页筛选栏显示「全部」「可播放」「LTX可播放」「含磁链」「含字幕」5 个筛选项，顺序为「可播放」后紧跟「LTX可播放」；「磁链更新」页筛选栏不出现「LTX可播放」，仍为 4 项。
- A2：点击「LTX可播放」后，当前 Tab 以 `filter_by=crack_play` 重新请求第 1 页（`type` 与 `sort_by` 沿用当前值），排序控件可用，列表刷新。
- A3：筛选项以独立圆角标签（ChoiceChip）呈现且支持横向左右滑动：390dp 与 320dp 宽度下无溢出异常，全部筛选项可通过滑动查看并点击；排序下拉保持固定在筛选行右侧。
- A4：既有行为不回归：latest 默认 `can_play`+`update`；magnets 默认 `magnets`+`update`；切换「全部」时排序强制 release 且禁用；选择其它筛选时排序可选并生效；Tab 切换保活与各 Tab 独立状态不变。
- A5：静态检查与测试通过：`flutter analyze` 无新增问题；相关 `flutter test`（含新增用例）全部通过。

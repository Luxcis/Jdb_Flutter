# 目标

首页支持 Material 下拉刷新：在内容顶部下拉时出现刷新指示器，并行重新拉取「佳片推荐」「最新上架」「近期磁链更新」三个分区的数据（最新上架与近期磁链更新取第 1 页），三个请求全部结束后指示器收起。刷新成功后三个分区内容整体替换为本次数据，最新上架与近期磁链更新的「换一组」分页游标随之重置为第 1 页；刷新期间保留原有内容（不切换为分区加载占位），任一分区失败时保留该分区现有内容并通过 SnackBar 提示「刷新失败，请重试」。

# 范围

## 目录结构

### 修改

- `lib/features/home/screens/home_screen.dart`：以 `RefreshIndicator` 包裹首页 `CustomScrollView`，补充 `AlwaysScrollableScrollPhysics`（内容不足一屏也可下拉）；新增下拉刷新回调调用 provider 刷新三分区，失败时 `SnackBar` 提示「刷新失败，请重试」。
- `lib/features/home/services/home_provider.dart`：新增 `refreshAll()` 与 `isRefreshingAll`，并行重载三个分区（latest/magnets 第 1 页）；刷新期间不清空内容、不进入 loading 占位；成功替换内容并重置 latest/magnets 分页游标，失败保留分区现有状态并返回失败结果；刷新进行中重复调用复用同一进行中请求，不重复发起接口请求。
- `test/features/home/home_provider_test.dart`：新增 `refreshAll` 单元测试（三分区并发、游标重置、失败保留旧内容、防重入）。
- `test/features/home/home_screen_test.dart`：新增下拉刷新组件测试（触发与请求、刷新中保留内容、成功替换、失败 SnackBar、内容不足一屏可下拉）。

### 新建

- `docs/comet/changes/home-pull-to-refresh/specs/home-pull-to-refresh/spec.md`：本能力完整行为规格（归档时发布到 `docs/comet/specs/`）。

# 非目标

- 不改变现有「换一组」按钮的交互与数据加载方式（仅下拉刷新成功后游标重置）。
- 不为豆腐块入口、搜索栏、历史推荐等无数据源区域增加刷新逻辑。
- 不实现定时/自动刷新，不自定义刷新指示器动画与配色（沿用 Material 默认 `RefreshIndicator`）。
- 不修改其它页面（最新影片页、磁链页、往期推荐等）的刷新行为。
- 不引入 l10n/arb，沿用中文硬编码文案。
- 不改变分区首次加载、错误重试、空态展示的既有行为。

# 验收示例

- A1: 首页内容顶部下拉时显示刷新指示器，并并行请求佳片推荐接口一次、最新上架接口第 1 页一次、近期磁链更新接口第 1 页一次；三个请求全部结束后指示器收起。
- A2: 下拉刷新进行期间三个分区保留刷新前的内容，不切换为分区加载占位或错误视图。
- A3: 刷新成功后三个分区内容替换为本次第 1 页数据；最新上架与近期磁链更新的「换一组」游标重置为 1（刷新后点「换一组」请求第 2 页）。
- A4: 任一接口刷新失败时，该分区保留刷新前内容（原本为空或错误态则保持原样），页面提示「刷新失败，请重试」；其余成功分区正常更新。
- A5: 刷新指示器显示期间再次下拉不发起重复请求，指示器仍在原有全部请求结束后收起。
- A6: 首页内容不足一屏时仍可下拉触发刷新。
- A7: 首次进入首页仍按既有逻辑分别加载三个分区，分区独立失败与「重试」行为不变。

# 约束与不变量

- 使用 Flutter 标准 `RefreshIndicator` + `CustomScrollView`，不引入新依赖。
- 沿用现有 `HomeProvider`/`HomeService` 分层，三个接口既有请求参数（`getLatest`/`getMagnetUpdates` 的 `filter_by`、`sort_by` 等）保持不变。
- 刷新失败提示文案为中文硬编码「刷新失败，请重试」，与现有「换一组失败，请重试」风格一致。
- 既有测试锚点与既有测试行为保持不变（`home-latest-shuffle`、`home-magnets-shuffle`、`home-recommend-carousel` 等）。

# 决策

- D1: 刷新期间保留旧内容而非显示分区 loading 占位：`RefreshIndicator` 自身提供进度反馈，与项目其它列表页 `refresh(preserveItems: true)` 的做法一致，避免页面内容整块闪烁。
- D2: 刷新失败不写入分区 error 状态，避免已有内容被错误视图替换；通过 `SnackBar` 提示，失败分区保持原样。
- D3: 刷新成功时重置 latest/magnets 分页游标为 1，使「换一组」从第 2 页继续，保证刷新与换组游标自洽。
- D4: 新建 `home-pull-to-refresh` 能力规格，不并入 `home-recommend-carousel`/`latest-movies` 等既有能力。
- D5: 使用 `AlwaysScrollableScrollPhysics` 保证短内容也可下拉（参考 `top250_tab` 先例）。

# 待解决问题

无。

# 验证预期

- `flutter test test/features/home/home_provider_test.dart test/features/home/home_screen_test.dart` 全部通过。
- `flutter analyze` 无新增告警。

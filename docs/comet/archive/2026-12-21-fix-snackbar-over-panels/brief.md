# 目标

修复"打开底部面板或其他面板时 SnackBar 提示看不见"的问题：无论提示是在底部面板（`showModalBottomSheet`）、对话框（`showDialog`）等面板内部触发，还是在面板打开期间由页面侧触发，提示都必须显示在所有面板与遮罩之上、可被用户看见并操作；未打开面板时的普通 SnackBar 行为、样式、文案、动作与位置保持不变。

# 范围

- 新增统一点击入口（`lib/core/widgets/app_snack_bar.dart`）：
  - 迁移全仓所有业务代码中的 `ScaffoldMessenger.of(context).showSnackBar(...)` / `hideCurrentSnackBar` 调用到统一入口，提示文案、动作按钮、触发条件与调用时机保持不变。
  - 普通页面上下文（无面板/弹窗/抽屉覆盖）：继续委托 `ScaffoldMessenger` 展示，保持现有 SnackBar 的样式、位置（含底部导航栏上方）、队列、时长与隐藏语义。
  - 面板上下文：当触发上下文位于模态/Popup 路由（底部面板、弹窗、菜单等）、或页面路由上方仍有路由覆盖、或所属 Scaffold 抽屉处于打开状态时，通过根 `Overlay` 顶层展示提示，使其绘制在所有面板、对话框及其遮罩之上。
  - 覆层提示复用 Material `SnackBar` 的视觉与语义：主题配色、内容文案、动作按钮样式、默认 4 秒自动消失、带动作时持久、点击动作执行原回调并收起提示、支持 `hideCurrent`、键盘弹出时避让，点击提示区域不会穿透误触遮罩。
  - 覆层提示与普通 SnackBar 互斥：展示任一方前隐藏另一方当前的提示，避免同一时刻出现两条叠加提示。
- 代表性在面板内触发提示的流程随迁移自动修复（无需改面板布局或文案）：
  - 影片详情「存入清单」底部面板：清单加载失败、切换清单添加/移除失败、创建清单失败时的提示；
  - 高级检索类别选择弹层：选第 7 个类别时的「最多选 6 个类别」提示；
  - 其余所有底部面板、弹窗/对话框、以及面板打开期间页面侧异步触发的提示。
- 测试：新增统一入口的 widget 测试，覆盖普通页面委托、底部面板内提示、对话框内提示、页面在面板打开时提示、动作点击、自动消失、带动作持久、`hideCurrent`、键盘避让；更新/补充业务面板流程回归测试（存入清单、类别弹层上限）与既有测试；保证 `flutter analyze --no-pub` 无告警且全量 `flutter test` 通过。

## 目录结构

### 新建

- `lib/core/widgets/app_snack_bar.dart`：应用内统一 SnackBar 入口（普通上下文委托 `ScaffoldMessenger`，面板/模态上下文经根 `Overlay` 顶层展示）与覆层 SnackBar 展示组件。
- `test/core/widgets/app_snack_bar_test.dart`：统一入口与覆层展示的 widget 测试。

### 修改

- `lib/core/widgets/busy_page_mixin.dart`：`showPageMessage` 改走统一入口。
- `lib/core/widgets/review_tile.dart`：点赞提示改走统一入口。
- `lib/core/widgets/magnet_list_tile.dart`：磁链/PikPak 提示改走统一入口（保留先隐藏当前提示再展示）。
- `lib/core/widgets/main_shell.dart`：退出应用提示改走统一入口。
- `lib/features/actors/screens/actor_detail_screen.dart`：收藏提示改走统一入口。
- `lib/features/advanced_search/screens/advanced_search_picker_screen.dart`：演员上限提示改走统一入口。
- `lib/features/advanced_search/screens/advanced_search_screen.dart`：关键字上限提示改走统一入口。
- `lib/features/advanced_search/widgets/advanced_search_tag_sheet.dart`：类别上限提示改走统一入口（面板内触发时显示在弹层之上）。
- `lib/features/categories/screens/categories_screen.dart`：关注/取关提示改走统一入口。
- `lib/features/following/screens/following_screen.dart`：取消关注提示改走统一入口。
- `lib/features/home/screens/home_screen.dart`：刷新/换一组失败提示改走统一入口。
- `lib/features/home/screens/lucky_movies_screen.dart`：换一批失败提示改走统一入口。
- `lib/features/movie_detail/screens/movie_detail_screen.dart`：详情页提示改走统一入口。
- `lib/features/movie_detail/widgets/movie_detail_title_bar.dart`：AI 翻译失败与未配置提示（含「去配置」动作）改走统一入口。
- `lib/features/movie_detail/widgets/save_to_list_sheet.dart`：存入清单面板内错误提示改走统一入口（面板内触发时显示在面板之上）。
- `lib/features/profile/screens/ai_translation_settings_screen.dart`：AI 翻译设置保存提示改走统一入口。
- `lib/features/profile/screens/collected_entities_screen.dart`：收藏实体提示改走统一入口。
- `lib/features/profile/screens/collected_lists_screen.dart`：收藏清单提示改走统一入口。
- `lib/features/profile/screens/profile_recent_viewed_screen.dart`：清空近期浏览提示改走统一入口。
- `lib/features/profile/screens/profile_settings_screen.dart`：设置页提示（含线路选择、在线播放地址等）改走统一入口。
- `test/features/advanced_search/advanced_search_screen_test.dart`：补充类别弹层上限提示为覆层可见断言。
- `test/features/movie_detail/movie_detail_screen_test.dart`：补充满存入清单面板内错误提示为覆层可见断言。

### 明确不建

- 不新增第三方 toast/SnackBar 依赖；不新增路由或页面。
- 不修改各底部面板/弹窗的布局、交互与关闭逻辑；不改写既有提示文案与动作。
- 不将类别筛选面板既有面板内「最多选 5 个类别」提示改为 SnackBar（保持既有规格）。

# 非目标

- 不改变普通页面无面板时 SnackBar 的视觉样式、位置、时长、队列与底部导航栏避让行为。
- 不处理系统通知、系统 Toast 或应用外提示。
- 不引入本地化或修改主题配色体系。
- 不重构面板业务逻辑、网络请求或鉴权流程。

# 决策

- D1：采用 `lib/core/widgets/app_snack_bar.dart` 提供的统一提示入口，全仓业务提示迁移到该入口；新增依赖为无。
- D2：普通页面上下文继续委托 `ScaffoldMessenger` 展示，确保既有位置/队列/底部导航栏避让行为零回归。
- D3：面板/模态上下文（`ModalRoute` 为 `PopupRoute`、页面路由上方仍有路由覆盖、或所属 `Scaffold` 抽屉打开）通过根 `Overlay` 顶层插入覆层提示，保证绘制在所有面板、对话框与遮罩之上。
- D4：覆层提示复用 Material `SnackBar` 的视觉与交互语义（主题、默认时长、带 action 持久、action 点击后回调并收起、`hideCurrent`、键盘避让、下滑关闭）；覆层与普通 SnackBar 互斥，显示前隐藏当前另一路径提示。
- D5：所有迁移保持现有 `mounted` 守卫与延迟展示时机不变；不改变任何既有提示文案、动作与触发条件。

# 验收示例

- A1: 普通页面上下文（无面板/弹窗/抽屉覆盖）调用统一提示入口时，仍经 `ScaffoldMessenger` 展示 SnackBar：文案、样式、动作按钮、默认 4 秒时长、队列与位置（底部导航栏上方）保持既有行为不变。
- A2: 底部面板内部触发提示时（`showModalBottomSheet` 的任意面板，如存入清单面板、高级检索类别弹层），SnackBar 绘制在面板与遮罩之上可见，提示区域和动作按钮可被点击且不会穿透误触遮罩，面板保持打开且状态不变。
- A3: 对话框内部触发提示时（`showDialog` 打开的弹窗），SnackBar 绘制在对话框及其遮罩之上可见，可交互且不会误触遮罩关闭弹窗。
- A4: 底部面板/对话框仍打开期间，从页面上下文触发提示时，SnackBar 同样显示在面板/对话框之上可见，而不是被压在页面层下。
- A5: 覆层 SnackBar 交互语义正确：默认提示约 4 秒后自动收起；带 `action` 时持久显示，点击动作后先执行原回调并收起提示；`hideCurrent` 可立即隐藏当前覆层提示；键盘弹出时提示位于键盘上方不被遮挡；新提示展示前隐藏另一路径当前提示。
- A6: 全仓业务提示已统一走新入口（`lib/` 中除新入口实现外不再存在直接 `ScaffoldMessenger.of(...).showSnackBar` 调用）；既有提示文案与动作保持不变，存入清单面板错误提示、类别弹层「最多选 6 个类别」、磁链复制/PikPak 提示、AI 翻译「去配置」动作、设置页线路切换等流程回归通过。
- A7: 新增测试覆盖普通页面、底部面板、对话框、页面在模态打开时、动作点击、自动消失、持久、`hideCurrent` 与键盘避让；`flutter analyze --no-pub` 无告警，全量 `flutter test` 通过。

# 约束与不变量

- 不新增第三方依赖；不修改 `pubspec.yaml`。
- 不改变既有用户可见提示文案、动作文案、触发条件与业务状态。
- 面板打开期间提示显示在所有面板/遮罩之上；无面板时保持原 SnackBar 位置与行为（含底部导航栏上方）。
- 覆层提示会随根 Overlay 销毁正确释放定时器与动画控制器，不产生泄漏或测试残留。
- 所有业务调用保持 `mounted` 保护与原有异步时机，不引入重复或遗漏提示。

# 待解决问题

（无 `[blocking]` 项。）

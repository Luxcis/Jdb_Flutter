# 目标

影片详情页「磁链下载」列表（以及共用 `MagnetListTile` 的磁链搜索结果页）点击磁链条目时，不再直接复制链接，而是从底部弹出操作面板，提供「复制」与「使用 PikPak 打开」两项操作：

- 「复制」与当前复制逻辑完全一致：优先复制接口返回的完整 `url`，缺失时按 hash 构造磁力链接；ed2k 条目复制完整 `ed2k://` 链接；提示文案不变。
- 「使用 PikPak 打开」通过 Android 系统 Intent 把该条目链接交给 PikPak（包名 `com.pikcloud.pikpak`）；未安装 PikPak 时提示「未安装 PikPak」。

# 范围

- 交互：点击 `MagnetListTile` 弹出底部操作面板（`showModalBottomSheet`，带拖拽把手），面板提供「复制」「使用 PikPak 打开」两项；点击遮罩或下滑关闭不执行任何操作。
- 复制：选择「复制」关闭面板后执行原有复制逻辑：复制目标优先级为接口 `url` 非空时原样复制、否则按 hash 构造 `magnet:?xt=urn:btih:<hash>`（hash 本身以 `magnet:?` 开头则原样复制）；`type == ed2k` 必须复制完整 `ed2k://` `url`；SnackBar 提示保持「磁力链接已复制」/「ED2K 链接已复制」。条目无障碍语义随交互更新为「磁力链接操作 <名称>」/「ED2K 链接操作 <名称>」。
- 使用 PikPak 打开：选择「使用 PikPak 打开」关闭面板后，通过平台通道调用 Android 原生 Intent：`Intent.ACTION_SEND`，MIME 类型 `text/plain`，`Intent.EXTRA_TEXT` 为条目完整链接（与复制目标一致，ed2k 条目为完整 ed2k 链接），通过 `setPackage("com.pikcloud.pikpak")` 限定交给 PikPak；AndroidManifest 声明 `com.pikcloud.pikpak` 包可见性查询。未安装 PikPak（包名不存在）时提示 SnackBar「未安装 PikPak」且不启动任何 Activity；已安装但无法调起时提示「无法打开 PikPak」。
- 共享范围：`MagnetListTile` 同时用于影片详情页「磁链下载」Tab 与磁链搜索结果页，两处都改为点击弹出操作面板，并共用同一复制与 PikPak 打开逻辑。
- 测试：更新共享组件与详情页既有磁链点击测试，补充操作面板展示、复制一致性、PikPak 打开/未安装/调起失败、ed2k 传递完整链接、搜索页复用等测试。

## 目录结构

### 新建
- `lib/core/services/pikpak_link_opener.dart`：PikPak 打开结果枚举、抽象接口与 MethodChannel 默认实现（通道 `io.github.luxcis.jade/pikpak`，方法 `openLink`，返回 `opened`/`not_installed`/`failed`）。
- `test/core/services/pikpak_link_opener_test.dart`：平台通道调用与结果映射测试。
- `docs/comet/changes/magnet-action-sheet/specs/movie-magnets/spec.md`：`movie-magnets` 能力完整目标规格。

### 修改
- `lib/core/widgets/magnet_list_tile.dart`：点击弹出底部操作面板，保留现有复制逻辑，增加「使用 PikPak 打开」分支及结果提示，更新语义文案。
- `android/app/src/main/kotlin/io/github/luxcis/jade/MainActivity.kt`：注册平台通道，检查 PikPak 安装状态并通过 `ACTION_SEND` 显式交给 `com.pikcloud.pikpak`。
- `android/app/src/main/AndroidManifest.xml`：`<queries>` 增加 `com.pikcloud.pikpak` 包可见性声明。
- `test/core/widgets/magnet_list_tile_test.dart`：改为验证点击弹出面板、复制与 PikPak 操作。
- `test/features/movie_detail/movie_detail_screen_test.dart`：更新详情页磁链点击断言为面板流程。
- `test/features/search/magnet_search_results_screen_test.dart`：覆盖搜索页磁链条目同样弹操作面板。

# 用户决策

- 生效范围：用户明确操作面板在影片详情页与磁链搜索结果页都生效（共享组件统一改）。
- 工作区隔离：用户选择新 worktree（`comet/magnet-action-sheet`，基于 `dev`）。

# 非目标

- 不改变磁链列表的接口、字段映射、徽章、排版、分隔线与滚动位置。
- 不改变复制目标选择规则与提示文案。
- 不新增 pub 依赖，不引入本地化资源。
- 未安装 PikPak 时不提供应用商店跳转或下载引导，仅提示未安装。
- 不修改磁链搜索页的接口、排序与分页行为。

# 验收示例

- 点击磁链条目（详情页与磁链搜索结果页）弹出底部操作面板，面板含「复制」「使用 PikPak 打开」两项。
- 选择「复制」后剪贴板内容与 SnackBar 提示与改造前完全一致：磁力 url 优先、缺失时 hash 回退、ed2k 复制完整链接。
- 选择「使用 PikPak 打开」通过系统 Intent（`ACTION_SEND`、`text/plain`、包名 `com.pikcloud.pikpak`、`EXTRA_TEXT` 为条目完整链接）把链接交给 PikPak。
- 未安装 PikPak 时提示「未安装 PikPak」且不启动 Activity；已安装但调起失败时提示「无法打开 PikPak」。

# 状态机目录（State Machines）

本文件是 Jade（`Jdb_Flutter`）中**全部隐式/显式状态机**的单一索引，供开发者与 AI Agent 快速定位
状态归属、合法迁移、不变量与已知陷阱。

- 代码即事实：条目只记录**判断入口**与**不可从类型直接看出的约束**；迁移以源码为准。
- 枚举/阶段 getter 是视图的唯一判态入口：新增或修改 UI 分支时优先对 `phase` / `status` 穷尽
  `switch`，不要自行组合多个布尔字段。
- 每个状态机只应有一个所有者（`ChangeNotifier`、页面 `State` 或领域服务）；跨组件读取请通过
  `ListenableBuilder` / `Provider`，不要复制字段。

## 显式阶段型（推荐范式）

| 状态机 | 位置 | 状态与判态入口 | 关键迁移 / 不变量 |
|---|---|---|---|
| 分页列表 | `lib/core/widgets/pagination_controller.dart` | `PaginationPhase`：`initialLoading` `initialError` `empty` `content` `loadingMore` `refreshing` `loadMoreError`，`controller.phase` | `reloadWith` 递增 generation/reloadEpoch 并清错；旧代际响应丢弃；刷新失败保留旧内容与 `_pendingRefresh`，重试第 1 页成功整体替换；`refresh()` 默认保留旧内容；`dispose` 使在途响应失效 |
| 详情区块（磁链/相关清单） | `lib/features/movie_detail/services/detail_section_state.dart` | `DetailSectionPhase`：`loading` `loaded` `failed`，`DetailSectionState.phase` | `beginLoad()` 保留旧 items 并清错；`loaded` 替换；`failed` 保留旧 items 供调试但视图优先显示错误；`initiallyLoading` 决定构造/`reset()` 的初始 loading；`dispose` 后写操作全部忽略 |
| 短评区块（排序+列表） | 同上 `ReviewSectionState` | `ReviewSectionPhase`：`idle` `loading` `loaded` `failedEmpty`，`phase` / `sort` / `loading` | `beginLoad(sort)` 返回请求代际；`loaded(..., requestId:)` / `failedAsEmpty(requestId:)` 仅接受最新代际，防止切换排序后旧响应覆盖；失败为空态且允许对同一排序重试 |
| 短评状态（想/看过） | 同上 `ReviewStatusState` | `review`（nullable）+ `mutationLoading`；只能经 `updateReview` / `setMutationLoading` 写入 | 两字段独立通知；页面级互斥由 `mutationLoading` 守卫（`_createOrUpdateReview` / `_deleteCurrentReview`）；成功后 `_reviewMutationGeneration` 递增并后台刷新详情 |
| 首页分区 | `lib/features/home/services/home_provider.dart` | `HomeSectionPhase`：`initialLoading` `initialError` `empty` `content` `reloading` `failedWithContent`，`HomeSection.phase` | `_sectionGenerations[kind]` 保护所有写回（`loadSection` / `_refreshSection` / `reshuffle*`）；`refreshAll` 并发调用复用同一 Future；刷新失败且分区为空时结算为 `initialError`，避免永久 loading；`HomeScreen` 按 phase 渲染 |
| 预告片页面生命周期 | `lib/features/movie_detail/screens/movie_preview_screen.dart` | `_PreviewPhase`：`loading` `ready` `error`（`_buildBody` 穷尽分支） | `_lifecycleGeneration` 在 init/retry/dispose 递增；`_orientationReady` 表示方向已锁定可重试直达播放；`_isRetrying` 互斥重试；`_session` 仅 `ready` 时非空；失败/退出/重试均走幂等 `_cleanupSession`（有界超时，pause→dispose） |
| 预告片播放适配器 | `lib/features/movie_detail/services/movie_preview_playback.dart` | `MoviePreviewPlaybackState`（不可变快照，`ValueNotifier` 驱动） | 流事件映射 playing/buffering/completed/error/position/duration/aspect；`errorDescription` 粘滞；`dispose()` 幂等且取消 8 个订阅后释放 player；`_isDisposed` 之后丢弃所有事件 |
| 预告片操作层显隐 | `lib/features/movie_detail/widgets/movie_preview_controls_overlay.dart` | 派生条件：`_canAutoHide`（播放中、非缓冲/完成/错误）、`_holdsAutoHide`（手势/拖动进度条/倍速菜单）、`_visible`（`ValueNotifier`）+ `_hideTimer` | 进入不可自动隐藏态强制显示；从不可自动隐藏恢复为可自动隐藏时重置 3s 计时；手势/scrub/菜单期间取消计时并在结束时重新计时；单击显隐、双击播放/暂停、长按 2x、竖滑亮度/音量、横滑 seek |
| 预告片手势仲裁 | 同上 | `_GestureKind`：`none` `speedUp` `brightness` `volume` `seek`（单活跃） | 长按/横滑/竖滑互斥；取消回调不提交 seek（微任务内检查 `_pointerToken` 与 `_pointerCancelled`）；竖滑亮度/音量写入忽略失败但保留指示器；`didUpdateWidget` 切换 playback 时重置手势/scrub/rateController |
| 倍速控制器 | 同上 `_PlaybackRateController` | `selectedRate` / `appliedRate` / `desiredRate` + `isBoosted` / `isSyncing` / `isDisposed` | 并发请求合并且串行写入，仅 `appliedRate` 在成功后推进；写入失败回退 `desiredRate=appliedRate` 并在非 boost 时把 UI 选择回滚到 `appliedRate`；`restoreAndDispose` 排队恢复选定倍速 |
| 更新弹窗 | `lib/features/profile/widgets/profile_update_dialog.dart` | `_Phase`：`idle` `downloading` `verifying` `downloaded`；`ApkInstallOutcome`：`opened` `hashMismatch` `hashUnavailable` `openFailed`；`_FailureKind` 区分失败提示与按钮文案 | 下载成功后自动进入 verifying；`opened` 关闭弹窗；校验失败停 `downloaded`（hashMismatch 显示「重新下载」，其余显示「安装」）；`_operationId` 使关闭/重开后的迟到回调失效；校验编排异常统一落 `openFailed` 可重试态 |
| 检查更新会话 | `lib/features/profile/services/update_check_session.dart` | `UpdateCheckStatus`：`none` `upToDate` `hasUpdate`（仅内存，进程级 `shared`） | `none` 只能向 `upToDate`/`hasUpdate` 迁移，后两者互相覆盖；`upToDate` 时设置页按钮禁用 |
| 标题翻译按钮 | `lib/features/movie_detail/widgets/movie_detail_title_bar.dart` | `_TitleTranslationPhase`：`idle` `translating` `translated` + `_showTranslation` | `translating` 期间重复点击忽略；成功后缓存译文并可切换原文/译文；失败/未配置回到 `idle`；`didUpdateWidget` 标题变化时整体重置 |
| 启动流程 | `lib/core/providers/startup_provider.dart` | `StartupStatus`：`idle` `loading` `success` `failure` | `loading` 期间重复 `load()` 返回 false 不重入；失败前在候选线路间轮转（608/连接/超时）；成功后固定为 `success`（本进程不再 load）；`lastErrorRetryable` 标记失败类别 |
| 会话刷新 | `lib/core/services/session_refresh_service.dart` | `SessionRefreshStatus`：`success` `expired` `skipped` `failure` | 未登录 `skipped`；鉴权错误登出后 `expired`；网络/服务端错误保留原会话返回 `failure` |
| 域名线路 | `lib/core/network/domain_manager.dart` | `LineMode`：`auto` `manual` + `currentUrl` / `index` / `apiDomains` / 备份域名 | 所有入口经 `isValidBaseUrl` 校验；`applyStartup` 全量不合规时整体保持原状态；手动域名仍在新列表中保持手动，否则回退主域名；`rotate` 仅自动模式且多域名生效 |
| AI 翻译设置页 | `lib/features/profile/screens/ai_translation_settings_screen.dart` | `loading` / `saving` / `testing` / `dirty` / `allowPop` / `_testResult` | 加载完成前不判定 dirty；保存成功/确认放弃后 `_popAfterWrite`：先清 dirty + `allowPop=true`，下一帧再 pop（绕开 PopScope 旧值）；测试连接与保存各自互斥 |
| AI 翻译测试/翻译结果 | `lib/core/ai_translation/ai_translation_connection_tester.dart`、`ai_translation_service.dart` | `AiTranslationTestStatus`、`AiTranslationStatus` | 结果为值对象，失败分类互斥；超时/网络/HTTP/响应格式/未配置各有独立分类，错误文案已脱敏 |
| 鉴权拦截 | `lib/core/network/interceptors/response_interceptor.dart` | action/status 判定 | `JWTVerificationError`/`NonExistentUser` 或 HTTP 401 触发 `onAuthError`，除非请求标记抑制（`AuthRequestContext`）；成功响应解包 `data` 并解码 HTML 实体 |
| 域名切换拦截 | `lib/core/network/interceptors/domain_switch_interceptor.dart` | 请求级 `retryMarkerKey` + `_pendingRotation` | 608/连接错误且未重试过时标记重试；并发失败共享一次 `rotate()`；已在别的请求切换后的新域名则直接跟随重试，不重复轮转 |
| V2 签名拦截 | `lib/core/network/interceptors/signature_interceptor.dart` | 请求级 `ApiV2RequestContext`（注册/已重试/凭据） | `ClockSkew` 校时后重试一次；`DeviceExpired`/`InvalidSignature` 清凭据重注册后重试一次；注册请求只用 `X-JD-Key`，业务请求用 `X-JD-Device`；无凭据不回退 V1 |
| 设备注册 | `lib/core/network/device_registration_service.dart` | `_pending`（并发共享 Future）+ `DeviceCredentials` 完整性 | 已有完整凭据直接返回；`refreshDevice` 清空后重注册；`DeviceExpired` 时钟偏移重试一次；注册响应解析失败抛 `FormatException` 且不落盘 |
| 设备凭据仓库 | `lib/core/network/device_credentials.dart` | `loaded` / `cachedCredentials` | `read()` 幂等且有内存缓存；任一字段缺失视为未注册；`save` 拒绝不完整凭据；`clear` 尽力删两个键并置空缓存 |

## 隐式布尔/字段组合型

以下位置尚未抽出枚举（或不需要），修改前先读源码中的守卫与代际：

| 状态机 | 位置 | 状态载体 | 关键约束 |
|---|---|---|---|
| 分页视图渲染 | `lib/core/widgets/paginated_list_view.dart`、`movie_grid_view.dart`、`actor_grid_view.dart` | `PaginationController.phase` | 视图只读 phase；首屏错误→重试整页；尾部错误→仅点重试；追加中不重复滚动触发；刷新中保留内容并显示进度条 |
| 悬浮提示（SnackBar） | `lib/core/widgets/app_snack_bar.dart` | 普通路径 vs 根 Overlay 覆层；`_OverlaySnackBarHostState` 的 `_original/_displayed/_timer/_dismissing/_generation` | 两条展示路径互斥；新提示替换旧提示；`persist` 不自动计时；动画 dismissed 后清空；宿主重建经 `_attach` 补发 pending 展示/隐藏 |
| 详情页整体加载 | `lib/features/movie_detail/screens/movie_detail_screen.dart` | `_loading` / `_error` / `_detail` / `_saveToListOpening` / `_reviewMutationGeneration` | `_load` 重建三个区块状态并重置 review；详情失败整页重试；404 等走 `userFacingErrorMessage`；保存到清单 overlay 互斥；review 变更后只接受最新 generation 的刷新结果 |
| 存入清单面板 | `lib/features/movie_detail/widgets/save_to_list_sheet.dart` | `_loading` / `_loadingMore` / `_hasMore` / `_creating` / `_error` / `_loadGeneration` / `_pendingListIds` | 每次 `_loadFirstPage` 递增代际，旧分页响应丢弃；切换清单按 id 原地更新并乐观回滚；创建成功重载第一页并清空输入；分页不足 48 停止 |
| 观看短评表单 | `lib/features/movie_detail/widgets/watched_review_sheet.dart` | `_score` / `_submitting` / `_error` | 提交需评分 1–5 且内容非空；提交中禁用输入与按钮；失败显示「操作失败，请重试」并恢复可提交 |
| 影评操作 | `lib/features/movie_detail/screens/movie_detail_screen.dart` + `movie_review_actions.dart` | `ReviewStatusState` + `MovieReviewStatus`（`want_watch`/`watched`） | `mutationLoading` 互斥；鉴权错误静默交给全局处理；删除前确认（由按钮层触发）；成功更新 review 并后台刷新详情 |
| 在线播放打开 | `lib/features/movie_detail/screens/movie_detail_screen.dart`、`online_play_source_sheet.dart` | 设置开启+有 baseUrl → 应用内预览；否则选择内置源 → 外部浏览器 | 未配置/取消不动作；`launchUrl` 抛异常等同失败并提示；已配置时直达播放页不弹抽屉 |
| 预告片设备租约 | `lib/features/movie_detail/services/movie_preview_operation_manager.dart` + `orientation/system_ui/wakelock/lease` | 每屏一个 manager，`_activeLease`；三个独立 coordinator 各自的 `_owner`/`_owners` + 串行队列 | 方向/系统栏串行且 owner 校验防迟到覆盖；wakelock 用 owner 集合，最后一个释放才关闭；系统栏关闭前重查 owner；所有 release 幂等、失败忽略；`replaceOrientationLease` 保留 systemUi/wakelock |
| 自动轮播 | `lib/features/home/widgets/recommend_carousel.dart` | 派生 `_shouldAutoPlay`（多图 && 非 reduceMotion && 前台 && TickerMode.enabled） | 任一条件变化经 post-frame 调 `startAutoPlay`/`stopAutoPlay`；离屏分支 rebuild 不会重新启动计时；触屏暂停由 carousel 库处理 |
| 登录页 | `lib/features/auth/screens/login_screen.dart` | `_loading` / `_error` / `_captcha` / `_captchaLoading` / `_captchaRequestId` / 已编辑标记 | 验证码请求按 requestId 丢弃旧响应；服务端业务错误清空验证码并自动换图；网络错误保留验证码；提交前校验验证码非空且已加载；成功登录保存凭据、同步关注标签后按 `from` 跳转 |
| 注册页 | `lib/features/auth/screens/register_screen.dart` | `_loading` + 本地表单校验 | 提交互斥；失败提示服务端中文 message；成功跳登录页并保留 from |
| 搜索历史 | `lib/features/search/services/search_history_store.dart` + `search_screen.dart` | 历史列表（去重、最多 20 条）+ 注入/Provider 回退 store | store 变化通过监听同步；提交前保存历史，空关键词忽略；结果页首次进入也记录关键词 |
| 搜索分页去重 | `lib/features/search/services/search_screen_session.dart` | `_seenIds`（第 1 页清空） | 跨页去重；某页去重后为空即把 totalPages 收敛为当前页停止追加 |
| 搜索结果页 | `lib/features/search/screens/search_results_screen.dart` + `search_result_tabs.dart` | 7 个 Tab 各自保活 controller/filter；路由 query 变化以 `ValueKey(state.uri)` 重建整页 | 影片筛选变化从第 1 页 reload；实体/演员分页走 `SearchPageSession`；结果 Tab 滚动加载 |
| 磁链搜索结果 | `lib/features/search/screens/magnet_search_results_screen.dart` | `PaginationPhase` + `_sort` | 排序切换 reload；空态/错误/尾部重试由 phase 驱动 |
| 演员/类别/标签页控制器 | `lib/features/actors/services/actor_movie_controller.dart`、`categories/services/category_tab_controller.dart`、`profile/services/review_movies_tab_controller.dart` | 筛选/排序字段 + `PaginationController` | 条件变化 `reloadWith(preserveItems: true)` 保留旧内容；分类 tags 加载失败可重试、最多 5 个标签；`initialize` 幂等 |
| 收藏/清单写操作 | `lib/core/widgets/busy_page_mixin.dart` + `collected_*_screen.dart`、`my_lists_screen.dart` | `BusyPageState` 的 `_busy`（`ValueNotifier`）；收藏演员的 `_editing/_selectedIds/_loadedTabs` | `runBusyOperation` 互斥，失败日志+SnackBar，finally 复位；编辑模式仅选已加载 Tab；批量取关后重载已加载 Tab |
| 设置页异步项 | `lib/features/profile/screens/profile_settings_screen.dart` | `_cacheSizeBytes`（null=计算中）、`_appVersion`（占位/未知）、`_aiTranslationConfigured`（null=读取中）、`_checkingUpdate`、`_versionTapCount/_versionTapTimer` | 版本未就绪时拒绝检查更新；检查中显示进度；失败不记录结论；连点 5 次（2 秒窗口）揭示在线播放设置；清除缓存确认后置 0 并提示 |
| 在线播放地址编辑 | `lib/features/profile/widgets/profile_pickers.dart` | 对话框输入 + `SettingsProvider.setOnlinePlaybackBaseUrl` | 空白清除配置，非法地址忽略；保存后 SnackBar 区分清除/保存 |
| 收藏/收藏夹加载 | `lib/core/widgets/entity_tab_list_screen.dart`、`paginated_list_view.dart`、`profile_recent_viewed_screen.dart`、`profile_review_movies_screen.dart` | 各 Tab 独立 `PaginationController` + `PaginationPhase` | 每个 Tab 首次加载并保活；筛选/排序/清空后 reload 第 1 页 |
| 图片查看器 | `lib/core/widgets/image_gallery_viewer.dart` | `_currentIndex` + `PageController` + 每图 `PhotoViewController` | 初始下标夹取到有效范围；空列表展示「暂无图片」且标题 `0 / 0`；翻页更新计数 |
| 可展开短评 | `lib/core/widgets/review/expandable_review_content.dart` | `_expanded` | 点击展开/收起，长按选择文本不触发切换 |
| 短评点赞 | `lib/core/widgets/review_tile.dart` | `_liked` / `_likedCount` / `_liking` | 点击后乐观更新，请求中忽略重复点击，失败回滚 |
| 昵称首字母头像 | `lib/features/profile/screens/profile_screen.dart` | `_avatarInitial`（空/缺失用户名回退 `?`） | 未登录与已登录是两套纯展示分支 |

## 领域结果枚举（无内部状态）

| 枚举 | 位置 | 语义 |
|---|---|---|
| `UpdateHashStatus` | `lib/features/profile/services/update_service.dart` | `verified` / `mismatch` / `unavailable`（fail-closed） |
| `MovieReviewSort` / `MovieReviewStatus` | `lib/features/movie_detail/models/` | 短评排序与我的评状态（wire value 与服务端一致） |
| `CategorySort` / `CategoryFilter` | `lib/features/categories/models/category_filter.dart` | 不可变筛选值；`canToggle` 上限 5 |
| `Top250Filter` | `lib/features/rankings/models/top250_filter.dart` | 不可变筛选值；`startRank` 变化即 reload |
| `AdvancedSearch*` 枚举 | `lib/features/advanced_search/models/advanced_search_query.dart` | 查询参数与路由序列化 |
| `HomeSectionKind` | `lib/features/home/services/home_provider.dart` | 首页三个分区的代际键与切换分支 |
| `SessionRefreshStatus` | `lib/core/services/session_refresh_service.dart` | 启动会话校验结果 |
| `PikPakOpenResult` | `lib/core/services/pikpak_link_opener.dart` | 外部 Intent 打开结果 |
| `AiRequestProtocol` | `lib/core/ai_translation/ai_translation_settings.dart` | 三种 AI 协议与默认端点/请求路径 |

## 修改指引（DX / AX）

1. **改状态前先找表**：在本文件搜索目标文件/类名，确认它是否是已有状态机的成员，避免再造一套平行布尔字段。
2. **新状态机优先阶段化**：一个 `enum XxxPhase` + 一个 `phase` getter + 视图穷尽 `switch`；旧 getter 如需兼容可保留为派生属性。
3. **所有异步写回带代际**：请求前取 id/generation，完成后校验仍是当前代际（参考 `PaginationController`、`HomeProvider._sectionGenerations`、`ReviewSectionState.beginLoad`、`MoviePreviewScreen._lifecycleGeneration`）。
4. **互斥操作用 guard + finally**：如 `_isRetrying` / `mutationLoading` / `_busy` 守卫，`finally` 恢复；`dispose` 后所有 `notifyListeners`/`setState` 必须有 `mounted`/`_disposed` 保护。
5. **测试三件事**：合法迁移、非法迁移被忽略、旧代际/迟到回调不覆盖新状态。

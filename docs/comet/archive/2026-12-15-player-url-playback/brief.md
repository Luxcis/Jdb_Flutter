# 目标

调整影片详情页「在线播放」在已配置播放地址时的行为：

1. 当设置中的在线播放功能已开启（设置项处于显示状态）且配置了非空服务地址时，点击「在线播放」不再调起外部浏览器，而是进入应用内播放页，播放 `{BaseUrl}/player/{番号}`。
2. 服务地址仅表示基地址（如 `https://host.example`）：末尾斜杠归一后拼接 `/player/{番号}`；番号按既有规则去除两侧空白并转小写。含 `{number}` 的旧模板视为非法配置。
3. 未开启该设置或未配置服务地址时，保持现有内置播放源抽屉与系统浏览器打开流程不变。
4. 应用内播放页沿用现有播放页能力（横屏、屏幕常亮、沉浸系统栏、自管理手势操作层），标题显示影片标题，播放失败提示「播放失败」并可重试、返回。

# 范围

## 目录结构

### 修改

- `lib/core/utils/online_play_url.dart` — 服务地址的规范化、校验与播放链接构造（`{BaseUrl}/player/{番号}`）。
- `lib/core/providers/settings_provider.dart` — 地址配置读写沿用新校验语义并暴露规范化后的服务地址；非法存量加载时回退为空。
- `lib/core/storage/storage_keys.dart` — 地址配置存储键常量更名，键字符串保持不变以兼容既有配置。
- `lib/features/profile/screens/profile_settings_screen.dart` — 配置项副标题与输入提示跟随新语义。
- `lib/features/profile/widgets/profile_pickers.dart` — 地址输入弹窗的提示与校验文案跟随新语义。
- `lib/features/movie_detail/screens/movie_detail_screen.dart` — 设置已开启且配置了服务地址时推送应用内播放页；否则维持源抽屉与浏览器流程。
- `lib/features/movie_detail/models/movie_preview_args.dart` — 播放参数新增可选的失败提示文案（默认保持「预告片播放失败」）。
- `lib/features/movie_detail/screens/movie_preview_screen.dart` — 播放页使用参数中的失败提示文案。
- `test/core/utils/online_play_url_test.dart`、`test/core/providers/settings_provider_test.dart`、`test/features/profile/profile_sub_pages_test.dart`、`test/features/movie_detail/movie_detail_screen_test.dart`、`test/features/movie_detail/movie_preview_screen_test.dart` — 覆盖新地址语义、详情页分支与播放页文案。

### 不创建

- 不新增播放器实现、播放页面或播放依赖；复用现有 `MoviePreviewScreen` 与 media_kit 播放适配器。
- 不新增设置项，不改动配置项的揭示手势与可见性持久化。

# 非目标

- 不修改内置播放源注册表、源抽屉顺序与链接模板。
- 不修改预告片入口、预告片地址的线路替换逻辑与预告片失败文案。
- 不为播放地址增加解析、Referer、UA 或代理处理；这些由被配置的地址自身负责。
- 不改变「在线播放」按钮的显示条件、位置、禁用规则与点击回调结构。
- 不改变番号为空时的按钮禁用行为。
- 不改变设置项 5 连击揭示与持久化逻辑。

# 约束与不变量

- 文案中文硬编码，遵循 Material 3，不新增依赖。
- 地址配置为空串表示未配置；非空值必须是不含 `{`/`}` 的 http(s) 绝对地址，保留原有路径前缀，末尾斜杠归一后按 `{BaseUrl}/player/{番号}` 构造播放链接。
- 地址配置存储键字符串保持不变，避免破坏既有持久化数据。
- 进入应用内播放页前锁定横屏，播放期间保持常亮与沉浸，退出恢复设备状态，沿用既有操作层与生命周期约束。
- 本机 Flutter 命令统一加 `--no-pub`，避免重写 `pubspec.lock`。

# 决策

- D1：在线播放地址配置仅表示服务基地址；播放地址恒为 `{配置}/player/{番号}`，含 `{number}` 的旧模板配置视为非法并需重新填写。
- D2：仅当设置项已开启（可见状态为真）且服务地址非空时走应用内播放页；任一条件不满足时回退内置源抽屉与系统浏览器流程。
- D3：应用内播放页标题使用影片标题，失败提示「播放失败」；预告片入口仍显示「预告片播放失败」，两者互不影响。
- D4：配置项副标题显示当前服务地址或「未配置」；输入弹窗提示与错误文案说明服务地址格式与拼接规则，不新增其它交互。
- D5：番号按既有规则 trim 并小写化后拼入播放地址。

# 验收示例

- A1：设置项已开启并配置服务地址 `https://host.example`（或带末尾斜杠）时，在详情页点击「在线播放」进入应用内播放页，播放 `https://host.example/player/{小写番号}`，不调起系统浏览器、不弹出源抽屉。
- A2：服务地址带路径前缀（如 `https://host.example/app/`）时，拼接结果为 `https://host.example/app/player/{小写番号}`；番号两侧空白被去除并转小写。
- A3：设置项未开启，或已开启但服务地址为空时，点击「在线播放」仍弹出内置播放源抽屉，点选源后以系统浏览器打开该源链接，行为与现状一致。
- A4：设置页地址配置的读回与保存遵循新语义：空串清除配置；非空值须为不含 `{`/`}` 的 http(s) 绝对地址；非法值在弹窗内提示且不关闭；非法存量在加载时回退为空。
- A5：由配置地址进入的应用内播放页显示影片标题；播放失败显示「播放失败」并保留重试与返回；预告片播放页仍显示「预告片播放失败」。
- A6：`flutter analyze --no-pub` 无告警、`dart format` 无差异，上述相关测试全部通过。

# 待解决问题

（无）

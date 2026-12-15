# Capability: online-play-sources（影片详情页在线播放源）

本能力描述影片详情页的"在线播放"入口与播放方式：详情页操作按钮组中的"在线播放"按钮、本地在线播放地址配置、以及按配置情况选择「应用内播放页播放 `{BaseUrl}/player/{番号}`」或「播放源选择底部抽屉 + 系统浏览器打开」的完整行为。播放源由统一的源定义（策略）与内置注册表驱动，新增播放源只需追加源定义。文案中文硬编码、Material 3，遵循项目 RULES。

## 播放源定义与注册表

- 播放源抽象 `OnlinePlaySource`（`lib/features/movie_detail/models/online_play_source.dart`）暴露：稳定标识 `id`、展示名 `label`、域名说明 `host`、以及由影片番号构造目标链接的 `buildUrl(number)`。
- 通用实现 `UrlTemplateOnlinePlaySource` 以 URL 模板字符串构造链接：番号经 `trim()` 与小写化后代入 `{number}` 占位符；模板其余部分原样保留。
- 内置播放源注册表为单一 `const` 列表，按显示顺序包含：
  1. Jable：`https://jable.tv/videos/{number}`
  2. SupJav：`https://supjav.com/{number}`
  3. MissAV：`https://missav.live/{number}`
- 注册表是播放源的唯一事实来源：抽屉 UI 与 URL 构造只读注册表，不散落硬编码 URL。新增模板式源只需在注册表追加一条 const 定义；需要特殊构造逻辑的源可新增 `OnlinePlaySource` 实现类，UI 零改动。

### Scenario: 注册表顺序与内置三源

Given 任何调用方读取播放源注册表
When 遍历注册表条目
Then 顺序与内容为 Jable（jable.tv）、SupJav（supjav.com）、MissAV（missav.live），每个条目具备稳定 id、label、host 与可用的 buildUrl

### Scenario: 番号代入模板生成链接

Given 影片番号为 `IPX-538`
When 分别构造三个源的链接
Then 结果依次为 `https://jable.tv/videos/ipx-538`、`https://supjav.com/ipx-538`、`https://missav.live/ipx-538`；番号两侧空白被去除、字母转小写，模板其余部分不变

## 本地在线播放地址配置

- 设置页提供隐藏的在线播放地址配置项：默认不可见；在「当前版本」行 2 秒内连续点击 5 次后显示并持久化，重启后保持显示。
- 配置值表示服务基地址（`BaseUrl`），例如 `https://host.example`；也可以是带路径前缀的基地址（如 `https://host.example/app`）。末尾斜杠在保存时归一，使基地址不以 `/` 结尾。
- 空串表示未配置（清除配置）；非空值必须是 http(s) 绝对地址且包含非空 host，并且不得包含 `{` 或 `}` 字符（旧的 `{number}` 模板地址视为非法）。
- 设置读取时对存量值执行同样的合法性校验，非法值回退为空串（视为未配置）。
- 设置项副标题显示当前服务基地址，未配置时显示「未配置」；点击后弹出输入弹窗，输入非法时在弹窗内提示错误且不关闭，输入合法或留空确认后保存并关闭，并给出已保存/已清除提示。

### Scenario: 隐藏配置项的揭示与持久化

Given 设置页默认状态且本地未保存过配置项可见性
When 用户进入设置页
Then 在线播放地址配置项不可见；在「当前版本」行 2 秒内连续点击 5 次后配置项显示并提示「已显示在线播放设置」，重启后仍显示

### Scenario: 保存服务基地址

Given 配置项已显示
When 用户在输入弹窗中输入 `https://host.example/app/` 并确认
Then 配置保存为 `https://host.example/app`，设置项副标题显示该值，重启后读回一致

### Scenario: 输入非法地址被拒绝

Given 配置项已显示
When 用户输入非 http(s)、缺少 host、或包含 `{`/`}` 的地址并确认
Then 弹窗内显示错误提示且不关闭，配置保持原值不变

### Scenario: 非法存量回退

Given 本地存量配置含 `{number}` 或不是合法 http(s) 绝对地址
When 设置加载配置
Then 读回值为空串，详情页按未配置处理

## 配置地址构造播放链接

- 当配置了服务基地址 `BaseUrl` 时，影片番号经 `trim()` 与小写化后拼入 `{BaseUrl}/player/{番号}`。
- 基地址已归一去尾斜杠，因此无论输入是否带末尾斜杠，结果都只有一层 `/player/`。
- 构造出的链接为 http(s) 绝对地址，作为应用内播放页的播放地址。

### Scenario: 基地址拼接播放链接

Given 服务基地址为 `https://host.example`，影片番号为 `IPX-538`
When 构造播放链接
Then 结果为 `https://host.example/player/ipx-538`

### Scenario: 带路径前缀与空白番号

Given 服务基地址为 `https://host.example/app`，影片番号为 `  SSIS-001  `
When 构造播放链接
Then 结果为 `https://host.example/app/player/ssis-001`

## 详情页"在线播放"按钮

- 按钮组 `MovieReviewActions` 在原有按钮之前新增"在线播放"按钮（按钮组首位），样式与既有按钮一致（FilledButton、紧凑尺寸）。
- 按钮与影片评鉴（review）标记状态无关：未标记（想看）、想看（删除想看）、看过（删除看过）三种状态下均显示，且既有按钮的文案、Key、顺序与行为不变。
- 影片番号 trim 后为空时按钮置灰（onPressed 为 null），不响应点击。
- 点击"在线播放"仅触发 `onOnlinePlay` 回调；按钮本身不直接弹出抽屉、打开浏览器或进入播放页。

### Scenario: 三种标记状态下按钮组构成

Given 影片详情页分别处于未标记、想看、看过三种标记状态
When 渲染操作按钮组
Then 未标记状态依次为 在线播放、想看、看过、存入清单；想看状态依次为 在线播放、删除想看、看过、存入清单；看过状态依次为 在线播放、删除看过、存入清单；所有既有按钮的文案与 Key 保持不变

### Scenario: 点击在线播放触发回调

Given 影片番号非空且用户点击"在线播放"按钮
When 按钮点击完成
Then 触发 `onOnlinePlay` 回调一次；同一时刻按钮组的其余按钮行为不受影响

### Scenario: 番号空白时按钮禁用

Given 影片番号 trim 后为空字符串
When 渲染操作按钮组
Then "在线播放"按钮呈现禁用态且不可点击，不弹出抽屉；其余按钮不受影响

## 应用内播放（配置生效时）

- 当设置项已开启（隐藏配置项处于显示状态）且服务基地址非空时，点击"在线播放"进入应用内播放页，播放按上述规则构造的 `{BaseUrl}/player/{番号}` 链接；不弹出播放源抽屉，也不调起系统浏览器。
- 应用内播放页复用既有播放页（`MoviePreviewScreen`）：进入时锁定横屏、播放期间屏幕常亮与系统栏沉浸，展示自管理操作层（顶部返回与标题、底部播放控制与进度条、手势），退出时恢复设备状态并释放播放器。
- 播放页标题使用当前影片标题；播放失败（参数非法或初始化/播放错误）显示「播放失败」，并提供「重试」与返回按钮；重试重新初始化播放。

### Scenario: 配置生效时进入应用内播放页

Given 隐藏配置项已开启且服务基地址为 `https://host.example`，影片番号为 `SSIS-001`
When 用户在详情页点击"在线播放"
Then 不弹出播放源抽屉、不调起系统浏览器，进入应用内播放页并播放 `https://host.example/player/ssis-001`

### Scenario: 应用内播放页标题与失败提示

Given 从详情页进入的应用内播放页标题为影片标题
When 播放失败或播放参数非法
Then 页面显示「播放失败」及重试按钮，返回按钮可退出页面

## 未配置时的内置源抽屉与系统浏览器

- 当隐藏配置项未开启，或已开启但服务基地址为空时，点击"在线播放"保持既有流程：弹出底部播放源抽屉，点选源后用系统浏览器打开该源构造的链接。
- 抽屉使用 `showModalBottomSheet`（带拖动把手），按注册表顺序渲染源列表；每个条目展示源名称与域名说明，整条可点击。
- 抽屉不发起任何网络请求；列表内容完全来自注册表与当前影片番号。
- 抽屉可通过点击遮罩、拖动把手或系统返回关闭；关闭不产生副作用。
- 点选某个源后：抽屉先关闭，再用系统浏览器打开该源构造的链接；同一影片番号在抽屉生命周期内不变。
- 应用以 `url_launcher` 的 `LaunchMode.externalApplication` 调起系统浏览器打开链接，优先使用外部浏览器而非应用内视图。
- Android 端在 `AndroidManifest.xml` 声明 `<queries>` 的 `ACTION_VIEW` intent（`https` scheme），保证 Android 11+ 能解析外部浏览器。
- 调起失败（设备无可用浏览器等）时：显示 SnackBar「无法打开链接，请检查设备上的浏览器」，应用保持可用，抽屉可再次打开使用；不做自动重试。

### Scenario: 抽屉按序展示播放源

Given 未配置服务基地址（或隐藏配置项未开启），用户在详情页点击"在线播放"
When 抽屉弹出
Then 按顺序展示 Jable（jable.tv）、SupJav（supjav.com）、MissAV（missav.live）三个可点击条目，展示名称与域名说明，无网络请求发生

### Scenario: 点选源后关闭抽屉并传出链接

Given 抽屉已弹出且影片番号为 `IPX-538`
When 用户点选 MissAV 条目
Then 抽屉关闭，回调传出 MissAV 源及其构造的链接 `https://missav.live/ipx-538`；点选其他条目同理按各自模板传出

### Scenario: 点选后由系统浏览器打开

Given 用户点选了某个播放源
When 链接构造完成
Then 应用关闭抽屉并以外部浏览器方式打开该链接（`externalApplication`），不在应用内嵌 WebView

### Scenario: 浏览器调起失败降级

Given 设备无法处理目标链接（无可用浏览器）
When 调起失败
Then 显示 SnackBar「无法打开链接，请检查设备上的浏览器」，应用不崩溃，详情页与"在线播放"按钮可继续正常使用

# 目标

在影片详情页顶部可折叠标题栏的标题后新增「AI 翻译」按钮（仅展开态显示）；点击后使用已配置的 AI 翻译配置调用 AI 接口，把影片标题翻译为中文，并在标题栏内以译文替换标题（可切换回原文）。未配置 AI 翻译时给出明确引导，可直接进入设置页配置。

# 范围

- 标题栏 `MovieDetailTitleBar` 标题后新增翻译按钮：展开态可见，随滚动收起后随展开层淡出隐藏；按钮支持加载态、成功切换与失败提示。
- 新增影片标题翻译能力：读取已保存的 AI 翻译配置（协议、接口、密钥、模型、提示词），按所选协议构造并发送一次翻译请求，解析译文；密钥不进入日志与错误提示。
- 翻译成功后标题栏内以译文替换标题，按钮在「翻译/原文」间切换且不重复请求；失败时标题保持原文并提示原因。
- 未配置（含配置读取失败）时点击按钮：SnackBar 提示并提供「去配置」动作，跳转 AI 翻译设置页。
- 将 AI 翻译配置模型、配置存储、协议请求与测试连接基础设施从 `features/profile` 迁至 `lib/core/ai_translation/`，供设置页与影片详情页共同使用，避免 feature 之间互相依赖。
- 提示词内置默认值更新为本次给定的英文翻译模板；设置页已保存的自定义提示词优先生效。
- 测试覆盖：翻译请求的提示词构造/三协议请求与解析/失败分类与脱敏；标题栏按钮的展开收起可见性、加载态、成功替换与切换、未配置引导；设置页默认提示词更新。

## 目录结构

### Created

- lib/core/ai_translation/ai_translation_settings.dart — 从 profile 迁入：配置值对象、协议枚举、接口校验/规范化、按协议拼接请求地址、内置默认提示词（更新为本次英文模板）。
- lib/core/ai_translation/ai_translation_settings_store.dart — 从 profile 迁入：SharedPreferences + 安全存储读写配置。
- lib/core/ai_translation/ai_translation_connection_tester.dart — 从 profile 迁入：三协议测试连接实现。
- lib/core/ai_translation/ai_protocol_request.dart — 新增：三协议请求头/请求体/成功响应解析/错误消息/密钥脱敏的共享构造，供测试连接与翻译服务复用。
- lib/core/ai_translation/ai_translation_service.dart — 新增：影片标题翻译服务（提示词消息构造、按协议发送、译文解析、失败分类、脱敏；`http.Client` 与超时可注入）。
- test/core/ai_translation/ai_translation_service_test.dart — 新增：消息构造、三协议请求/解析、失败分类、脱敏、超时与空译文单元测试。
- test/core/ai_translation/ai_translation_connection_tester_test.dart — 从 test/features/profile 迁入（导入路径同步）。
- test/core/ai_translation/ai_translation_settings_store_test.dart — 从 test/features/profile 迁入（导入路径同步）。
- test/features/movie_detail/movie_detail_title_bar_translation_test.dart — 新增：标题栏翻译按钮的 widget 测试（展开/收起可见性、加载态、成功替换与切换、未配置引导与跳转、失败提示）。

### Modified

- lib/features/movie_detail/widgets/movie_detail_title_bar.dart — 标题后翻译按钮、展开态可见性、加载态、译文替换与原文切换；展开态测量为按钮预留宽度，收起态布局不变。
- lib/features/profile/screens/profile_settings_screen.dart — 配置 store 导入改为 core 路径。
- lib/features/profile/screens/ai_translation_settings_screen.dart — 配置模型/协议/测试连接导入改为 core 路径。
- test/features/profile/ai_translation_settings_screen_test.dart — 导入路径同步；默认提示词断言随新模板更新。
- test/features/profile/ai_translation_settings_entry_test.dart — 导入路径同步。
- test/features/movie_detail/movie_detail_screen_test.dart — 仅在新增依赖导致既有用例需要调整时修改（如 SnackBar/路由相互作用）。

### Deleted

- lib/features/profile/models/ai_translation_settings.dart — 迁移至 lib/core/ai_translation/（旧路径删除）。
- lib/features/profile/services/ai_translation_settings_store.dart — 迁移至 lib/core/ai_translation/（旧路径删除）。
- lib/features/profile/services/ai_translation_connection_tester.dart — 迁移至 lib/core/ai_translation/（旧路径删除）。
- test/features/profile/ai_translation_connection_tester_test.dart — 迁移至 test/core/ai_translation/（旧路径删除）。
- test/features/profile/ai_translation_settings_store_test.dart — 迁移至 test/core/ai_translation/（旧路径删除）。

### Not created

- 不新增独立 feature 目录：翻译入口与详情页强相关，标题栏改造留在 `features/movie_detail`；共享基础设施放 core。
- 不引入任何新第三方依赖：复用已有 `http` 与 `flutter_secure_storage`。
- 不新增全局 Provider / 不在启动阶段读取安全存储：配置在点击翻译时按需读取。
- 不新增 AI 配置项或设置页字段；不改动设置页现有交互与布局。

# 非目标

- 不翻译影片简介、演职员、标签等其他文本，不做批量翻译。
- 不做翻译历史记录、跨页面缓存、自动翻译或后台预翻译；译文仅在当前详情页生命周期内保留。
- 不引入流式输出、请求取消、失败自动重试、多配置切换。
- 不改动标题长按选择/复制/搜索既有能力与标题栏折叠动画参数（新增按钮除外）。
- 不修改 AI 翻译设置页的协议选项、字段、保存与测试连接逻辑；仅更新提示词默认值。

# 验收示例

- A1: 详情页处于顶部（标题栏展开）时，标题后显示翻译按钮；向下滚动标题栏收起后按钮不可见；标题为空（trim 后为空）时不显示按钮。
- A2: 已配置 AI 翻译时点击按钮，按已保存的协议与配置发起一次翻译请求；三种协议的地址、鉴权头、请求体符合既有规则；消息内容为「设置页提示词 + 空行 + `<translate_input>标题</translate_input>`」，提示词为空时仅发送后者。
- A3: 翻译成功后标题栏内以译文替换标题（标题区高度按译文重新计算）；按钮变为「显示原文」，再次点击切回原文、再点切回译文，切换过程不重复发起请求；请求进行中按钮显示加载态且不可重复触发。
- A4: 未配置 AI 翻译（含读取失败）时点击按钮，展示「请先在设置中配置 AI 翻译」提示并提供「去配置」动作，点击进入 AI 翻译设置页；该情形不发起翻译请求。
- A5: HTTP 非 2xx、网络不可达、15 秒超时、响应结构不符、译文为空五类失败分别展示可区分的中文提示，标题保持原文；所有提示与日志不含密钥明文。
- A6: AI 翻译设置页既有行为（入口、五字段与协议切换、密钥显隐、校验、持久化、测试连接、路由白名单）保持不变；提示词内置默认值改为本次给定英文模板，已保存的自定义提示词优先生效。

# 约束与不变量

- 文案中文硬编码，遵循项目 RULES；Material 3。
- feature 之间不互相依赖：AI 翻译配置模型/存储/协议能力位于 `lib/core/ai_translation/`，`features/profile` 与 `features/movie_detail` 均只依赖 core。
- 翻译请求不经过 `ApiClient` 与日志拦截器，避免密钥进入请求日志；展示文案与异常需对密钥脱敏（`[REDACTED]`）。
- 复用 `buildAiTranslationRequestUrl` 与三协议既有规则（路径、鉴权头、请求体、成功判定），与 `ai-translation-settings` 能力保持一致。
- 「已配置」判定沿用 `AiTranslationSettings.isConfigured`（接口、密钥、模型 trim 后非空）。
- 提示词消息构造：`提示词.trimRight() + '\n\n' + '<translate_input>' + 标题 + '</translate_input>'`；提示词 trim 后为空时消息仅为标签包裹的标题。
- Anthropic 翻译请求 `max_tokens` 取 1024；OpenAI 兼容与 Gemini 请求体不带该字段。
- 请求超时 15 秒，与测试连接保持一致。
- 不新增依赖；所有 flutter/pub 命令使用 `--no-pub`（本机 `pub get` 会重写 lock）。
- 标题栏展开/收起高度计算、长按选择、复制/搜索菜单、淡入淡出与无障碍语义不回退；收起态不显示翻译按钮。

# 决策

- D1: 翻译按钮位于展开态标题层内（标题区域末尾、与最后一行底部对齐），随展开进度淡出；收起态不显示。
- D2: 译文展示采用标题栏内替换原文，按钮在「原文/译文」间切换；切换不重复请求，译文在当前页面生命周期内缓存。
- D3: 使用已保存的 AI 翻译配置，不新增配置项；点击时读取，读取失败或未配置按「未配置」处理并引导到设置页。
- D4: 提示词取自设置页保存值，内置默认值更新为本次给定英文模板；消息在提示词后追加 `<translate_input>标题</translate_input>`（提示词为空时只发标签包裹的标题）。
- D5: 请求超时 15 秒；成功判定与失败分类沿用测试连接的协议规则；新增「接口返回空译文」失败分类。
- D6: AI 翻译配置模型/存储/测试连接迁至 `lib/core/ai_translation/`，并抽出共享协议请求构造，确保 feature 之间不互相依赖。
- D7: 翻译状态与请求流程内聚在标题栏组件中，通过可选注入的配置加载器与翻译服务保证可测试性；详情页其余组件不新增参数。

# 验证预期

- `flutter analyze --no-pub` 零问题。
- `flutter test --no-pub` 全量通过；新增测试覆盖 A1–A6 与三种协议、五类失败分支。
- `dart format --output=none --set-exit-if-changed lib test` 通过。
- 独立只读 Verifier 逐项核对全部验收项；UI 条目允许以 widget 测试作为可执行证据。

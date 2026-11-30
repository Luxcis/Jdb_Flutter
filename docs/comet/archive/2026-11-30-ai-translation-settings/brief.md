# 目标

在「我的-设置」页新增「AI 翻译」入口，点击进入二级设置页面，可配置 AI 请求协议、AI 接口（基础地址）、密钥、模型与提示词；配置本地持久化并在重启后保留，同时提供「测试连接」按当前输入发起一次所选协议的请求验证配置可用性。

# 范围

- 设置页 `ProfileSettingsScreen` 新增「AI 翻译」ListTile：翻译图标、右侧 chevron，位于「GitHub 代理」之后、「当前版本」之前；subtitle 显示配置状态（加载中「…」/「已配置」/「未配置」）。点击进入二级页，返回后刷新状态。
- 新增二级页「AI 翻译」：五项输入（协议、接口基础地址、密钥、模型、提示词）+「测试连接」+「保存」；协议用下拉选择，默认「OpenAI 兼容」，可选「Anthropic」「Gemini」；密钥默认遮蔽并可切换明文；提示词有内置默认文案。
- 持久化：协议、接口、模型、提示词写入 SharedPreferences；密钥写入 flutter_secure_storage（复用 `SecureValueStore` 抽象）。接口在保存时去首尾空白与末尾 `/`；密钥、模型去首尾空白；提示词原样保存。
- 校验：各项允许留空保存（协议恒有默认值）；接口非空时必须是合法 http/https 地址，否则拒绝保存并在字段下方提示，已保存配置不受影响。
- 测试连接：仅当接口、密钥、模型三项非空时可用；使用当前输入框内容（未保存也可测）；按所选协议拼接请求地址、构造鉴权头与请求体，按结果给出成功摘要或分类失败原因。
- 路由：新增 `/profile/settings/ai-translation`，与设置页一致地允许未登录访问。
- 测试覆盖：模型/协议/规范化纯函数、配置读写、三种协议的测试连接请求与错误分类、二级页交互与设置页入口。

## 目录结构

### Created

- lib/features/profile/models/ai_translation_settings.dart — 配置不可变模型、请求协议枚举（OpenAI 兼容/Anthropic/Gemini）、内置默认提示词，以及接口地址校验/规范化/按协议拼接请求地址的纯函数。
- lib/features/profile/services/ai_translation_settings_store.dart — 配置读写：协议/接口/模型/提示词走 SharedPreferences，密钥走 `SecureValueStore`；读取缺失时回退默认值（协议默认 OpenAI 兼容），空提示词不被默认文案覆盖。
- lib/features/profile/services/ai_translation_connection_tester.dart — 三种协议的测试连接：请求地址、鉴权头、请求体构造，超时、成功判定、错误分类与密钥脱敏；`http.Client` 与超时可注入。
- lib/features/profile/screens/ai_translation_settings_screen.dart — AI 翻译二级设置页（表单、协议选择、显隐、测试连接、保存、未保存返回确认）。
- test/features/profile/ai_translation_settings_store_test.dart — 模型默认值/规范化/三协议拼接与配置读写单元测试。
- test/features/profile/ai_translation_connection_tester_test.dart — 三种协议的请求格式、成功判定、HTTP/网络/超时/格式错误与脱敏单元测试。
- test/features/profile/ai_translation_settings_screen_test.dart — 二级页与设置页入口的 widget 测试。

### Modified

- lib/features/profile/screens/profile_settings_screen.dart — 新增「AI 翻译」入口、异步状态 subtitle、跳转与返回刷新；新增可注入的配置 store。
- lib/features/profile/screens/profile_sub_screens.dart — 导出新页面。
- lib/router/routes.dart — 新增 `profileAiTranslation` 路由常量。
- lib/router/app_router.dart — 注册二级路由，并把 `/profile/settings` 及其子路径加入未登录可访问白名单。
- lib/core/storage/storage_keys.dart — 新增协议/接口/模型/提示词四个 key 常量。

### Not created

- 不新增 `lib/features/ai_translation/` feature 目录——本能力当前只是设置项，沿用 profile feature 的 screens/services/models 分层。
- 不新增全局 Provider，也不把 AI 配置并入 `SettingsProvider`——避免应用启动阶段读取安全存储；配置状态由设置页与二级页按需异步读取。
- 不引入任何 AI/网络 SDK 依赖——测试连接复用已有的 `http`，密钥复用已有的 `flutter_secure_storage`。
- 不做自定义协议（自定义路径/鉴权方式）——本次只支持三种内置协议。

# 非目标

- 不实现实际翻译调用、翻译入口（影片标题/简介等）与自动翻译流程；本次只为后续能力提供配置与连通性验证。
- 不提供模型列表拉取、多套配置切换、配置导入导出、启用开关。
- 不支持自定义协议、自定义请求路径或自定义鉴权方式。
- 不做提示词占位符/变量解析；提示词按纯文本保存。
- 不修改设置页其他条目的顺序、文案与行为（「当前版本」仍为最后一行）。

# 验收示例

- A1: 设置页在「GitHub 代理」之后、「当前版本」之前展示「AI 翻译」条目（翻译图标、chevron）；未配置时 subtitle 为「未配置」，点击进入标题为「AI 翻译」的二级页。
- A2: 二级页展示「协议」「AI 接口」「密钥」「模型」「提示词」五项输入；协议默认「OpenAI 兼容」；首次打开时提示词预填内置默认文案；密钥默认以圆点遮蔽，点击显隐按钮切换明文，再次点击恢复遮蔽。
- A3: 修改协议与其余各项并保存成功后提示「已保存」并返回设置页，subtitle 变为「已配置」；重新进入二级页各项（含协议）为保存值；模拟重启（重新创建 store 读取）后仍保留。
- A4: 接口填写非法地址（如 `ftp://x`、`abc`）时保存被拒绝，接口字段下方显示「请输入合法的 http/https 地址」，已保存配置保持不变；合法地址保存时被规范化为去首尾空白与末尾斜杠的形式；三种协议分别拼出 `基础地址 + /chat/completions`、`基础地址 + /v1/messages`、`基础地址 + /v1beta/models/{model}:generateContent`，已以对应路径结尾时不重复追加。
- A5: 各项允许留空保存；从未保存过提示词时展示默认文案；保存空提示词后再次进入显示为空字符串，不被默认文案覆盖；接口/密钥/模型任一为空时 subtitle 为「未配置」。
- A6: 接口、密钥、模型任一为空时「测试连接」禁用并提示需填写三项；三项补全后按钮可用；测试进行中按钮显示加载态且不可重复触发。
- A7: 选择「OpenAI 兼容」时使用当前输入发起测试：向 `基础地址 + /chat/completions` 发送 POST，请求头含 `Authorization: Bearer <密钥>` 与 `Content-Type: application/json`，请求体含 `model` 与 `messages`。
- A8: 测试连接收到 2xx 且响应符合所选协议格式时展示成功与回复摘要；HTTP 非 2xx、网络不可达、15 秒超时、响应格式不符时分别展示可区分的中文失败原因（格式不符文案为协议中立）；所有提示与日志均不包含密钥明文。
- A9: 有未保存修改时返回会弹出「放弃未保存的修改？」确认：取消则留在页面且输入保留，放弃则丢弃修改并返回设置页且不写盘。
- A10: 二级页「协议」下拉可切换「OpenAI 兼容」「Anthropic」「Gemini」，切换后接口字段的示例提示随之变化；保存后重进保留所选协议。
- A11: 选择「Anthropic」时向 `基础地址 + /v1/messages` 发送 POST，请求头含 `x-api-key: <密钥>`、`anthropic-version: 2023-06-01` 与 `Content-Type: application/json`，请求体含 `model`、`max_tokens` 与 `messages`；2xx 且 `content[0].text` 为字符串时判定成功并展示摘要。
- A12: 选择「Gemini」时向 `基础地址 + /v1beta/models/{model}:generateContent` 发送 POST，请求头含 `x-goog-api-key: <密钥>` 与 `Content-Type: application/json`，请求体为 `contents[0].parts[0].text`；2xx 且 `candidates[0].content.parts[0].text` 为字符串时判定成功并展示摘要。

# 约束与不变量

- 文案中文硬编码（RULES：不引入 l10n/arb）。
- 密钥只写 flutter_secure_storage，不写 SharedPreferences、不写日志、不出现在任何错误提示中；错误信息如含密钥一律替换为 `[REDACTED]`。Gemini 协议使用 `x-goog-api-key` 请求头传密钥，密钥不放入 URL 查询参数。
- 保存顺序：先写密钥（空则删除），成功后再写其余四项；任一步失败提示「保存失败，请重试」，不返回、不提示已保存。
- 现有设置项与页面行为不回退：外观模式、模糊开关、线路选择、清除缓存、GitHub 代理、当前版本（含 5 连击 Token 入口）保持原样。
- 路由白名单只新增设置页子路径；其他 `/profile/**` 仍要求登录。
- 不新增依赖；所有 flutter 命令使用 `--no-pub`（本机 `pub get` 会重写 lock）。
- 测试连接不经过 `ApiClient`/日志拦截器，避免密钥进入请求日志。
- 协议切换不改变已填写的接口/密钥/模型/提示词内容；测试连接始终按当前所选协议发起。

# 决策

- D1（Q1）：密钥存 flutter_secure_storage；协议、接口、模型、提示词存 SharedPreferences。
- D2（Q2）：各项一起编辑，显式「保存」按钮统一校验落盘；保存成功后提示并返回设置页；返回时有未保存修改先确认。
- D3（Q3）：各项允许留空保存（协议恒有值）；仅接口非空时校验 http/https 合法性，非法拒绝保存。
- D4（Q4）：增加「测试连接」能力。
- D5（Q5）：接口语义为「基础地址」；测试时按协议拼接路径；若地址路径已以对应路径结尾（如 Azure/代理端点）则原样使用。
- D6（Q6）：测试连接按协议构造请求，超时 15 秒；2xx 且响应结构符合协议即判定成功。
- D7（Q7）：测试连接仅当接口、密钥、模型三项 trim 后均非空时可用；提示词与协议不参与（协议恒有值）。
- D8：设置页上的「已配置」判定为接口、密钥、模型三项均非空；状态在设置页进入时与从二级页返回后异步读取，读取失败按「未配置」处理。
- D9：内置默认提示词为「请将以下内容翻译为简体中文，保持番号、人名与专有名词不变，只输出译文。」；仅在从未保存提示词时使用。
- D10：测试连接结果在页面内联展示（成功含回复摘要，失败含原因），不使用弹窗；测试请求使用当前输入而非已保存配置。
- D11（Q8）：支持三种协议——OpenAI 兼容（默认）、Anthropic、Gemini；不支持自定义协议。
- D12：协议随配置持久化（新增第 4 个 SharedPreferences key），读取缺失时回退「OpenAI 兼容」。
- D13：协议规则——OpenAI 兼容：`/chat/completions` + `Authorization: Bearer` + 请求体 `model`/`messages`，成功取 `choices[0].message.content`；Anthropic：`/v1/messages` + `x-api-key` + `anthropic-version: 2023-06-01` + 请求体 `model`/`max_tokens`/`messages`，成功取 `content[0].text`；Gemini：`/v1beta/models/{model}:generateContent` + `x-goog-api-key` + 请求体 `contents[].parts[].text`，成功取 `candidates[0].content.parts[0].text`。
- D14：失败文案协议中立——格式不符统一为「响应格式与所选协议不匹配」；HTTP 错误仍显示状态码，并在响应含 `error.message` 时附加（截断至 100 字符）。
- D15：接口字段示例提示随协议变化：OpenAI 兼容 `https://api.openai.com/v1`、Anthropic `https://api.anthropic.com`、Gemini `https://generativelanguage.googleapis.com`。

# 验证预期

- `flutter analyze --no-pub` 零问题。
- `flutter test --no-pub` 全量通过；新增测试覆盖 A1–A12 的行为与错误分支（含三种协议）。
- `dart format --output=none --set-exit-if-changed lib test` 通过。
- 独立只读 Verifier 逐项核对 A1–A12；涉及 UI 的条目允许以 widget 测试作为可执行证据。

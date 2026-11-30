# Capability: movie-title-translation（影片标题 AI 翻译）

本能力描述影片详情页标题栏中「AI 翻译」入口的完整行为：按钮在展开态的展示与收起态隐藏、使用已保存 AI 翻译配置发起翻译请求、提示词与消息构造、按三种协议发送与解析、译文在标题栏内的替换与原文切换，以及配置缺失与请求失败的反馈。文案中文硬编码，遵循项目 RULES；协议与提示词配置沿用 `ai-translation-settings` 能力。

## 入口与可见性

- 标题栏展开态在标题区域末尾（与最后一行标题底部对齐）显示翻译按钮：`Icons.translate`，40×40 命中区域，工具提示与无障碍语义为「翻译标题」。
- 按钮仅在展开态显示：随展开进度与标题一起淡出；标题栏完全收起后不显示，收起态工具栏布局与高度不变。
- 标题 trim 后为空时不显示按钮（无内容可翻译）。
- 按钮位于标题文本之外，不参与长按选择/复制/搜索；标题的既有选择、复制、搜索能力与折叠动画不变。
- 展开态测量标题换行时为按钮预留水平空间（按钮宽度与间距），避免文字被按钮遮挡。

### Scenario: 展开态显示、收起态隐藏

Given 影片详情页已加载且标题非空
When 页面处于顶部（标题栏展开）
Then 标题区域末尾显示翻译按钮
When 用户向下滚动使标题栏收起
Then 翻译按钮不可见，收起态单行标题与返回按钮保持原样
And 标题 trim 后为空时展开态也不显示翻译按钮

验收：A1

## 配置读取与未配置引导

- 点击按钮时按需读取已保存的 AI 翻译配置（协议、接口、密钥、模型、提示词）；不在应用启动或页面加载阶段读取安全存储。
- 配置读取失败，或接口/密钥/模型 trim 后任一为空（`AiTranslationSettings.isConfigured` 为 false），视为未配置：
  - 不发起翻译请求，标题保持原文。
  - 展示 SnackBar「请先在设置中配置 AI 翻译」，附「去配置」动作；点击进入 AI 翻译设置页（`/profile/settings/ai-translation`）。
- 已配置时直接进入请求流程，不展示该提示。

### Scenario: 未配置时提示并可跳转设置页

Given 本地未保存完整的 AI 翻译配置，或读取配置失败
When 用户点击标题后的翻译按钮
Then 不发起翻译请求，标题保持原文
And 展示「请先在设置中配置 AI 翻译」提示与「去配置」动作
And 点击「去配置」进入标题为「AI 翻译」的设置页

验收：A4

## 提示词与消息构造

- 提示词取自 `AiTranslationSettings.prompt`（设置页保存值；从未保存时为内置默认值）。
- 消息内容由两部分拼接：先取提示词原文并去除末尾空白（`trimRight`），再追加两个换行，最后追加 `<translate_input>` + 当前影片标题 + `</translate_input>`。
- 提示词 trim 后为空时，消息仅为 `<translate_input>标题</translate_input>`。
- 标题原样放入标签，不 trim、不转义、不改写。
- 提示词本身不被改写或解析（除上述拼接外不做占位符替换）。

### Scenario: 消息包含提示词与标签包裹的标题

Given 已保存提示词为 `P`（trim 后非空），影片标题为 `T`
When 翻译请求发出
Then 请求消息为 `P.trimRight()` + 两个换行 + `<translate_input>T</translate_input>`
And 提示词 trim 后为空时消息为 `<translate_input>T</translate_input>`

验收：A2

## 请求与协议

- 请求地址按既有 `buildAiTranslationRequestUrl` 规则拼接（接口基础地址 + 对应协议路径），超时 15 秒；使用独立 `http.Client`，不经过 `ApiClient` 与日志拦截器。
- 请求头与请求体按协议：
  - OpenAI 兼容：`Authorization: Bearer <密钥>`、`Content-Type: application/json`、`Accept: application/json`；请求体 `{"model": <模型>, "messages": [{"role": "user", "content": <消息>}]}`。
  - Anthropic：`x-api-key: <密钥>`、`anthropic-version: 2023-06-01`、`Content-Type: application/json`、`Accept: application/json`；请求体 `{"model": <模型>, "max_tokens": 1024, "messages": [{"role": "user", "content": <消息>}]}`。
  - Gemini：`x-goog-api-key: <密钥>`、`Content-Type: application/json`、`Accept: application/json`；请求体 `{"contents": [{"parts": [{"text": <消息>}]}]}`；密钥不放入 URL 查询参数。
- 成功解析：HTTP 2xx 且按协议取到文本——OpenAI 兼容 `choices[0].message.content`、Anthropic `content[0].text`、Gemini `candidates[0].content.parts[0].text`。
- 译文处理：取到的文本去除首尾空白后作为译文；去除后为空视为失败「接口返回空译文」。
- 响应按 UTF-8 解码（不依赖响应头 charset）。

### Scenario: OpenAI 兼容协议请求与解析

Given 协议为「OpenAI 兼容」，接口 `https://api.openai.com/v1`、密钥 `k`、模型 `m`，且提示词非空
When 用户点击翻译按钮
Then 向 `https://api.openai.com/v1/chat/completions` 发送 POST，请求头含 `Authorization: Bearer k` 与 `Content-Type: application/json`
And 请求体含 `model: m` 与 `messages`，消息内容符合上文构造
And 返回 2xx 且 `choices[0].message.content` 为文本时，以该文本作为译文

验收：A2

### Scenario: Anthropic 与 Gemini 协议请求与解析

Given 协议为「Anthropic」或「Gemini」且配置完整
When 用户点击翻译按钮
Then Anthropic 向 `基础地址 + /v1/messages` 发送 POST，请求头含 `x-api-key`、`anthropic-version: 2023-06-01`，请求体含 `model`、`max_tokens: 1024` 与 `messages`
And Gemini 向 `基础地址 + /v1beta/models/{模型}:generateContent` 发送 POST，请求头含 `x-goog-api-key`，密钥不出现在 URL
And 分别从 `content[0].text`、`candidates[0].content.parts[0].text` 取译文

验收：A2

## 结果展示与状态

- 请求进行中：按钮显示加载指示且不可重复触发；标题保持原文。
- 成功后：标题栏以译文替换标题文本（展开态与收起态均显示当前选择的文本），标题区高度按译文重新测量；按钮语义切换为「显示原文」。
- 再次点击按钮：在译文与原文之间切换，不重复发起请求；译文在当前页面生命周期内缓存，切回原文后再次点击直接切回译文。
- 按钮语义随状态变化：显示原文且已有译文时为「翻译标题」（点击切回译文），显示译文时为「显示原文」。
- 失败后：标题保持原文，按钮恢复可点击，通过 SnackBar 展示失败原因。
- 离开详情页并重新进入后不保留译文与状态，恢复为原文和初始按钮。

### Scenario: 成功后替换标题并可切换

Given 已配置 AI 翻译且请求成功返回译文 `译`
When 翻译完成
Then 标题栏以 `译` 替换标题展示，按钮语义为「显示原文」
When 再次点击按钮
Then 标题恢复为原文，且不发起新请求
When 再点击一次
Then 标题再次展示 `译`，且仍不发起新请求

验收：A3

### Scenario: 请求中加载态阻止重复点击

Given 已配置 AI 翻译且请求尚未返回
Then 翻译按钮显示加载指示且不可重复触发
And 标题保持原文

验收：A3

## 失败处理

- HTTP 非 2xx：展示「接口返回 HTTP <状态码>」；响应 JSON 含 `error.message` 时附加该信息（截断至 100 字符）。
- 网络不可达/连接失败：展示「无法连接接口，请检查地址与网络」。
- 超时（15 秒）：展示「翻译超时（15 秒）」。
- 2xx 但响应结构不符合所选协议：展示「响应格式与所选协议不匹配」。
- 2xx 且取到的文本 trim 后为空：展示「接口返回空译文」。
- 所有提示、异常消息与日志均不得包含密钥明文；若服务端文本包含密钥，替换为 `[REDACTED]`。

### Scenario: 失败分类且不泄露密钥

Given 密钥为 `sk-secret` 且其余配置完整
When 服务端返回 401（响应含 error.message）、网络不可达、15 秒无响应、响应结构不符或返回空译文
Then 分别展示可区分的中文失败提示，标题保持原文
And 所有提示均不包含 `sk-secret`

验收：A5

## 与既有能力的关系

- 复用 `ai-translation-settings` 的配置模型、持久化与协议规则；本能力不新增或修改配置项。
- 不改变标题栏的折叠布局、标题选择/复制/搜索、返回按钮与无障碍语义；新增按钮有独立语义。
- 译文不写入本地存储，不参与持久化。

### Scenario: 标题选择与折叠行为不回退

Given 详情页处于展开态
When 用户长按标题或滚动折叠
Then 仍展示复制/搜索/全选菜单，折叠动画与高度计算保持原有行为
And 翻译按钮仅在展开态可见且不干扰标题选择与页面滚动

验收：A1

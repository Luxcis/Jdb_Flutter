# 目标

在检索页（`/search`，顶部为搜索输入框）AppBar 输入框右侧新增一个「高级检索」图标按钮作为入口；点击进入新建的「高级检索」页，按参考文档的 `/api/v1/advanced_search` 契约编辑全部筛选条件（类型、关键字、匹配方式、发行日期、评分、演员/片商/系列/导演/发行商、类别、条件开关、排序），提交后进入结果页，以 3 列影片网格分页展示结果。结果页顶部展示条件汇总 chips：影片类型不可删除，其余条件可点击删除并实时重新搜索；除类型外的条件全部删除后返回高级检索表单页。演员/片商/系列/导演/发行商通过 `GET /api/v1/advanced_search/suggestions` 联想选择，类别通过标签接口选择。

参考来源：
- 参数与行为文档：`/Users/luxcis/data/workspace/AI/reverse-skill/work/jdb-v1.9.43.7/report/advanced-search-params.md`
- 四张界面参考图（微信临时目录，已在本轮会话中逐张查看）：
  - 图1 高级检索表单（繁体，完整字段，未填写）
  - 图2 高级检索表单（简体，已填写，展示已选值与类别 chips）
  - 图3 演员多选联想页
  - 图4 系列单选联想页
  - 图5 检索结果页（共 2 个条件：有码 + 关键字「喉奥 户外」）
  - 图6 检索结果页（共 4 个条件：有码 + 发行日期 + 评分 + 含磁链）

# 范围

- 检索页入口：`SearchScreen` AppBar 的搜索输入框右侧新增图标按钮（`Icons.tune`、tooltip「高级检索」），点击以 `push` 进入高级检索页并保留返回。
- 新增高级检索表单页：AppBar 标题「高级检索」+ 右侧「重置」；底部通栏「搜索」按钮；表单分区：基本（类型 chips、关键字输入、关键字符合分段按钮、发行日期起/迄、最低/最高评分）、人物与厂商（演员可多选、片商/卖家、系列、导演、发行商）、类别（可多选，带删除的 chips）、条件（6 个开关 chips）、排序（相关度/发行日期）；条件行的名称（左）与值（右）底部对齐，分区之间使用细分隔线。
- 新增联想选择页（演员/片商/系列/导演/发行商共用）：AppBar 内搜索输入框 +「搜索」「完成」；演员多选（最多 6 位）需点「完成」返回；其余四类单选，点击任一结果项即自动选中并返回高级检索表单（点击当前已选项则清除并返回）；打开时以当前已选项初始化；未输入不发请求；五类实体统一至少 2 个字符才发请求；新搜索取消上一次请求；选择结果回填表单。
- 新增类别选择：从标签接口按当前类型拉取分组标签，多选最多 6 个；表单内以「名称 ×」chip 展示；未选择时展示提示「点选类别，可多选」。
- 新增结果页：解析高级检索参数，调用 `GET /api/v1/advanced_search`（`page` 从 1 开始、`limit` 固定 48），以 3 列影片网格分页展示；首次加载失败可重试，空结果显示空状态；返回可回到表单继续修改。
- 结果页顶部条件汇总区（参考新增结果页截图）：
  - 左侧显示「共 N 个条件」（N = 条件 chip 数量，含影片类型），右侧为「清除全部」。
  - chip 顺序：影片类型（有码/无码/欧美/FC2/动漫，**不可删除**，无删除图标）→ 关键字 → 发行日期（「发行 2020-01 ~ 不限」）→ 评分（「评分 3 ~ 不限」）→ 演员 → 片商 → 系列 → 导演 → 发行商 → 类别 → 条件开关（可播放/含磁链/字幕/单体/含预览图/含预告片）。
  - 除影片类型外每个 chip 带删除图标；删除后立即按剩余条件重新请求第一页并刷新网格（不离开当前页）。
  - 当除影片类型外的条件全部被删除（逐个删除或点「清除全部」）时，自动返回高级检索表单页，不再发起仅含类型的请求。
  - 结果页与高级检索表单共享同一份条件状态：结果页删除条件会同步回表单；点「修改」或返回时回到表单，表单展示剩余条件。
- AppBar：标题「检索结果」，右侧「修改」；返回与「修改」都回到高级检索表单页。
- 结果网格沿用现有 `MovieGridView` + `MovieCard`（不改造全局影片卡片样式，不实现参考图中的日期/「含磁链」/「可播放」等卡片角标）。
- 请求契约严格按参考文档：`type`/`qm`/`sort_by`/`page`/`limit` 五个参数必定发送；其余参数仅在设置时发送；布尔条件选中发送字符串 `"1"`，未选中不发送该键；多值 ID 用英文逗号连接；评分按 `formatScore`（整数不带小数点）；`q` 为空格连接的关键字。
- 登录鉴权遵循项目统一方向：入口与页面不做路由级登录拦截，接口鉴权错误由 `ResponseInterceptor` 统一触发登录跳转，页面保留在返回栈中。
- 测试：表单默认态与编辑/重置、参数构造、选择页边界（最小长度/上限/取消/空结果）、结果页分页与空/错误态、检索页入口跳转。

## Source coverage

覆盖边界：用户明确提供的参考文档全文（第 1–10 节，含参数表、边界与联想选择规则）与六张参考图所描述的高级检索界面（表单、演员多选、系列单选、结果页条件汇总）；不包含文档中与其他功能无关的逆向背景与方法论内容。文档第 7 节实测数据、第 8/10.6 节静态证据索引、第 6 节示例与第 9 节摘要按背景/验证参考处理。

| Source item and location | Read status | Content to preserve | Spec location | Acceptance ID | Coverage status | Reason or replacement |
| --- | --- | --- | --- | --- | --- | --- |
| S1 文档头部：接口路径/方法/鉴权 | complete | `GET /api/v1/advanced_search`，Query String 传参，需 Bearer token 与 jdsignature | specs/advanced-search/spec.md「请求契约」 | A14 | covered | 当前需求 |
| S2 文档 §1 请求链路 | complete | `type`/`qm`/`sort_by`/`page`/`limit` 必定存在；可选参数有值才加入；布尔为真写 `"1"` | 同上 | A14 | covered | 当前需求 |
| S3 文档 §2 参数总表 | complete | 参数名、类型、必发性、允许值、默认值、编码方式 | 「请求契约」「表单字段」 | A2、A3、A6、A7、A14 | covered | 当前需求 |
| S4 文档 §3.1 `type` | complete | 0=有码/1=无码/2=欧美/3=FC2/4=动漫；默认 0；无“全部类型” | 「基本·类型」 | A2、A3 | covered | 当前需求 |
| S5 文档 §3.2 `qm` | complete | `all`=全部（AND）/`any`=任一（OR）；默认 `all` | 「基本·关键字符合」 | A5 | covered | 当前需求 |
| S6 文档 §3.3 `sort_by` | complete | `relevance`=相关度/`release`=发行日期；默认 `relevance` | 「排序」 | A12 | covered | 当前需求 |
| S7 文档 §3.4 `page` | complete | 页码 `>=1`，默认 1；超出结果集返回空页 | 「结果页」 | A15 | covered | 当前需求 |
| S8 文档 §3.5 `limit` | complete | App 固定发送 48 | 「请求契约」 | A14 | covered | 当前需求 |
| S9 文档 §3.6 `q` | complete | 关键字空格分隔、最多 5 个；空则不发送 | 「基本·关键字」 | A4 | covered | 当前需求 |
| S10 文档 §3.7 `released_start/end` | complete | 日期字符串，客户端不校验格式/大小；由年月选择器产生 | 「基本·发行日期」 | A6 | covered | 当前需求 |
| S11 文档 §3.8 `score_min/max` | complete | 0.0–5.0、步长 0.5；`formatScore` 整数不带小数；不校验 min<=max | 「基本·评分」 | A7 | covered | 当前需求 |
| S12 文档 §3.9 `actor_ids` | complete | 0–6 个 ID 英文逗号连接；空列表不发送 | 「人物与厂商·演员」「联想选择页」 | A8 | covered | 当前需求 |
| S13 文档 §3.10 单值 ID 参数 | complete | `maker_id`/`series_id`/`director_id`/`publisher_id` 各为单值，不支持逗号拼接 | 「人物与厂商」「联想选择页」 | A9 | covered | 当前需求 |
| S14 文档 §3.11 `tag_ids` | complete | 0–6 个类别 ID 英文逗号连接；数据来自标签接口而非联想接口 | 「类别」 | A10 | covered | 当前需求 |
| S15 文档 §3.12 布尔条件 | complete | 6 个条件选中发送 `"1"`，未选中不发送 `"0"` | 「条件」 | A11 | covered | 当前需求 |
| S16 文档 §4 字段枚举与参数映射 | complete | 条件类型到查询参数的映射关系 | 「参数映射」 | A3–A11 | covered | 实现映射依据 |
| S17 文档 §5 联想/选择器接口 | complete | `GET /api/v1/advanced_search/suggestions` 与 `kind`/`q`/`type` 参数 | 「联想选择页·请求」 | A8、A9 | covered | 当前需求 |
| S18 文档 §6 请求示例 | complete | 最小请求与组合参数示例可用于核对请求构造 | 「请求契约」 | A14 | covered | 验证参考（示例不单独派生验收） |
| S19 文档 §7 服务端实测边界 | complete | type 非法回退 0、limit 上限 50/零负默认 24、page 下限 1 等服务端行为 | 「请求契约·兼容说明」 | — | background | 服务端行为，客户端固定 limit=48、page>=1 已覆盖；其余不影响客户端实现 |
| S20 文档 §8 静态证据索引 | complete | 逆向代码位置索引 | — | — | background | 实现参考，不派生产物要求 |
| S21 文档 §9 结论摘要 | complete | 与 §1–§3 重复的摘要 | — | — | background | 重复内容，不重复映射 |
| S22 文档 §10.1 共用入口 | complete | 五类实体共用选择页；`kind` 取值 actor/maker/series/director/publisher | 「联想选择页」 | A8、A9 | covered | 当前需求 |
| S23 文档 §10.2 联想请求 | complete | 无 page/limit；初始不请求；点搜索或键盘提交才请求；新搜索取消上次；最小长度由客户端限制；`type` 带入 | 「联想选择页」 | A8、A9、A16 | covered | 最小长度具体数值（原文档为演员 2/其余 4）被用户决策覆盖为五类统一 2；其余内容仍生效 |
| S24 文档 §10.3 联想响应结构 | complete | `{kind, items:[{id,name,other_name,avatar_url,type,videos_count}]}` | 「联想选择页·响应」 | A8、A9 | covered | 当前需求 |
| S25 文档 §10.4 选择与回填规则 | complete | 演员最多 6 位并提示；其余单选替换；打开时初始化已选；id 写入参数、name 仅展示 | 「联想选择页·选择与回填」 | A8、A9 | covered | 当前需求 |
| S26 文档 §10.5 边界汇总 | complete | kind 5 类、最小长度由客户端限制（用户决策统一为 2）、无分页、演员 6 位、其他 1 位、空查询不请求、取消请求、空响应不写入 | 「联想选择页」 | A8、A16 | covered | 最小长度具体数值（2/4）被用户决策覆盖为统一 2；其余边界仍生效 |
| S27 文档 §10.6 静态证据索引 | complete | 逆向代码位置索引 | — | — | background | 实现参考，不派生产物要求 |
| S28 图1 高级检索（繁体完整版） | complete | AppBar「進階檢索」+「重置」；分区：基本（类型 chips、关键字、关键字符合、发行日期起/迄、最低/最高评分）、人物與廠商（演员可多选、片商/賣家、系列、導演、發行商）、類別（可多选）、條件（6 chips）、排序（相關度/發行日期）；底部通栏「搜尋」 | 「表单」全部小节 | A1、A2、A3、A6、A7、A11、A12、A13 | covered | 布局与默认态依据 |
| S29 图2 高级检索（简体已填写） | complete | 已选类型/演员/片商/系列/导演/发行商以蓝色文字回填；类别以带 × 的 chip 展示；条件与排序选中态 | 「表单·回填展示」「类别」 | A3、A8、A9、A10、A11 | covered | 已选值展示依据；该图缺失的行按用户确认的完整版（图1+文档）实现，不采纳其裁剪 |
| S30 图3 演员多选联想页 | complete | 搜索框 + × 清除 +「搜索」「完成」；「已选 N」与蓝色 chips；列表行头像/名称/别名/「N 部」；选中为实心勾选圆、未选为空圈 | 「联想选择页」 | A8、A16 | covered | UI 依据 |
| S31 图4 系列单选联想页 | complete | 同一搜索控件；列表行名称 +「N 部」；单选模式 | 「联想选择页」 | A9、A16 | covered | UI 依据 |
| S32 图5 检索结果页（2 个条件） | complete | AppBar「检索结果」+「修改」；「共 2 个条件」+「清除全部」；chips：有码（无删除图标）、关键字「喉奥 户外 ×」；3 列影片网格 | 「结果页」「结果页条件汇总」 | A17、A18、A20 | covered | 结果页布局与交互依据 |
| S33 图6 检索结果页（4 个条件） | complete | 「共 4 个条件」；chips：有码、发行「2020-01 ~ 不限 ×」、评分「3 ~ 不限 ×」、含磁链 ×；chip 换行布局 | 「结果页条件汇总·chip 文案」 | A17、A18 | covered | chip 文案（发行/评分范围）依据 |

## 用户决策

- 表单范围：按完整版实现（图1 + 参考文档），包含「关键字符合 / 发行日期起 / 发行日期迄 / 最低评分 / 最高评分」；图2 缺失这些行视为该版本裁剪，不采纳。
- 检索页入口图标：`Icons.tune`（tooltip「高级检索」）。
- 结果页（2026-12-02 补充，参考图5/图6）：顶部条件汇总区显示「共 N 个条件」与「清除全部」；影片类型 chip 不可删除；其余 chip 删除后实时重新搜索；除类型外的条件全部删除后返回高级检索表单页；「修改」与返回都回到表单，且表单与结果页的条件状态保持同步。
- 人物与厂商的二级搜索页（2026-12-02 补充）：演员/片商/系列/导演/发行商的最小字符统一改为至少 2 个（覆盖参考文档中「演员 2、其余 4」的限制）。
- 表单样式（2026-12-02 补充）：条件名称贴近左侧、条件值（含右箭头）贴近右侧行尾，左右两端对齐且底部对齐（含「可多选」等辅助说明）；分区之间的分隔线改细（细线样式，替换当前厚重的色块间隔）。
- 单值实体选择（2026-12-03 补充）：片商/系列/导演/发行商的二级联想页在出结果后，用户点击任一结果项即自动确认选择并返回高级检索页；点击当前已选项则清除并返回；结果条目右侧不显示选中框。演员多选行为不变（点「完成」返回，保留选中指示）。

## 目录结构

### 新建

- `lib/features/advanced_search/index.dart`：高级检索 feature 入口，导出表单页、结果页与联想选择页。
- `lib/features/advanced_search/models/advanced_search_query.dart`：高级检索查询模型（类型/匹配方式/排序枚举、实体项、标签分组、查询字段、`toQueryParameters()`/`fromQueryParameters()`、默认值与重置）。
- `lib/features/advanced_search/services/advanced_search_service.dart`：高级检索数据源接口与实现（`advanced_search` 检索、`suggestions` 联想、标签分组拉取），及无 API 客户端时的不可用兜底实现。
- `lib/features/advanced_search/screens/advanced_search_screen.dart`：高级检索表单页（分区表单、底部搜索、重置、各类选择器入口）。
- `lib/features/advanced_search/screens/advanced_search_picker_screen.dart`：演员/片商/系列/导演/发行商联想选择页（共用，多选/单选两种模式）。
- `lib/features/advanced_search/screens/advanced_search_results_screen.dart`：高级检索结果页（解析参数、分页影片网格、空/错误态）。
- `lib/features/advanced_search/widgets/advanced_search_form_widgets.dart`：表单分区容器、值行、分段按钮、日期/评分选择弹层等私有组件。
- `lib/features/advanced_search/widgets/advanced_search_tag_sheet.dart`：类别多选弹层（按标签分组展示、最多 6 个）。
- `lib/features/advanced_search/widgets/advanced_search_result_conditions.dart`：结果页顶部条件汇总区（计数、「清除全部」、类型 chip 与其他可删除 chips、chip 文案生成）。
- `test/features/advanced_search/advanced_search_query_test.dart`：参数构造与解析、默认值、重置。
- `test/features/advanced_search/advanced_search_service_test.dart`：检索/联想/标签请求路径与参数、响应解析。
- `test/features/advanced_search/advanced_search_screen_test.dart`：表单默认态、编辑、校验、重置、提交跳转与回填。
- `test/features/advanced_search/advanced_search_picker_screen_test.dart`：最小长度、请求与取消、演员上限、单选回填、空结果。
- `test/features/advanced_search/advanced_search_results_screen_test.dart`：参数解析、条件汇总与计数、删除 chip 实时重搜、类型不可删、删光返回表单并同步、分页、空/错误态。

### 修改

- `lib/core/network/endpoints.dart`：新增 `advancedSearch = '/api/v1/advanced_search'`、`advancedSearchSuggestions = '/api/v1/advanced_search/suggestions'`。
- `lib/router/routes.dart`：新增 `advancedSearch`、`advancedSearchResults`、`advancedSearchPicker` 路径常量与结果页定位方法。
- `lib/router/app_router.dart`：在 `/search` 下注册 `/search/advanced`（表单）、`/search/advanced/results`（结果）、`/search/advanced/picker`（联想选择）。
- `lib/features/search/screens/search_screen.dart`：AppBar 增加高级检索图标按钮入口。
- `lib/features/search/index.dart`：如路由需要，补充导出（不新增跨 feature 依赖）。
- `test/features/search/search_screen_test.dart`：新增入口按钮存在与跳转断言（或独立测试文件）。
- `test/core/router/app_router_requirements_test.dart`：新增高级检索相关路由可渲染断言。

### 明确不建

- 不新建独立底部 tab，不改动既有「关键词搜索」「磁链搜索」页面与结果页行为。
- 不引入本地持久化/历史记录/草稿恢复；表单状态仅随页面在返回栈中保留。
- 不做输入过程实时联想；联想仅在点「搜索」或键盘提交时请求。
- 不做路由级登录拦截，不新增 `_AuthGuard` 包装。
- 不引入 `.arb` 本地化，文案中文硬编码。

# 非目标

- 不实现「全部类型」选项（高级搜索类型只有 0–4，默认有码）。
- 不实现服务端未提供的分页/排序能力（联想接口无分页；结果只支持相关度/发行日期两种排序）。
- 不实现跨页去重、结果缓存、收藏、批量操作等扩展能力。
- 不修改既有搜索历史/热搜逻辑。
- 不在结果页提供条件二次编辑表单（条件修改通过删除 chip 实时生效，或返回表单页修改）。
- 不改造全局影片卡片样式：结果网格复用现有 `MovieGridView`/`MovieCard`，不实现参考图中的发行日期、「含磁链」、「可播放」、「昨日首种/新种」等卡片角标。

# 验收示例

- A1：检索页顶部输入框右侧显示高级检索图标按钮，点击后以 push 打开 `/search/advanced`，可返回检索页。
- A2：高级检索页默认状态为：有码选中；关键字为空；关键字符合=全部；发行日期起/迄、最低/最高评分、演员、片商/卖家、系列、导演、发行商均显示「不限」；6 个条件均未选；排序=相关度。
- A3：类型 5 个 chip（有码/无码/欧美/FC2/动漫）单选切换；演员/片商/系列/导演/发行商选中后以名称回填（演员名称以「、」连接），未选显示「不限」。
- A4：关键字按空格拆分，最多 5 个；超过 5 个时阻止提交并提示；请求 `q` 为空格连接的关键字。
- A5：关键字符合可在全部/任一之间切换，请求 `qm=all` 或 `qm=any`。
- A6：发行日期起/迄可用年月选择器设置与清除，表单展示所选年月；请求生成 `released_start`/`released_end`。
- A7：最低/最高评分可在不限与 0.0–5.0（步长 0.5）间选择与清除；请求值按 `formatScore` 输出（整数不带小数点）。
- A8：演员联想页在输入 ≥2 字符并点「搜索」后请求；支持多选且最多 6 位，超出提示；打开时带入已选，点「完成」回填表单。
- A9：片商/系列/导演/发行商联想页在输入 ≥2 字符并点「搜索」后请求；结果列表不显示右侧选中框；点击任一结果项即自动选中并返回高级检索表单（点击当前已选项则清除并返回）。
- A10：类别可从标签接口多选，最多 6 个；表单以带 × 的 chip 展示，未选时显示「点选类别，可多选」。
- A11：条件区 6 个 chip（可播放/含磁链/字幕/单体/含预览图/含预告片）可多选；选中项请求值为字符串 `"1"`，未选中不发送该键。
- A12：排序可在相关度/发行日期间切换，请求 `sort_by=relevance` 或 `sort_by=release`。
- A13：点击「重置」恢复默认表单状态（含清空关键字与全部已选）。
- A14：点击「搜索」按契约发起 `GET /api/v1/advanced_search`：必发 `type/qm/sort_by/page/limit`（`limit=48`、`page` 从 1 开始），可选参数仅在设置时发送，多值 ID 以英文逗号连接。
- A15：结果页以 3 列影片网格展示响应影片并支持加载更多分页；首次失败可重试，空结果显示空状态，返回可回到表单。
- A16：联想页未输入不发请求；低于最小长度提示且不请求；新搜索取消上一次未完成请求；空结果显示无结果提示；请求失败显示错误与重试。
- A17：结果页顶部显示「共 N 个条件」（N 为条件 chip 数，含影片类型）与「清除全部」；chips 按类型→关键字→发行日期→评分→演员/片商/系列/导演/发行商→类别→条件开关排列；影片类型 chip 无删除图标且不可删除。
- A18：点击任一非类型 chip 的删除图标后，立即按剩余条件重新请求第一页并刷新网格，页面不跳转。
- A19：逐个删除或点「清除全部」使除影片类型外的条件全部清除时，自动返回高级检索表单页，不再发起仅含类型的请求。
- A20：点「修改」或返回都回到高级检索表单页；结果页删除条件后返回，表单对应条件已同步移除。
- A21：高级检索表单的条件行中，条件名称（含「可多选」等辅助说明）贴近左侧、条件值（含右箭头）贴近右侧行尾；两端对齐且底部对齐。
- A22：高级检索表单各分区之间使用细分隔线（约 1px），不再使用厚重的色块间隔。

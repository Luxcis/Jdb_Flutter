# 目标

影片详情页「磁链下载」Tab 的磁链列表改用新接口 `GET /api/v2/movies/{movie_id}/magnets`（响应 `data` 为 `MagnetsEntity`，`magnets[]` 含 `name`/`hash`/`size`/`cnsub`/`hd`/`files_count`/`created_at`/`pikpak_url`/`type`/`url`），替换当前使用的 `/api/v1/movies/{id}/magnets`；`type` 为 `ed2k` 的条目在链接的标签（徽章）行第一位显示 `ED2K` 徽章。

# 范围

- 请求契约：详情磁链列表改为 `GET /api/v2/movies/{movie_id}/magnets`，无查询参数；BearerAuth 与 jdsignature 沿用全局拦截器注入；响应按 `data.magnets` 解析。加载失败仍展示「磁链加载失败」并可独立重试，空列表展示「暂无磁链」。
- 字段映射：`name` → 条目标题；`hash` → 磁链标识；`size`（整数，单位 MB）→ 现有 MB/GB 格式化文案（≥1024 换算 GB，整数不带小数、否则保留两位）；`hd` → 「高清」徽章；`cnsub` → 「字幕」徽章；`files_count` → 副标题文件数（0 显示为 0）；`created_at` → 日期；`type`/`url` 保存到条目供展示与复制使用；`pikpak_url` 不展示、不使用。
- 徽章：`type == ed2k` 的条目在徽章行首位显示 `ED2K` 徽章（青绿色，区别于蓝色「高清」与粉色「字幕」），其后才是「高清」「字幕」。
- 复制：点击条目复制完整链接并提示。优先复制接口返回的 `url`（原样复制，不重新编码）；`url` 缺失时按 hash 构造 `magnet:?xt=urn:btih:<hash>`。ed2k 条目必须复制 `ed2k://` 完整链接，不得按 hash 拼成磁力链接。提示文案：磁力条目「磁力链接已复制」，ed2k 条目「ED2K 链接已复制」；无障碍语义对应为「复制磁力链接/复制 ED2K 链接 <名称>」。
- 共享组件：`MagnetListTile`/`MagnetListDivider` 同时被磁链搜索结果页使用；搜索页数据不含 `type`/`url` 时保持原有行为（按 hash 构造磁链、无 `ED2K` 徽章、原提示文案），搜索页接口不变。
- 测试：更新详情页/服务/数据解析/条目组件相关测试，覆盖 V2 路径、字段映射、ed2k 徽章首位、ed2k 与磁力复制目标、搜索页回归。

## 目录结构

- 修改 `lib/features/movie_detail/services/movie_detail_service.dart`：`getMagnets` 请求 V2 路径。
- 修改 `lib/core/models/magnet.dart` 与生成文件 `lib/core/models/magnet.g.dart`：新增 `type`、`url` 字段与 `isEd2k` 判定。
- 修改 `lib/core/network/api_data.dart`：`normalizeMagnetJson` 映射 `type`、`url`。
- 修改 `lib/core/widgets/magnet_list_tile.dart`：复制目标优先 `url`、ed2k 徽章首位、按类型区分提示与语义文案。
- 修改测试：`test/api_integration_test.dart`、`test/core/network/api_data_test.dart`、`test/core/widgets/magnet_list_tile_test.dart`、`test/features/movie_detail/movie_detail_screen_test.dart`（路径与数据），必要时补充 `test/features/movie_detail/movie_detail_service_test.dart`。
- 新建 `docs/comet/changes/movie-magnets-v2/specs/movie-magnets/spec.md`：影片详情磁链列表完整目标规格。

## Source coverage

覆盖边界：用户消息中提供的 `GET /api/v2/movies/{movie_id}/magnets` OpenAPI 定义（路径/方法/参数/鉴权/成功响应 schema 与示例），以及用户提出的「替换影片详情磁链列表接口」「ed2k 条目首位添加 ED2K 标签」两项要求。不包含 OpenAPI 中的 `info`/`servers`/`components` 等与客户端实现无关的元数据，也不包含其他接口。

| Source item and location | Read status | Content to preserve | Spec location | Acceptance ID | Coverage status | Reason or replacement |
| --- | --- | --- | --- | --- | --- | --- |
| S1 用户消息 · OpenAPI `paths`：方法与路径 | complete | `GET /api/v2/movies/{movie_id}/magnets`，`movie_id` 为必填路径参数 | specs/movie-magnets/spec.md「请求契约」 | A1 | covered | 当前需求 |
| S2 用户消息 · OpenAPI `security`：BearerAuth + jdsignature | complete | 请求需 BearerAuth 与 jdsignature | 同上「请求契约·鉴权」 | A1 | covered | 当前需求（沿用现有拦截器） |
| S3 用户消息 · OpenAPI 200 响应：`data.magnets[]` 结构 | complete | 响应 `data` 为 `MagnetsEntity`；`magnets` 为对象数组 | 「请求契约·响应」 | A1、A2 | covered | 当前需求 |
| S4 用户消息 · OpenAPI 字段：`name`/`hash`/`size` | complete | `name` 名称；`hash` 标识；`size` 整数（示例 17418、9083、0 等，按 MB 展示规则） | 「字段映射」 | A2 | covered | 当前需求 |
| S5 用户消息 · OpenAPI 字段：`cnsub`/`hd`/`files_count`/`created_at` | complete | `cnsub` 字幕标记；`hd` 高清标记；`files_count` 文件数（示例含 0）；`created_at` 日期 | 「字段映射」「列表展示」 | A2 | covered | 当前需求 |
| S6 用户消息 · OpenAPI 字段：`type`（magnet/ed2k）与 `url` | complete | `type` 区分 `magnet` 与 `ed2k`；`url` 为完整链接（示例 magnet:?xt=urn:btih:… 与 ed2k://…） | 「字段映射」「徽章」「复制行为」 | A2、A3、A4 | covered | 当前需求 |
| S7 用户消息 · OpenAPI 示例：ed2k 的 hash 为 32 位 MD5 | complete | ed2k 条目的 hash 不是 btih，不能用于拼磁力链接；复制应使用 `url` | 「复制行为」 | A4 | covered | 当前需求 |
| S8 用户消息 · OpenAPI 字段：`pikpak_url` | complete | 响应中存在 `pikpak_url` | — | — | background | 本功能不展示、不使用 |
| S9 用户消息 · OpenAPI 响应信封 `success`/`action`/`message` 与示例 | complete | `success: 1` 等信封字段 | — | — | background | 现有统一响应处理已覆盖，无新增行为 |
| S10 用户消息 · OpenAPI `description`：获取影片的磁力链接列表 | complete | 接口用途描述 | 「概述」 | — | background | 描述性文字，不派生独立行为 |
| S11 用户要求：替换详情磁链列表接口 | complete | 影片详情「磁链下载」列表不再使用 `/api/v1/movies/{id}/magnets` | 「请求契约」 | A1 | covered | 当前需求 |
| S12 用户要求：ed2k 标签首位 `ED2K` | complete | ed2k 条目在标签（徽章）第一位显示 `ED2K` | 「徽章」 | A3 | covered | 当前需求 |

## 用户决策

- 复制目标（推断并纳入方案）：由于 ed2k 的 hash 为 MD5，无法按 btih 拼磁力链接，ed2k 条目改为复制接口返回的完整 `url`；磁力条目同样优先复制 `url`，缺失时回退按 hash 构造，保证搜索页等旧数据兼容。
- 徽章样式：`ED2K` 使用青绿色系徽章，与蓝色「高清」、粉色「字幕」区分。
- 提示与无障碍文案按链接类型区分：磁力条目沿用「磁力链接已复制」，ed2k 条目使用「ED2K 链接已复制」。

# 非目标

- 不改变磁链搜索页（`/search/magnet/results`）的接口、字段与展示行为；仅保证共享条目组件在无 `type`/`url` 数据时无回归。
- 不使用或展示 `pikpak_url`，不新增转存/下载动作。
- 不改变影片详情页其他 Tab（详情、短评、相关清单）的请求与交互。
- 不调整磁链列表的图标、标题排版、分隔线样式与主题，不引入本地化或新依赖。

# 验收示例

- 详情页「磁链下载」列表请求 `GET /api/v2/movies/{movie_id}/magnets`，不再请求 v1 路径；鉴权沿用现有方式；加载失败仍可独立重试。
- V2 字段映射正确：`name` 名称、`size`（整数 MB）格式化、`hd` 高清徽章、`cnsub` 字幕徽章、`files_count` 文件数（0 显示 0）、`created_at` 日期。
- `type` 为 `ed2k` 的条目在徽章行首位显示 `ED2K`，位于「高清」「字幕」之前。
- 点击 ed2k 条目复制完整 `ed2k://` `url` 并提示「ED2K 链接已复制」；点击磁力条目复制完整磁力链接并提示「磁力链接已复制」。
- 磁链搜索页在数据不含 `type`/`url` 时保持原行为：无 `ED2K` 徽章、按 hash 构造磁链、提示「磁力链接已复制」。

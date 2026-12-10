---
generated_from_state_version: 8
---

# 验证

## 当前结果

- 结果: **已归档**
- 验证情况: **已在实现会话中完成验收**
- 目标周期: 1
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-10T03:46:42.542Z
- 摘要: 逐条复核 A1–A6 均满足：验证码接口匿名可用并自动获取展示、点图刷新带代际保护、登录 body 携带 captcha_key/captcha 且空值前端拦截、InvalidCaptcha 与其它业务错误清空换图、网络错误保留图片、既有登录行为与布局不变量未变。独立复跑 analyze（0 告警）、format（447 文件 0 差异）、定向 45 用例与全量 1310 用例全部通过。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | A1：进入登录页自动请求 POST /api/v1/auth/captcha；成功后密码框下方展示验证码图片（base64 解码）与验证码输入框；请求失败时展示可点击重试的占位与失败提示。 | login_screen.dart initState:53 调用 _loadCaptcha；auth_session_service.dart:23 请求 Endpoints.authCaptcha；login_captcha_test「进入登录页自动获取验证码并展示图片与输入框」断言 requests 中 authCaptcha 1 次、存在「验证码」输入与 login-captcha-image 内的 Image；「验证码接口失败时展示可点击重试占位，点击后重新获取」断言失败时显示「获取失败\n点击重试」且点击后再次请求成功渲染图片。 |
| A2 | passed | brief.md | A2：点击验证码图片重新请求验证码接口，成功后替换为新图片与新 captcha_key；刷新中忽略旧响应，重复点击不产生并发错序。 | _loadCaptcha 使用 _captchaRequestId 代际，仅最新请求生效（login_screen.dart:80-103）；login_captcha_test「点击验证码图片刷新并使用新的 captcha_key 提交」断言两次 authCaptcha 请求后提交 captcha_key=key-2；刷新中 onTap 为 null 并有 CircularProgressIndicator 占位。 |
| A3 | passed | brief.md | A3：登录提交的 multipart 请求体包含 captcha_key（最近一次验证码响应的 key）与 captcha（输入文本 trim 后）；验证码为空时提示「请输入验证码」且不发起请求。 | auth_session_service.dart:40-46 FormData 含 captcha_key/captcha；login_screen.dart:117-127 空验证码提示「请输入验证码」且 return，未加载时提示并 return；login_screen_test 断言 fieldsMap 含 captcha_key=captcha-key-1、captcha=ab12（trim 后）；login_captcha_test「验证码为空时提示且不发起登录请求」断言提示存在且 sessions 请求为空。 |
| A4 | passed | brief.md | A4：服务端返回 success=0 且 action=InvalidCaptcha 时展示服务端提示（缺省「验证码错误，请重新输入」），清空验证码输入并自动刷新验证码图片；登录态与已保存凭据不被修改。 | _handleLoginFailure 在识别到服务端业务错误时 clear 验证码输入并 _loadCaptcha（login_screen.dart:186-194）；_loginErrorMessage 对 invalidCaptcha 缺 message 时返回「验证码错误，请重新输入」；login_captcha_test「InvalidCaptcha 时展示服务端提示、清空输入并自动换图」断言提示、输入清空、authCaptcha 2 次、auth.isLogged false，且再次提交使用 key-refreshed；「缺少服务端 message 时使用缺省文案」断言缺省文案。 |
| A5 | passed | brief.md | A5：既有登录行为不变：已保存用户名密码进入自动填充、成功登录后保存凭据并按 from 回跳或进入 /home、错误提示不影响已保存凭据、窄屏与大字号下表单可滚动且不被键盘遮挡。 | 既有行为代码未改动：_restoreCredentials 自动填充、登录成功保存凭据+following_tags+from 跳转、失败不保存凭据均在位；login_screen_test 9 用例（自动填充、异步不覆盖、安全存储失败、失败不覆盖凭据、保存失败不回滚、reason=expired 等）与 auth_form_scroll_test 窄屏大字键盘滚动用例、login_screen_following_tags_test 2 用例全部通过。 |
| A6 | passed | brief.md | A6：相关静态分析与格式检查通过（flutter analyze --no-pub 零告警、dart format 无差异），登录页/会话服务/错误处理/滚动布局/关注标签既有测试与新增验证码测试全部通过。 | 独立运行 flutter analyze --no-pub 零告警、dart format 447 文件 0 差异；定向 45 用例与全量 1310 用例全部通过，包含新增 login_captcha_test 12 项与既有登录相关用例。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 |
| --- | --- | --- |
| flutter analyze --no-pub | passed | 独立复跑：Analyzing login-captcha... No issues found! (ran in 3.0s)。 |
| dart format --output=none --set-exit-if-changed lib test | passed | 独立复跑：Formatted 447 files (0 changed) in 0.68 seconds，退出码 0。 |
| flutter test --no-pub test/features/auth test/features/home/lucky_movies_page_test.dart | passed | 独立复跑：00:02 +45: All tests passed!。 |
| flutter test --no-pub（全量） | passed | 独立复跑全量：00:35 +1310: All tests passed!，无失败或未运行项。 |
| 静态核对：验证码链路与登录页控件（只读） | passed | endpoints.dart:22 authCaptcha；auth_session_service.dart:22-27 fetchCaptcha（apiMap→CaptchaChallenge.fromJson）；login_screen.dart:80-103 _loadCaptcha 带请求代际丢弃旧响应，initState:53 自动调用；:355-380 密码框下方 Row（输入框+128x56 可点击图片，加载中 CircularProgressIndicator，未成功显示「获取失败\n点击重试」）；:117-127 空验证码与未加载均前端拦截；:186-234 服务端业务错误清空 captcha 并 _loadCaptcha，网络错误保留；captcha_challenge.dart 容忍 data URI 前缀并对空 key/空 image/非法 base64 返回 null。 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- flutter analyze --no-pub: passed — worktree 内运行：Analyzing login-captcha... No issues found! (ran in 3.0s)，退出码 0。
- dart format --output=none --set-exit-if-changed lib test: passed — Formatted 447 files (0 changed) in 0.81 seconds，退出码 0（未写盘）。
- flutter test --no-pub test/features/auth（定向）: passed — 00:01 +35: All tests passed!（新增 login_captcha_test 12 项 + 既有 login_screen/login_register_error/following_tags/auth_form_scroll）。
- flutter test --no-pub test/features/auth test/features/home/lucky_movies_page_test.dart（格式修正后复跑）: passed — 00:02 +45: All tests passed!。
- flutter test --no-pub（全量）: passed — 00:39 +1310: All tests passed!，无失败或未运行项。
- 真实接口探测（只读）: passed — curl POST /api/v1/auth/captcha 匿名返回 success=1 且 captcha_key/base64 GIF/expires_in；登录缺 captcha 返回 UpgradeRequired，错误 captcha 返回 action=InvalidCaptcha、message=验证码错误，请重新输入。
- 已知限制: 未做真机联调：验证码图片解码与展示仅通过 widget 测试的 1x1 GIF 与模型单测覆盖，未在真实设备上验证大图渲染效果。
- 已知限制: 服务端验证码占用规则未在文档中说明：实现依据实测「业务错误后旧 key 失效」采取错误即换图，未穷举所有服务端 action。

## 阻塞项

_无。_

## 风险与跳过的工作

- 未做真机联调：验证码图片仅以 1x1 GIF 在 widget 测试与模型单测覆盖，未在真实设备验证大尺寸 GIF 渲染与视觉比例。
- 服务端验证码占用规则未文档化：实现按实测「业务错误后旧 key 失效」对所有服务端业务错误统一换图，未穷举未知 action。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | pass | — | 逐条复核 A1–A6 均满足：验证码接口匿名可用并自动获取展示、点图刷新带代际保护、登录 body 携带 captcha_key/captcha 且空值前端拦截、InvalidCaptcha 与其它业务错误清空换图、网络错误保留图片、既有登录行为与布局不变量未变。独立复跑 analyze（0 告警）、format（447 文件 0 差异）、定向 45 用例与全量 1310 用例全部通过。 | 2026-12-10T03:46:42.542Z |



## 结论

逐条复核 A1–A6 均满足：验证码接口匿名可用并自动获取展示、点图刷新带代际保护、登录 body 携带 captcha_key/captcha 且空值前端拦截、InvalidCaptcha 与其它业务错误清空换图、网络错误保留图片、既有登录行为与布局不变量未变。独立复跑 analyze（0 告警）、format（447 文件 0 差异）、定向 45 用例与全量 1310 用例全部通过。

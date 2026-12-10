import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/device/login_device_info_service.dart';
import 'package:jade/core/network/api_exception.dart';
import 'package:jade/core/providers/auth_provider.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/storage/login_credential_store.dart';
import 'package:jade/core/models/follow_tag.dart';
import 'package:jade/core/providers/following_tags_provider.dart';
import 'package:jade/features/auth/models/captcha_challenge.dart';
import 'package:jade/features/auth/services/auth_session_service.dart';
import 'package:provider/provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.deviceParametersProvider,
    this.credentialStore,
  });

  final LoginDeviceParametersProvider? deviceParametersProvider;
  final LoginCredentialStore? credentialStore;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _captchaCtrl = TextEditingController();
  final _captchaFocus = FocusNode();
  late final LoginCredentialStore _credentialStore;
  var _usernameEdited = false;
  var _passwordEdited = false;
  var _loading = false;
  String? _error;

  /// 最近一次成功获取的验证码；为 null 表示未获取成功。
  CaptchaChallenge? _captcha;
  var _captchaLoading = false;

  /// 验证码请求代际：只接受最新一次请求的响应，避免并发刷新错序。
  var _captchaRequestId = 0;

  @override
  void initState() {
    super.initState();
    _credentialStore =
        widget.credentialStore ?? SecureLoginCredentialStore.createDefault();
    _restoreCredentials();
    _loadCaptcha();
  }

  Future<void> _restoreCredentials() async {
    try {
      final credentials = await _credentialStore.read();
      if (!mounted) return;

      final username = credentials.username;
      if (!_usernameEdited && username != null && username.isNotEmpty) {
        _emailCtrl.text = username;
      }

      final password = credentials.password;
      if (!_passwordEdited && password != null && password.isNotEmpty) {
        _passCtrl.text = password;
      }
    } catch (_) {
      // 安全存储异常不应阻止用户手动登录。
    }
  }

  /// 获取（或刷新）验证码；旧请求的响应会被丢弃。
  Future<void> _loadCaptcha() async {
    final service = AuthSessionService.resolve();
    if (service == null) return;
    final requestId = ++_captchaRequestId;
    setState(() => _captchaLoading = true);
    try {
      final captcha = await service.fetchCaptcha();
      if (!mounted || requestId != _captchaRequestId) return;
      setState(() {
        _captchaLoading = false;
        _captcha = captcha;
      });
    } catch (_) {
      if (!mounted || requestId != _captchaRequestId) return;
      setState(() {
        _captchaLoading = false;
        _captcha = null;
      });
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _captchaCtrl.dispose();
    _captchaFocus.dispose();
    super.dispose();
  }

  void _login() async {
    if (_loading) return;
    final service = AuthSessionService.resolve();
    if (service == null) return;
    final username = _emailCtrl.text.trim();
    final password = _passCtrl.text;
    final captchaText = _captchaCtrl.text.trim();
    if (captchaText.isEmpty) {
      _showError('请输入验证码');
      return;
    }
    final captcha = _captcha;
    if (captcha == null) {
      _showError('验证码尚未加载成功，请点击图片重试');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final deviceProvider =
          widget.deviceParametersProvider ??
          await LoginDeviceInfoService.createDefault();
      final deviceParameters = await deviceProvider.load();
      final data = await service.login(
        username: username,
        password: password,
        captchaKey: captcha.key,
        captcha: captchaText,
        deviceParameters: deviceParameters.toMap(),
      );
      final token = data['token'];
      final userValue = data['user'];
      if (token is! String || token.isEmpty || userValue is! Map) {
        _showError('登录响应缺少登录凭证，请稍后重试');
        return;
      }
      final Map<String, dynamic> user;
      try {
        user = Map<String, dynamic>.from(userValue);
      } catch (_) {
        _showError('登录响应缺少登录凭证，请稍后重试');
        return;
      }
      try {
        await _credentialStore.save(username: username, password: password);
      } catch (_) {
        // 缓存失败不回滚已成功的登录。
      }
      if (!mounted) return;
      await context.read<AuthProvider>().login(token: token, user: user);
      if (!mounted) return;
      try {
        final following = data['following_tags'];
        if (following is List) {
          final tags = following
              .map(
                (e) =>
                    FollowTagItem.fromJson(Map<String, dynamic>.from(e as Map)),
              )
              .toList(growable: false);
          await context.read<FollowingTagsProvider>().syncFromLogin(tags);
        }
      } catch (_) {
        // following_tags 解析失败视为空列表，不影响已成功的登录。
      }
      if (!mounted) return;
      final from = GoRouterState.of(context).uri.queryParameters['from'] ?? '';
      context.go(from.isNotEmpty ? Uri.decodeComponent(from) : '/home');
    } catch (error, stackTrace) {
      debugPrint('Login failed: $error\n$stackTrace');
      _handleLoginFailure(error);
    }
  }

  /// 登录失败处理：服务端业务错误会作废当前验证码并自动换图；
  /// 纯网络类错误保留当前验证码，避免断网时图片消失。
  void _handleLoginFailure(Object error) {
    final message = _loginErrorMessage(error);
    if (_serverError(error) != null) {
      _captchaCtrl.clear();
      _showError(message);
      _loadCaptcha();
      return;
    }
    _showError(message);
  }

  /// 提取服务端业务错误（action/message）。
  ///
  /// `ResponseInterceptor` 只把鉴权类 action 包装成 [ApiException]；其余
  /// `success=0` 在非 200 状态下以原始 [DioException] 交给调用方，这里统一
  /// 从响应体识别，保证服务端中文提示不被通用文案覆盖。
  ({String? action, String? message})? _serverError(Object error) {
    final apiError = userFacingApiException(error);
    if (apiError != null) {
      return (action: apiError.action, message: apiError.message);
    }
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['success'] != 1) {
        return (
          action: data['action'] is String ? data['action'] as String : null,
          message: data['message'] is String ? data['message'] as String : null,
        );
      }
    }
    return null;
  }

  /// 登录失败文案：优先服务端中文 message，网络类复用统一文案。
  String _loginErrorMessage(Object error) {
    final serverError = _serverError(error);
    if (serverError != null) {
      final message = serverError.message?.trim();
      if (message != null && message.isNotEmpty) return message;
      if (serverError.action == ApiErrorActions.invalidCaptcha) {
        return '验证码错误，请重新输入';
      }
      return '登录失败，请重试';
    }
    if (error is TypeError) {
      // 服务层对 success=1 但 data 缺失/非对象的响应会抛 TypeError，
      // 这里统一转为明确的凭证缺失提示。
      return '登录响应缺少登录凭证，请稍后重试';
    }
    if (error is DioException) {
      final message = userFacingErrorMessage(error);
      if (message == '网络连接失败，请检查网络') return message;
    }
    return '登录失败，请重试';
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final from = GoRouterState.of(context).uri.queryParameters['from'] ?? '';
    final hasFrom = from.isNotEmpty;
    final reason = GoRouterState.of(context).uri.queryParameters['reason'];
    final sessionExpired = reason == 'expired';

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.go(hasFrom ? from : '/home');
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('登录')),
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight > 48
                    ? constraints.maxHeight - 48
                    : 0,
              ),
              child: IntrinsicHeight(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (hasFrom)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          '请登录后继续',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    if (sessionExpired)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          '登录已过期，请重新登录',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    TextField(
                      controller: _emailCtrl,
                      onChanged: (_) => _usernameEdited = true,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: '邮箱',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      onChanged: (_) => _passwordEdited = true,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _captchaFocus.requestFocus(),
                      decoration: const InputDecoration(
                        labelText: '密码',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _captchaCtrl,
                            focusNode: _captchaFocus,
                            keyboardType: TextInputType.visiblePassword,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _login(),
                            decoration: const InputDecoration(
                              labelText: '验证码',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildCaptchaImage(context),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _loading ? null : _login,
                        child: _loading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('登录'),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () {
                        final to = hasFrom
                            ? '/register?from=$from'
                            : '/register';
                        context.push(to);
                      },
                      child: const Text('没有账号？立即注册'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 验证码图片区域：加载中显示占位，未获取成功显示「点击重试」；点击刷新。
  Widget _buildCaptchaImage(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final captcha = _captcha;
    Widget child;
    if (_captchaLoading) {
      child = const SizedBox(
        height: 18,
        width: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (captcha != null) {
      child = Image.memory(
        captcha.imageBytes,
        height: 52,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) =>
            _captchaPlaceholder(colorScheme, '点击重试'),
      );
    } else {
      child = _captchaPlaceholder(colorScheme, '获取失败\n点击重试');
    }
    return Semantics(
      button: true,
      label: '刷新验证码',
      child: SizedBox(
        key: const Key('login-captcha-image'),
        height: 56,
        width: 128,
        child: InkWell(
          onTap: _captchaLoading ? null : _loadCaptcha,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: colorScheme.outline),
              borderRadius: BorderRadius.circular(4),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _captchaPlaceholder(ColorScheme colorScheme, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: colorScheme.error),
      ),
    );
  }
}

import 'package:dio/dio.dart';

final class AuthRequestContext {
  const AuthRequestContext._();

  static const _tokenOverrideKey = 'jade.auth.tokenOverride';
  static const _suppressGlobalAuthErrorKey =
      'jade.auth.suppressGlobalAuthError';
  static const _sensitiveResponseBodyKey = 'jade.logging.sensitiveResponseBody';

  static Options candidateTokenOptions(String token) => Options(
    extra: {
      _tokenOverrideKey: token,
      _suppressGlobalAuthErrorKey: true,
      _sensitiveResponseBodyKey: true,
    },
  );

  /// 仅抑制全局鉴权错误处理，保留正常请求头与响应解析。
  ///
  /// 用于未登录时必然返回鉴权错误的匿名请求：错误仍交给调用方展示，
  /// 但不触发全局登出与登录页跳转。
  static Options suppressGlobalAuthErrorOptions() =>
      Options(extra: {_suppressGlobalAuthErrorKey: true});

  static String? tokenOverride(RequestOptions options) =>
      options.extra[_tokenOverrideKey] as String?;

  static bool suppressesGlobalAuthError(RequestOptions options) =>
      options.extra[_suppressGlobalAuthErrorKey] == true;

  static bool hasSensitiveResponseBody(RequestOptions options) =>
      options.extra[_sensitiveResponseBodyKey] == true;
}

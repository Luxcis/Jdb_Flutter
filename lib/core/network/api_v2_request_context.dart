import 'package:dio/dio.dart';

/// V2 签名相关请求上下文标记。
final class ApiV2RequestContext {
  const ApiV2RequestContext._();

  /// 设备注册请求标记：请求头使用 `X-JD-Key` + `apiSignV2`，不注入业务签名头。
  static const String registrationKey = 'jade.apiV2.deviceRegistration';

  /// 同一请求已因签名错误自动重试过一次的标记（文档约定键名）。
  static const String retryMarkerKey = 'apiV2Retried';

  static bool isDeviceRegistration(RequestOptions options) =>
      options.extra[registrationKey] == true;

  static bool isRetried(RequestOptions options) =>
      options.extra[retryMarkerKey] == true;

  static Options registrationOptions() {
    return Options(
      contentType: Headers.jsonContentType,
      extra: const {registrationKey: true},
    );
  }

  static Map<String, dynamic> markRetried(Map<String, dynamic> extra) => {
    ...extra,
    retryMarkerKey: true,
  };
}

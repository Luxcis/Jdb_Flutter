import 'package:dio/dio.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/network/api_exception.dart';
import 'package:jade/core/network/api_v2_request_context.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/device_registration_service.dart';
import 'package:jade/core/network/signature.dart';

/// V2 签名拦截器：按请求类型注入两套互不混用的签名头，并处理签名错误重试。
///
/// - 设备注册请求（[ApiV2RequestContext.isDeviceRegistration]）：使用
///   `X-JD-Key` + `apiSignV2`；
/// - 业务请求：使用 `X-JD-Device` + `HMAC-SHA256(device_secret)`；
/// - 全量使用 V2 签名头（不保留 V1 兼容）；
/// - `ClockSkew` 校正时钟偏移后重试一次；
/// - `DeviceExpired`/`InvalidSignature` 清除设备凭据、重新注册后重试一次。
class SignatureInterceptor extends Interceptor {
  SignatureInterceptor({
    required DeviceCredentialRepository credentialRepository,
    ApiV2Clock? clock,
    DeviceRegistrationService? registrationService,
    Dio? dio,
  }) : _credentialRepository = credentialRepository,
       _clock = clock ?? ApiV2Clock(),
       _registrationService = registrationService,
       _dio = dio;

  static const List<String> _v2HeaderNames = [
    'X-JD-Device',
    'X-JD-Key',
    'X-JD-Ts',
    'X-JD-Nonce',
    'X-JD-Sign',
  ];

  final DeviceCredentialRepository _credentialRepository;
  final ApiV2Clock _clock;
  final DeviceRegistrationService? _registrationService;
  final Dio? _dio;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _signAndContinue(options, handler);
  }

  void _signAndContinue(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    try {
      _prepareCommonHeaders(options);
      final credentials = ApiV2RequestContext.isDeviceRegistration(options)
          ? null
          : _credentialRepository.cachedCredentials;
      _applySignature(options, credentials);
      handler.next(options);
    } catch (error, stackTrace) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }

  void _prepareCommonHeaders(RequestOptions options) {
    options.headers['accept-language'] = 'zh-CN';
    options.headers['connection'] = 'keep-alive';
    _removeV2Headers(options);
  }

  /// 按请求上下文写入对应签名头；[credentials] 为 null 时（无凭据业务请求）
  /// 不注入业务签名，也不回退 V1。
  void _applySignature(RequestOptions options, DeviceCredentials? credentials) {
    final uri = options.uri;
    final timestamp = _clock.nowSeconds();
    final nonce = JdSignature.generateNonce();
    if (ApiV2RequestContext.isDeviceRegistration(options)) {
      options.headers.addAll(
        JdSignature.buildRegistrationHeaders(
          method: options.method,
          path: uri.path,
          query: uri.query,
          bodyHash: JdSignature.bodyHash(options.data),
          timestamp: timestamp,
          nonce: nonce,
        ),
      );
      return;
    }
    if (credentials != null && credentials.isComplete) {
      options.headers.addAll(
        JdSignature.buildBusinessHeaders(
          deviceId: credentials.deviceId,
          deviceSecret: credentials.deviceSecret,
          method: options.method,
          path: uri.path,
          query: uri.query,
          bodyHash: JdSignature.bodyHash(options.data),
          timestamp: timestamp,
          nonce: nonce,
        ),
      );
    }
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final action = _actionOf(response.data);
    if (!_canRetry(action, response.requestOptions)) {
      handler.next(response);
      return;
    }
    if (!_hasCredentials()) {
      handler.next(response);
      return;
    }
    await _retry(response.requestOptions, response.data, action!, handler);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final action = _actionOf(err.response?.data);
    final options = err.requestOptions;
    if (!_canRetry(action, options)) {
      handler.next(err);
      return;
    }
    if (!_hasCredentials()) {
      handler.next(err);
      return;
    }
    await _retryFromError(err, action!, handler);
  }

  bool _hasCredentials() {
    final existing = _credentialRepository.cachedCredentials;
    return existing != null && existing.isComplete;
  }

  bool _canRetry(String? action, RequestOptions options) {
    if (action == null) return false;
    if (ApiV2RequestContext.isDeviceRegistration(options)) return false;
    if (ApiV2RequestContext.isRetried(options)) return false;
    return action == ApiErrorActions.clockSkew ||
        action == ApiErrorActions.deviceExpired ||
        action == ApiErrorActions.invalidSignature;
  }

  Future<void> _retry(
    RequestOptions options,
    Object? responseData,
    String action,
    ResponseInterceptorHandler handler,
  ) async {
    try {
      final retryOptions = await _prepareRetryOptions(
        options,
        responseData,
        action,
      );
      final response = await _requireDio().fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } catch (error, stackTrace) {
      handler.reject(_asDioException(error, options, stackTrace), true);
    }
  }

  Future<void> _retryFromError(
    DioException err,
    String action,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      final retryOptions = await _prepareRetryOptions(
        err.requestOptions,
        err.response?.data,
        action,
      );
      final response = await _requireDio().fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } catch (error, stackTrace) {
      handler.next(_asDioException(error, err.requestOptions, stackTrace));
    }
  }

  Future<RequestOptions> _prepareRetryOptions(
    RequestOptions options,
    Object? responseData,
    String action,
  ) async {
    if (action == ApiErrorActions.clockSkew) {
      final serverTime = _parseServerTime(responseData);
      if (serverTime != null) {
        _clock.syncFromServerTime(serverTime);
      }
    } else if (action == ApiErrorActions.deviceExpired ||
        action == ApiErrorActions.invalidSignature) {
      final registration = _registrationService;
      final existing = _credentialRepository.cachedCredentials;
      if (existing != null && registration != null) {
        await registration.refreshDevice();
      }
    }
    final data = options.data;
    final clonedData = data is FormData && data.isFinalized
        ? data.clone()
        : data;
    final retryOptions = options.copyWith(
      data: clonedData,
      headers: _cleanSignatureHeaders(options.headers),
      extra: ApiV2RequestContext.markRetried(options.extra),
    );
    // 新请求头由本拦截器重新注入：避免沿用旧时间戳/nonce/签名或已失效的旧凭据。
    _prepareCommonHeaders(retryOptions);
    return retryOptions;
  }

  Dio _requireDio() {
    final dio = _dio;
    if (dio != null) return dio;
    throw StateError('SignatureInterceptor requires a Dio instance for retry');
  }

  static Map<String, dynamic> _cleanSignatureHeaders(
    Map<String, dynamic> headers,
  ) {
    final cleaned = <String, dynamic>{};
    headers.forEach((key, value) {
      final lower = key.toLowerCase();
      if (_v2HeaderNames.any((name) => name.toLowerCase() == lower)) return;
      cleaned[key] = value;
    });
    return cleaned;
  }

  static void _removeV2Headers(RequestOptions options) {
    options.headers.removeWhere(
      (key, _) =>
          _v2HeaderNames.any((name) => name.toLowerCase() == key.toLowerCase()),
    );
  }

  static String? _actionOf(Object? data) {
    if (data is! Map) return null;
    if (data['success'] == 1) return null;
    final action = data['action'];
    return action is String && action.isNotEmpty ? action : null;
  }

  static int? _parseServerTime(Object? data) {
    final map = apiMap(data);
    final value = map['server_time'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    final nested = map['data'];
    if (nested is Map) return _parseServerTime(nested);
    return null;
  }

  static DioException _asDioException(
    Object error,
    RequestOptions options,
    StackTrace stackTrace,
  ) {
    if (error is DioException) return error;
    return DioException(
      requestOptions: options,
      error: error,
      stackTrace: stackTrace,
      type: DioExceptionType.unknown,
    );
  }
}

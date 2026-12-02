// lib/core/network/api_client.dart
import 'package:dio/dio.dart';
import 'package:jade/core/network/auth_request_context.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/interceptors/auth_interceptor.dart';
import 'package:jade/core/network/interceptors/domain_switch_interceptor.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/interceptors/response_logging_interceptor.dart';
import 'package:jade/core/network/interceptors/signature_interceptor.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Token 提供者抽象（AuthProvider 实现）。
abstract class TokenProvider {
  String? get token;
}

class ApiClient {
  ApiClient._({
    required this.dio,
    required this.domainManager,
    TokenProvider? tokenProvider,
  }) : _tokenProvider = tokenProvider;

  late final Dio dio;
  final DomainManager domainManager;
  final TokenProvider? _tokenProvider;

  /// 当前是否携带可用 token；匿名请求据此决定是否抑制全局鉴权错误处理。
  bool get isAuthenticated => _tokenProvider?.token?.isNotEmpty ?? false;

  static ApiClient? _instance;
  static ApiClient get instance => _instance!;
  static ApiClient? get instanceOrNull => _instance;

  static Future<ApiClient> create({
    required SharedPreferences prefs,
    required TokenProvider tokenProvider,
    required void Function() onAuthError,
  }) async {
    final dm = await DomainManager.load(prefs);
    final dio = Dio(
      BaseOptions(
        baseUrl: dm.currentUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    dio.interceptors.addAll([
      SignatureInterceptor(),
      AuthInterceptor(tokenProvider),
      ResponseLoggingInterceptor(),
      ResponseInterceptor(onAuthError: onAuthError),
      DomainSwitchInterceptor(domainManager: dm, dio: dio),
    ]);
    final client = ApiClient._(
      dio: dio,
      domainManager: dm,
      tokenProvider: tokenProvider,
    );
    _instance = client;
    return client;
  }

  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool suppressGlobalAuthError = false,
  }) {
    return dio.get(
      path,
      queryParameters: queryParameters,
      options: suppressGlobalAuthError
          ? AuthRequestContext.suppressGlobalAuthErrorOptions()
          : null,
    );
  }

  Future<Response> getWithCandidateToken(
    String path, {
    required String token,
    Map<String, dynamic>? queryParameters,
  }) {
    return dio.get(
      path,
      queryParameters: queryParameters,
      options: AuthRequestContext.candidateTokenOptions(token),
    );
  }

  Future<Response> post(String path, {dynamic data}) {
    return dio.post(path, data: data);
  }

  /// Sends a PUT request through the configured Dio client.
  Future<Response> put(String path, {dynamic data}) {
    return dio.put(path, data: data);
  }

  /// Sends a DELETE request through the configured Dio client.
  Future<Response> delete(String path, {dynamic data}) {
    return dio.delete(path, data: data);
  }

  /// 手动切换 baseUrl（用于设置页线路切换）。
  void swapBaseUrl(String url) {
    dio.options.baseUrl = url;
  }

  /// 测试注入。
  void setAdapterForTest(HttpClientAdapter adapter) {
    dio.httpClientAdapter = adapter;
  }

  /// 测试用工厂：轻量 ApiClient（无单例、无拦截器链）。
  /// 调用方负责注入 [FakeAdapter] 和装配 [ResponseInterceptor]。
  factory ApiClient.forTest({
    required Dio dio,
    required DomainManager domainManager,
    TokenProvider? tokenProvider,
  }) = ApiClient._;
}

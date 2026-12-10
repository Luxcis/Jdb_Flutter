import 'package:dio/dio.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/features/auth/models/captcha_challenge.dart';

/// 认证会话数据服务：登录、注册、验证码取数统一入口（screen 不再直接触碰 ApiClient）。
class AuthSessionService {
  AuthSessionService(this._api);

  final ApiClient _api;

  /// ApiClient 未初始化时返回 null（页面据此保持原有静默降级行为）。
  static AuthSessionService? resolve() => switch (ApiClient.instanceOrNull) {
    final api? => AuthSessionService(api),
    null => null,
  };

  /// 获取动态图形验证码。
  ///
  /// 接口无请求体；响应缺字段或图片解码失败时返回 null，由页面展示可重试占位。
  Future<CaptchaChallenge?> fetchCaptcha() async {
    final resp = await _api.post(Endpoints.authCaptcha);
    final data = apiMap(resp.data);
    if (data.isEmpty) return null;
    return CaptchaChallenge.fromJson(data);
  }

  /// 使用官方 multipart 参数发起登录，返回接口 `data`
  /// 字段（token / user / following_tags）。
  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    required String captchaKey,
    required String captcha,
    required Map<String, dynamic> deviceParameters,
  }) async {
    final resp = await _api.post(
      Endpoints.sessions,
      data: FormData.fromMap({
        'username': username,
        'password': password,
        'captcha_key': captchaKey,
        'captcha': captcha,
        ...deviceParameters,
      }),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  /// 发起注册请求。请求体沿用既有契约字段（历史硬编码设备信息不变）。
  Future<void> register({
    required String email,
    required String password,
    required String deviceUuid,
  }) async {
    await _api.post(
      Endpoints.users,
      data: {
        'email': email,
        'username': email,
        'password': password,
        'device_uuid': deviceUuid,
        'device_name': 'Jade',
        'device_model': 'Flutter',
        'platform': 'android',
        'system_version': '14',
        'app_channel': 'google',
        'app_version': '1.9.29',
        'app_version_number': '35',
      },
    );
  }
}

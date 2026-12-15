import 'dart:async';

import 'package:dio/dio.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/network/api_exception.dart';
import 'package:jade/core/network/api_v2_request_context.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/signature.dart';

/// 设备注册服务：调用 `POST /api/v2/devices` 换取并持久化设备凭据。
///
/// 注册请求使用独立签名方式（`X-JD-Key` + `apiSignV2`），与业务请求的
/// `X-JD-Device` + HMAC-SHA256 严格区分。并发注册调用共享同一进行中请求。
final class DeviceRegistrationService {
  DeviceRegistrationService({
    required Dio dio,
    required DeviceCredentialRepository credentialRepository,
    required ApiV2Clock clock,
  }) : _dio = dio,
       _repository = credentialRepository,
       _clock = clock;

  /// 文档约定的设备注册请求体（紧凑 JSON，无多余空白）。
  static const String requestBody =
      '{"platform":"android","app_version":"official",'
      '"app_version_number":"1.9.44"}';

  final Dio _dio;
  final DeviceCredentialRepository _repository;
  final ApiV2Clock _clock;

  Future<DeviceCredentials>? _pending;

  /// 确保设备已注册：已有完整凭据直接返回，否则发起一次注册。
  ///
  /// 并发调用共享同一进行中请求，避免重复注册。
  Future<DeviceCredentials> ensureRegistered() {
    final pending = _pending;
    if (pending != null) return pending;
    return _track(_ensureRegisteredInternal());
  }

  Future<DeviceCredentials> _ensureRegisteredInternal() async {
    final existing = await _repository.read();
    if (existing != null && existing.isComplete) {
      return existing;
    }
    return _register();
  }

  /// 清除现有凭据并重新注册（用于 `DeviceExpired`/`InvalidSignature` 恢复）。
  ///
  /// 与其他进行中的注册共享同一请求，避免并发重复注册。
  Future<DeviceCredentials> refreshDevice() {
    final pending = _pending;
    if (pending != null) return pending;
    return _track(_refreshAndRegister());
  }

  Future<DeviceCredentials> _refreshAndRegister() async {
    await _repository.clear();
    return _register();
  }

  Future<DeviceCredentials> _track(Future<DeviceCredentials> future) {
    _pending = future;
    future.then((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_pending, future)) _pending = null;
    });
    return future;
  }

  Future<DeviceCredentials> _register() => _registerOnce(retried: false);

  Future<DeviceCredentials> _registerOnce({required bool retried}) async {
    try {
      final response = await _dio.post<dynamic>(
        Endpoints.devices,
        data: requestBody,
        options: ApiV2RequestContext.registrationOptions(),
      );
      final data = _unwrapData(response.data);
      final credentials = DeviceCredentials.tryParse(data);
      if (credentials == null) {
        throw const FormatException('设备注册响应缺少 device_id/device_secret');
      }
      final serverTime = _parseServerTime(data);
      if (serverTime != null) {
        _clock.syncFromServerTime(serverTime);
      }
      await _repository.save(credentials);
      return credentials;
    } on DioException catch (error) {
      if (!retried && _isClockSkew(error)) {
        final serverTime = _parseServerTime(_errorResponseData(error));
        if (serverTime != null) {
          _clock.syncFromServerTime(serverTime);
          return _registerOnce(retried: true);
        }
      }
      rethrow;
    }
  }

  Object? _unwrapData(Object? responseData) {
    if (responseData is Map && responseData.containsKey('success')) {
      if (responseData['success'] != 1) {
        throw ApiException.fromAction(
          (responseData['action'] as String?) ?? '',
          responseData['message'] as String?,
        );
      }
      return responseData['data'];
    }
    return responseData;
  }

  static Object? _errorResponseData(DioException error) {
    final data = error.response?.data;
    if (data is Map) return data;
    final inner = error.error;
    if (inner is ApiException) return null;
    return null;
  }

  static bool _isClockSkew(DioException error) {
    final data = _errorResponseData(error);
    if (data is Map) {
      return (data['action'] as String?) == ApiErrorActions.clockSkew;
    }
    return false;
  }

  static int? _parseServerTime(Object? data) {
    final map = apiMap(data);
    final value = map['server_time'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    final nested = map['data'];
    if (nested is Map && nested != map) {
      return _parseServerTime(nested);
    }
    return null;
  }
}

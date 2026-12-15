import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/storage/login_credential_store.dart';
import 'package:jade/core/storage/storage_keys.dart';

/// 设备注册得到的身份凭据（`device_id` 与 `device_secret` 成对使用）。
final class DeviceCredentials {
  const DeviceCredentials({required this.deviceId, required this.deviceSecret});

  final String deviceId;
  final String deviceSecret;

  bool get isComplete => deviceId.isNotEmpty && deviceSecret.isNotEmpty;

  /// 从设备注册响应 `data` 解析；缺少非空 `device_id` 或 `device_secret`
  /// 时返回 null。
  static DeviceCredentials? tryParse(Object? data) {
    final map = apiMap(data);
    final id = apiString(map['device_id'])?.trim();
    final secret = apiString(map['device_secret'])?.trim();
    if (id == null || id.isEmpty || secret == null || secret.isEmpty) {
      return null;
    }
    return DeviceCredentials(deviceId: id, deviceSecret: secret);
  }

  @override
  bool operator ==(Object other) =>
      other is DeviceCredentials &&
      other.deviceId == deviceId &&
      other.deviceSecret == deviceSecret;

  @override
  int get hashCode => Object.hash(deviceId, deviceSecret);
}

/// 设备凭据仓库：成对读写 `device_id` 与 `device_secret`。
abstract interface class DeviceCredentialRepository {
  /// 内存缓存中的完整凭据（未加载或任一缺失时为 null）。
  ///
  /// 请求拦截器使用同步缓存签名，避免每次请求等待平台通道。
  DeviceCredentials? get cachedCredentials;

  /// 读取完整凭据；任一缺失或为空时返回 null。
  Future<DeviceCredentials?> read();

  /// 成对保存凭据。
  Future<void> save(DeviceCredentials credentials);

  /// 成对清除凭据。
  Future<void> clear();
}

/// 基于 [SecureValueStore] 的设备凭据仓库：`device_secret` 经安全存储加密保存。
///
/// 读取结果带内存缓存，避免每次请求访问平台通道；任一键缺失视为未注册。
final class SecureDeviceCredentialRepository
    implements DeviceCredentialRepository {
  SecureDeviceCredentialRepository(this._storage);

  factory SecureDeviceCredentialRepository.createDefault() =>
      SecureDeviceCredentialRepository(
        FlutterSecureValueStore(const FlutterSecureStorage()),
      );

  final SecureValueStore _storage;

  DeviceCredentials? _cached;
  bool _loaded = false;

  @override
  DeviceCredentials? get cachedCredentials => _cached;

  @override
  Future<DeviceCredentials?> read() async {
    if (_loaded) return _cached;
    try {
      final values = await Future.wait([
        _storage.read(StorageKeys.deviceId),
        _storage.read(StorageKeys.deviceSecret),
      ]);
      final id = values[0]?.trim();
      final secret = values[1]?.trim();
      if (id == null || id.isEmpty || secret == null || secret.isEmpty) {
        _cached = null;
      } else {
        _cached = DeviceCredentials(deviceId: id, deviceSecret: secret);
      }
    } catch (error, stackTrace) {
      debugPrint('DeviceCredentialRepository read failed: $error\n$stackTrace');
      _cached = null;
    }
    _loaded = true;
    return _cached;
  }

  @override
  Future<void> save(DeviceCredentials credentials) async {
    if (!credentials.isComplete) {
      throw ArgumentError('设备凭据不完整，无法保存');
    }
    await _storage.write(StorageKeys.deviceId, credentials.deviceId);
    await _storage.write(StorageKeys.deviceSecret, credentials.deviceSecret);
    _cached = credentials;
    _loaded = true;
  }

  @override
  Future<void> clear() async {
    _cached = null;
    _loaded = true;
    try {
      await _storage.delete(StorageKeys.deviceId);
    } catch (error, stackTrace) {
      debugPrint(
        'DeviceCredentialRepository clear device_id failed: '
        '$error\n$stackTrace',
      );
    }
    try {
      await _storage.delete(StorageKeys.deviceSecret);
    } catch (error, stackTrace) {
      debugPrint(
        'DeviceCredentialRepository clear device_secret failed: '
        '$error\n$stackTrace',
      );
    }
  }
}

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// JavDB App API V2 请求签名。
///
/// 规范见 `docs/main/security/signature_v2/JDB_V2接口签名文档.md`：
/// - 设备注册：`apiSignV2`（两级加盐 SHA-256）+ `X-JD-Key`；
/// - 业务请求：`HMAC-SHA256(device_secret, canonical)` + `X-JD-Device`。
class JdSignature {
  const JdSignature._();

  /// 内置 Key ID（设备注册阶段使用）。
  static const String apiKeyId = 'zgderkluz0';

  /// 两级加盐 SHA-256 的 64 字节常量表（原始字节，非 hex 文本）。
  static final List<int> saltT1 = Uint8List.fromList(
    _hexToBytes(
      '5307070e02520e03530e530e0453020000'
      '5355550052000f05040200045353575306535000'
      '0e0300500703040e0e040404040502520706015407500e07045400',
    ),
  );

  static final List<int> saltT2 = Uint8List.fromList(
    _hexToBytes(
      '396d6d6468386469396439646e39686a6a393f3f6a386a656f6e686a6e39393d'
      '396c393a6a64696a3a6d696e64646e6e6e6e6f68386d6c6b3e6d3a646d6e3e6a',
    ),
  );

  static const String _nonceAlphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  static final Random _secureRandom = Random.secure();

  /// 空内容摘要：`SHA256("")`。
  static final String emptyBodyHash = sha256.convert(const []).toString();

  /// 字段分隔符固定为 LF，末尾不追加换行。
  static const String protocolPrefix = 'JD2';

  /// 复现 `libsecurity.so` 的 `apiSignV2(message)`：两级加盐 SHA-256。
  static String apiSignV2(String message) {
    final h1 = sha256.convert([...saltT1, ...utf8.encode(message)]).bytes;
    final h2 = sha256.convert([...saltT2, ...h1]).bytes;
    return _hex(h2);
  }

  /// 业务请求签名：`HMAC-SHA256(UTF8(device_secret), UTF8(canonical))`。
  static String hmacSign(String deviceSecret, String canonical) {
    final hmac = Hmac(sha256, utf8.encode(deviceSecret));
    return hmac.convert(utf8.encode(canonical)).toString();
  }

  /// 生成 24 位 `[A-Za-z0-9]` 安全随机 nonce。
  static String generateNonce({int length = 24, Random? random}) {
    final source = random ?? _secureRandom;
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_nonceAlphabet[source.nextInt(_nonceAlphabet.length)]);
    }
    return buffer.toString();
  }

  /// 计算 [body] 的 BODY_HASH：
  /// - 为空：`SHA256("")`；
  /// - `FormData`：固定 `"UNSIGNED"`；
  /// - 字节体：原始字节 `SHA256`；
  /// - 字符串：UTF-8 字节 `SHA256`；
  /// - 其他（JSON 对象/列表等按 Dio 实际编码规则）：`jsonEncode` 后 UTF-8 `SHA256`。
  static String bodyHash(dynamic body) {
    if (body == null) return emptyBodyHash;
    if (body is FormData) return 'UNSIGNED';
    if (body is List<int>) {
      return sha256.convert(body).toString();
    }
    if (body is Uint8List) {
      return sha256.convert(body).toString();
    }
    if (body is String) {
      return sha256.convert(utf8.encode(body)).toString();
    }
    try {
      return sha256.convert(utf8.encode(jsonEncode(body))).toString();
    } catch (_) {
      return sha256.convert(utf8.encode(body.toString())).toString();
    }
  }

  /// 生成 8 段规范化字符串：`JD2\nMETHOD\nPATH\nQUERY\nBODY_HASH\nTS\nNONCE\nDEVICE_OR_KEY`。
  ///
  /// [path] 传入实际请求 URI 的 path；[query] 传入 `?` 之后的原始查询串
  /// （无前导 `?`，无参数时为空串）；[deviceOrKey] 业务请求为 `device_id`，
  /// 设备注册为 [apiKeyId]。
  static String canonical({
    required String method,
    required String path,
    required String query,
    required String bodyHash,
    required int timestamp,
    required String nonce,
    required String deviceOrKey,
  }) {
    return [
      protocolPrefix,
      method.toUpperCase(),
      path,
      query,
      bodyHash,
      timestamp.toString(),
      nonce,
      deviceOrKey,
    ].join('\n');
  }

  /// 设备注册请求头：签名使用 [apiSignV2] 与 [apiKeyId]，携带 `X-JD-Key`。
  ///
  /// [path] 默认 `/api/v2/devices`，[query] 默认空串。返回值包含完整
  /// `X-JD-*` 头，调用方需另行设置 `Content-Type: application/json`。
  static Map<String, String> buildRegistrationHeaders({
    required String method,
    required String path,
    required String query,
    required String bodyHash,
    required int timestamp,
    required String nonce,
    String keyId = apiKeyId,
  }) {
    final canonicalString = canonical(
      method: method,
      path: path,
      query: query,
      bodyHash: bodyHash,
      timestamp: timestamp,
      nonce: nonce,
      deviceOrKey: keyId,
    );
    return {
      'X-JD-Key': keyId,
      'X-JD-Ts': timestamp.toString(),
      'X-JD-Nonce': nonce,
      'X-JD-Sign': apiSignV2(canonicalString),
    };
  }

  /// 业务请求 V2 签名头：HMAC-SHA256 密钥为 `device_secret`，携带 `X-JD-Device`。
  static Map<String, String> buildBusinessHeaders({
    required String deviceId,
    required String deviceSecret,
    required String method,
    required String path,
    required String query,
    required String bodyHash,
    required int timestamp,
    required String nonce,
  }) {
    final canonicalString = canonical(
      method: method,
      path: path,
      query: query,
      bodyHash: bodyHash,
      timestamp: timestamp,
      nonce: nonce,
      deviceOrKey: deviceId,
    );
    return {
      'X-JD-Device': deviceId,
      'X-JD-Ts': timestamp.toString(),
      'X-JD-Nonce': nonce,
      'X-JD-Sign': hmacSign(deviceSecret, canonicalString),
    };
  }

  static List<int> _hexToBytes(String hex) {
    final result = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

/// V2 签名时钟偏移：`ts = 本机当前秒 + offsetSeconds`。
///
/// `ClockSkew` 时按服务端 `data.server_time` 更新偏移；偏移按进程内共享，
/// 使同一轮启动与业务请求使用同一时间基准。
class ApiV2Clock {
  ApiV2Clock({DateTime Function()? now, this.offsetSeconds = 0})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// 当前时钟偏移（秒）。
  int offsetSeconds;

  /// 本机当前 Unix 秒。
  int localSeconds() => _now().millisecondsSinceEpoch ~/ 1000;

  /// 实际用于签名的 Unix 秒（本机秒 + 偏移）。
  int nowSeconds() => localSeconds() + offsetSeconds;

  /// 依据服务端秒级时间更新偏移：`offset = server_time - 本机当前秒`。
  void syncFromServerTime(int serverTimeSeconds) {
    offsetSeconds = serverTimeSeconds - localSeconds();
  }
}

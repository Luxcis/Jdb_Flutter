import 'dart:convert';
import 'dart:typed_data';

import 'package:jade/core/network/api_data.dart';

/// 动态图形验证码响应，对应 `POST /api/v1/auth/captcha` 的 `data`。
///
/// 服务端 `image` 为 base64 字符串（当前为 GIF），这里解码为字节供
/// [Image.memory] 渲染；`captcha_key` 与 `image` 任一缺失或解码失败都视为
/// 无效 challenge，由调用方按「获取失败」处理。
class CaptchaChallenge {
  const CaptchaChallenge({
    required this.type,
    required this.key,
    required this.imageBytes,
    required this.expiresIn,
  });

  /// 验证码类型，当前仅 `image`。
  final String type;

  /// 服务端下发的验证码 key，登录时作为 `captcha_key` 提交。
  final String key;

  /// 已解码的图片字节。
  final Uint8List imageBytes;

  /// 有效时间（秒）；仅作数据保留，不驱动本地倒计时。
  final int expiresIn;

  /// 解析验证码响应；字段缺失或 base64 无法解码时返回 `null`。
  static CaptchaChallenge? fromJson(Map<String, dynamic> json) {
    final key = apiString(json['captcha_key'])?.trim() ?? '';
    final type = apiString(json['captcha_type'])?.trim() ?? '';
    final image = apiString(json['image'])?.trim() ?? '';
    if (key.isEmpty || image.isEmpty) return null;
    final bytes = _decodeImage(image);
    if (bytes == null || bytes.isEmpty) return null;
    return CaptchaChallenge(
      type: type.isEmpty ? 'image' : type,
      key: key,
      imageBytes: bytes,
      expiresIn: apiInt(json['expires_in'], 0),
    );
  }

  /// 解码 base64，兼容可选的 `data:image/...;base64,` 前缀。
  static Uint8List? _decodeImage(String value) {
    final separator = value.indexOf('base64,');
    final payload = separator >= 0 ? value.substring(separator + 7) : value;
    try {
      return base64Decode(payload.trim());
    } on FormatException {
      return null;
    }
  }
}

import 'package:flutter/services.dart';

/// PikPak 调起结果。
enum PikPakOpenResult {
  /// 已成功把链接交给 PikPak。
  opened,

  /// 设备未安装 PikPak。
  notInstalled,

  /// 已安装但系统 Intent 调起失败。
  failed,
}

/// 把链接交给 PikPak 的能力抽象，便于测试替换。
abstract interface class PikPakLinkOpener {
  Future<PikPakOpenResult> open(String link);
}

/// 默认实现：通过平台通道把链接交给 Android 原生，以系统 Intent 调起 PikPak。
class MethodChannelPikPakLinkOpener implements PikPakLinkOpener {
  const MethodChannelPikPakLinkOpener();

  static const MethodChannel _channel = MethodChannel(
    'io.github.luxcis.jade/pikpak',
  );

  @override
  Future<PikPakOpenResult> open(String link) async {
    try {
      final result = await _channel.invokeMethod<String>('openLink', {
        'link': link,
      });
      return switch (result) {
        'opened' => PikPakOpenResult.opened,
        'not_installed' => PikPakOpenResult.notInstalled,
        _ => PikPakOpenResult.failed,
      };
    } on PlatformException {
      return PikPakOpenResult.failed;
    } on MissingPluginException {
      return PikPakOpenResult.failed;
    }
  }
}

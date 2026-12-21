import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/services/pikpak_link_opener.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('io.github.luxcis.jade/pikpak');

  void mockChannel(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handler);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  }

  test('通过平台通道传递完整链接并映射 opened 结果', () async {
    MethodCall? received;
    mockChannel((call) async {
      received = call;
      return 'opened';
    });

    const opener = MethodChannelPikPakLinkOpener();
    final result = await opener.open('magnet:?xt=urn:btih:abc');

    expect(result, PikPakOpenResult.opened);
    expect(received?.method, 'openLink');
    expect(received?.arguments, {'link': 'magnet:?xt=urn:btih:abc'});
  });

  test('映射 not_installed 结果', () async {
    mockChannel((_) async => 'not_installed');

    expect(
      await const MethodChannelPikPakLinkOpener().open('ed2k://|file|a|1|b|/'),
      PikPakOpenResult.notInstalled,
    );
  });

  test('未知返回值、平台异常与缺失插件均映射为 failed', () async {
    mockChannel((_) async => 'unknown');
    expect(
      await const MethodChannelPikPakLinkOpener().open('magnet:?xt=urn:btih:a'),
      PikPakOpenResult.failed,
    );

    mockChannel((_) async {
      throw PlatformException(code: 'error');
    });
    expect(
      await const MethodChannelPikPakLinkOpener().open('magnet:?xt=urn:btih:a'),
      PikPakOpenResult.failed,
    );
  });
}

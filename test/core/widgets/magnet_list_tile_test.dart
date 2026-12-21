import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/models/magnet.dart';
import 'package:jade/core/services/pikpak_link_opener.dart';
import 'package:jade/core/widgets/magnet_list_tile.dart';

class _FakePikPakLinkOpener implements PikPakLinkOpener {
  _FakePikPakLinkOpener(this.result);

  final PikPakOpenResult result;
  final openedLinks = <String>[];

  @override
  Future<PikPakOpenResult> open(String link) async {
    openedLinks.add(link);
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> tapAndChoose(
    WidgetTester tester, {
    required String tileText,
    required Key actionKey,
  }) async {
    await tester.tap(find.text(tileText));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('使用 PikPak 打开'), findsOneWidget);
    await tester.tap(find.byKey(actionKey));
    await tester.pumpAndSettle();
  }

  testWidgets('点击条目弹出操作面板，选择复制保持原逻辑与提示', (tester) async {
    MethodCall? clipboardCall;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') clipboardCall = call;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: Magnet(
              hash: 'hash-1',
              title: '桥本香菜.torrent',
              size: '1 MB',
              filesCount: 3,
              publishDate: '2026-08-03',
              isHighDefinition: true,
              hasSubtitle: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('桥本香菜.torrent'), findsOneWidget);
    expect(find.text('3 个文件 / 1 MB'), findsOneWidget);
    expect(find.text('2026-08-03'), findsOneWidget);
    expect(find.text('高清'), findsOneWidget);
    expect(find.text('字幕'), findsOneWidget);
    expect(find.text('ED2K'), findsNothing);
    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);

    await tester.tap(find.byType(MagnetListTile));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('使用 PikPak 打开'), findsOneWidget);
    expect(clipboardCall, isNull);

    await tester.tap(find.byKey(const Key('magnet-action-copy')));
    await tester.pumpAndSettle();

    expect(clipboardCall?.arguments, {'text': 'magnet:?xt=urn:btih:hash-1'});
    expect(find.text('磁力链接已复制'), findsOneWidget);
    expect(find.text('使用 PikPak 打开'), findsNothing);
  });

  testWidgets('完整磁链原样复制且共享分隔线保持详情尺寸', (tester) async {
    MethodCall? clipboardCall;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') clipboardCall = call;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MagnetListTile(
                magnet: Magnet(
                  hash: 'magnet:?xt=urn:btih:complete-hash',
                  title: '完整磁链',
                ),
              ),
              MagnetListDivider(),
            ],
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: '完整磁链',
      actionKey: const Key('magnet-action-copy'),
    );

    expect(clipboardCall?.arguments, {
      'text': 'magnet:?xt=urn:btih:complete-hash',
    });
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.height, 1);
    expect(divider.indent, 16);
    expect(divider.endIndent, 16);
  });

  testWidgets('ed2k 徽章位于高清/字幕之前并复制完整 ed2k 链接', (tester) async {
    MethodCall? clipboardCall;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') clipboardCall = call;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    const ed2kUrl =
        'ed2k://|file|kv-286-fhd-02.mp4%20LTX|9524628524|'
        '3BEB4B3B00080068E5DB179D19DB53EA|/';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: Magnet(
              hash: '3beb4b3b00080068e5db179d19db53ea',
              title: 'kv-286-fhd-02.mp4 LTX',
              size: '8.87 GB',
              type: 'ed2k',
              url: ed2kUrl,
              isHighDefinition: true,
              hasSubtitle: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('ED2K'), findsOneWidget);
    expect(find.text('高清'), findsOneWidget);
    expect(find.text('字幕'), findsOneWidget);
    final ed2kX = tester.getTopLeft(find.text('ED2K')).dx;
    final hdX = tester.getTopLeft(find.text('高清')).dx;
    final subtitleX = tester.getTopLeft(find.text('字幕')).dx;
    expect(ed2kX, lessThan(hdX));
    expect(hdX, lessThan(subtitleX));
    final semantics = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .firstWhere(
          (widget) =>
              widget.properties.label?.startsWith('ED2K 链接操作 ') ?? false,
        );
    expect(semantics.properties.label, 'ED2K 链接操作 kv-286-fhd-02.mp4 LTX');

    await tapAndChoose(
      tester,
      tileText: 'kv-286-fhd-02.mp4 LTX',
      actionKey: const Key('magnet-action-copy'),
    );

    expect(clipboardCall?.arguments, {'text': ed2kUrl});
    expect(find.text('ED2K 链接已复制'), findsOneWidget);
  });

  testWidgets('磁力条目优先复制接口返回的完整 url', (tester) async {
    MethodCall? clipboardCall;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') clipboardCall = call;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: Magnet(
              hash: 'hash-1',
              title: '磁力条目',
              type: 'magnet',
              url: 'magnet:?xt=urn:btih:url-hash&dn=example',
            ),
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: '磁力条目',
      actionKey: const Key('magnet-action-copy'),
    );

    expect(clipboardCall?.arguments, {
      'text': 'magnet:?xt=urn:btih:url-hash&dn=example',
    });
    expect(find.text('磁力链接已复制'), findsOneWidget);
  });

  testWidgets('使用 PikPak 打开成功时传递完整链接且不提示', (tester) async {
    final opener = _FakePikPakLinkOpener(PikPakOpenResult.opened);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: const Magnet(
              hash: 'hash-1',
              title: '磁力条目',
              type: 'magnet',
              url: 'magnet:?xt=urn:btih:url-hash&dn=example',
            ),
            pikPakLinkOpener: opener,
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: '磁力条目',
      actionKey: const Key('magnet-action-pikpak'),
    );

    expect(opener.openedLinks, ['magnet:?xt=urn:btih:url-hash&dn=example']);
    expect(find.text('未安装 PikPak'), findsNothing);
    expect(find.text('无法打开 PikPak'), findsNothing);
  });

  testWidgets('ed2k 条目使用 PikPak 打开时传递完整 ed2k 链接', (tester) async {
    const ed2kUrl =
        'ed2k://|file|kv-286-fhd-02.mp4%20LTX|9524628524|'
        '3BEB4B3B00080068E5DB179D19DB53EA|/';
    final opener = _FakePikPakLinkOpener(PikPakOpenResult.opened);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: const Magnet(
              hash: '3beb4b3b00080068e5db179d19db53ea',
              title: 'ed2k 条目',
              type: 'ed2k',
              url: ed2kUrl,
            ),
            pikPakLinkOpener: opener,
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: 'ed2k 条目',
      actionKey: const Key('magnet-action-pikpak'),
    );

    expect(opener.openedLinks, [ed2kUrl]);
  });

  testWidgets('未安装 PikPak 提示未安装，调起失败提示无法打开', (tester) async {
    final missingOpener = _FakePikPakLinkOpener(PikPakOpenResult.notInstalled);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: const Magnet(hash: 'hash-1', title: '未安装条目'),
            pikPakLinkOpener: missingOpener,
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: '未安装条目',
      actionKey: const Key('magnet-action-pikpak'),
    );
    expect(missingOpener.openedLinks, ['magnet:?xt=urn:btih:hash-1']);
    expect(find.text('未安装 PikPak'), findsOneWidget);

    final failedOpener = _FakePikPakLinkOpener(PikPakOpenResult.failed);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: const Magnet(hash: 'hash-2', title: '失败条目'),
            pikPakLinkOpener: failedOpener,
          ),
        ),
      ),
    );

    await tapAndChoose(
      tester,
      tileText: '失败条目',
      actionKey: const Key('magnet-action-pikpak'),
    );
    expect(find.text('无法打开 PikPak'), findsOneWidget);
  });

  testWidgets('点击遮罩关闭操作面板不执行复制或打开', (tester) async {
    final opener = _FakePikPakLinkOpener(PikPakOpenResult.opened);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MagnetListTile(
            magnet: const Magnet(hash: 'hash-1', title: '关闭面板'),
            pikPakLinkOpener: opener,
          ),
        ),
      ),
    );

    await tester.tap(find.text('关闭面板'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('复制'), findsNothing);
    expect(opener.openedLinks, isEmpty);
  });
}

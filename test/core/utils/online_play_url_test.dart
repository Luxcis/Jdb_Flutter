import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/utils/online_play_url.dart';

void main() {
  group('isValidOnlinePlayBaseUrl', () {
    test('http/https 绝对地址有效', () {
      expect(isValidOnlinePlayBaseUrl('https://example.com'), isTrue);
      expect(isValidOnlinePlayBaseUrl('http://example.com:8080/app'), isTrue);
    });

    test('两侧空白与末尾斜杠被忽略', () {
      expect(isValidOnlinePlayBaseUrl('  https://example.com/  '), isTrue);
    });

    test('包含占位符或花括号时无效', () {
      expect(
        isValidOnlinePlayBaseUrl('https://example.com/v/{number}'),
        isFalse,
      );
      expect(isValidOnlinePlayBaseUrl('https://example.com/{x}'), isFalse);
    });

    test('非 http(s) 协议或缺少 host 时无效', () {
      expect(isValidOnlinePlayBaseUrl('ftp://example.com'), isFalse);
      expect(isValidOnlinePlayBaseUrl('/player/abc'), isFalse);
      expect(isValidOnlinePlayBaseUrl('https:///app'), isFalse);
    });

    test('空串无效', () {
      expect(isValidOnlinePlayBaseUrl(''), isFalse);
      expect(isValidOnlinePlayBaseUrl('   '), isFalse);
    });
  });

  group('normalizeOnlinePlayBaseUrl', () {
    test('去除两侧空白与末尾斜杠', () {
      expect(
        normalizeOnlinePlayBaseUrl('  https://example.com/app///  '),
        'https://example.com/app',
      );
    });
  });

  group('resolveOnlinePlayUrl', () {
    test('基地址拼接 /player/{小写番号}', () {
      expect(
        resolveOnlinePlayUrl('https://example.com', '  IPX-538  ').toString(),
        'https://example.com/player/ipx-538',
      );
    });

    test('基地址带路径前缀与末尾斜杠', () {
      expect(
        resolveOnlinePlayUrl(
          '  https://example.com/app/  ',
          'SSIS-001',
        ).toString(),
        'https://example.com/app/player/ssis-001',
      );
    });
  });
}

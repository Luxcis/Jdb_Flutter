import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/utils/online_play_url.dart';

void main() {
  group('isValidOnlinePlayTemplate', () {
    test('包含占位符的 http/https 绝对地址有效', () {
      expect(
        isValidOnlinePlayTemplate('https://example.com/v/{number}'),
        isTrue,
      );
      expect(
        isValidOnlinePlayTemplate('http://example.com/{number}?x=1'),
        isTrue,
      );
    });

    test('两侧空白被忽略', () {
      expect(
        isValidOnlinePlayTemplate('  https://example.com/v/{number}  '),
        isTrue,
      );
    });

    test('缺少占位符时无效', () {
      expect(isValidOnlinePlayTemplate('https://example.com/v/'), isFalse);
    });

    test('非 http(s) 协议或缺少 host 时无效', () {
      expect(isValidOnlinePlayTemplate('ftp://example.com/{number}'), isFalse);
      expect(isValidOnlinePlayTemplate('{number}'), isFalse);
      expect(isValidOnlinePlayTemplate('https:///{number}'), isFalse);
    });

    test('空串无效', () {
      expect(isValidOnlinePlayTemplate(''), isFalse);
      expect(isValidOnlinePlayTemplate('   '), isFalse);
    });
  });

  group('resolveOnlinePlayUrl', () {
    test('番号 trim 并转小写后代入占位符', () {
      expect(
        resolveOnlinePlayUrl(
          'https://example.com/v/{number}',
          '  IPX-538  ',
        ).toString(),
        'https://example.com/v/ipx-538',
      );
    });

    test('模板中的多个占位符都会被替换', () {
      expect(
        resolveOnlinePlayUrl(
          'https://example.com/{number}/play/{number}',
          'SSIS-001',
        ).toString(),
        'https://example.com/ssis-001/play/ssis-001',
      );
    });

    test('模板两侧空白被去除', () {
      expect(
        resolveOnlinePlayUrl(
          '  https://example.com/v/{number}  ',
          'ABC-1',
        ).toString(),
        'https://example.com/v/abc-1',
      );
    });
  });
}

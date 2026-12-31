import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/widgets/rating_badge.dart';

Future<void> pumpBadge(WidgetTester tester, int rank) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(child: RatingBadge(rank: rank)),
      ),
    ),
  );
}

void main() {
  testWidgets('按名次选择盾形资源：前三名金银铜、其余灰色', (tester) async {
    for (final entry in const {
      1: 'assets/images/ranking_1.png',
      2: 'assets/images/ranking_2.png',
      3: 'assets/images/ranking_3.png',
      4: 'assets/images/ranking_4.png',
      12: 'assets/images/ranking_4.png',
    }.entries) {
      await pumpBadge(tester, entry.key);
      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(RatingBadge),
          matching: find.byType(Image),
        ),
      );
      final provider = image.image as AssetImage;
      expect(provider.assetName, entry.value, reason: '第 ${entry.key} 名');
    }
  });

  testWidgets('读屏朗读“第 N 名”且不重复朗读数字', (tester) async {
    final semantics = tester.ensureSemantics();

    await pumpBadge(tester, 1);

    expect(find.bySemanticsLabel('第 1 名'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^1\$')), findsNothing);

    final node = tester.getSemantics(find.byType(RatingBadge));
    expect(node.label, '第 1 名');

    semantics.dispose();
  });

  testWidgets('十名以后仍朗读完整名次', (tester) async {
    final semantics = tester.ensureSemantics();

    await pumpBadge(tester, 12);

    expect(find.bySemanticsLabel('第 12 名'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('三位数名次单行完整显示且不超出徽章边界', (tester) async {
    for (final rank in const [100, 101, 250]) {
      await pumpBadge(tester, rank);

      final label = find.text('$rank');
      final text = tester.widget<Text>(label);
      final badgeRect = tester.getRect(find.byType(RatingBadge));
      final textRect = tester.getRect(label);

      expect(text.maxLines, 1, reason: '第 $rank 名');
      expect(text.softWrap, isFalse, reason: '第 $rank 名');
      expect(
        textRect.width,
        lessThanOrEqualTo(badgeRect.width),
        reason: '第 $rank 名文字宽度超出徽章',
      );
      expect(
        textRect.height,
        lessThanOrEqualTo(badgeRect.height),
        reason: '第 $rank 名文字发生换行',
      );
      expect(textRect.left, greaterThanOrEqualTo(badgeRect.left - 0.01));
      expect(textRect.top, greaterThanOrEqualTo(badgeRect.top - 0.01));
      expect(textRect.right, lessThanOrEqualTo(badgeRect.right + 0.01));
      expect(textRect.bottom, lessThanOrEqualTo(badgeRect.bottom + 0.01));
      expect(tester.takeException(), isNull, reason: '第 $rank 名');
    }
  });

  testWidgets('一两位名次徽章不小于 22×22', (tester) async {
    for (final rank in const [1, 12]) {
      await pumpBadge(tester, rank);

      final size = tester.getSize(find.byType(RatingBadge));
      expect(size.width, greaterThanOrEqualTo(22), reason: '第 $rank 名');
      expect(size.height, greaterThanOrEqualTo(22), reason: '第 $rank 名');
    }
  });

  testWidgets('名次文字为白色粗体', (tester) async {
    await pumpBadge(tester, 1);
    final text = tester.widget<Text>(
      find.descendant(
        of: find.byType(RatingBadge),
        matching: find.byType(Text),
      ),
    );
    expect(text.style?.color, Colors.white);
    expect(text.style?.fontWeight, FontWeight.bold);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/features/home/widgets/tofu_scroll.dart';

void main() {
  testWidgets('首页入口使用横向圆角卡片并保留路由', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Align(alignment: Alignment.topCenter, child: TofuScroll()),
          ),
        ),
        GoRoute(
          path: '/rankings',
          builder: (_, _) => const Scaffold(body: Text('排行榜')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(TofuScroll.items.map((item) => item.label).toList(), [
      '看热播',
      '随便看',
      'AV资讯',
      '看短评',
      '找磁链',
      '系列',
      '片商',
      '导演',
    ]);
    expect(find.byType(Card), findsNWidgets(8));
    expect(find.byType(InkWell), findsNWidgets(8));
    final hotCard = find.byKey(const Key('tofu-看热播'));
    final luckyCard = find.byKey(const Key('tofu-随便看'));
    final articleCard = find.byKey(const Key('tofu-AV资讯'));
    expect(tester.getSize(hotCard), const Size.square(72));
    expect(tester.getSize(luckyCard), const Size.square(72));
    expect(tester.getSize(articleCard), const Size.square(72));
    expect(tester.getTopLeft(luckyCard).dx - tester.getTopRight(hotCard).dx, 8);
    expect(
      tester.getTopLeft(articleCard).dx - tester.getTopRight(luckyCard).dx,
      8,
    );

    final card = tester.widget<Card>(hotCard);
    expect(card.margin, EdgeInsets.zero);
    expect(card.shape, isA<RoundedRectangleBorder>());

    await tester.tap(find.text('看热播'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/rankings');
    expect(router.state.uri.queryParameters['tab'], 'hot');
  });

  testWidgets('随便看豆腐块存在且点击进入 /lucky-movies', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Align(alignment: Alignment.topCenter, child: TofuScroll()),
          ),
        ),
        GoRoute(
          path: '/lucky-movies',
          builder: (_, _) => const Scaffold(body: Text('随便看页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(TofuScroll.items[1].label, '随便看');
    expect(find.byKey(const Key('tofu-随便看')), findsOneWidget);
    await tester.tap(find.text('随便看'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/lucky-movies');
  });

  testWidgets('片商豆腐块存在且点击进入 /makers', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Align(alignment: Alignment.topCenter, child: TofuScroll()),
          ),
        ),
        GoRoute(
          path: '/makers',
          builder: (_, _) => const Scaffold(body: Text('片商页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(find.byKey(const Key('tofu-片商')), findsOneWidget);
    await tester.tap(find.text('片商'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/makers');
  });

  testWidgets('导演豆腐块存在且点击进入 /directors', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Align(alignment: Alignment.topCenter, child: TofuScroll()),
          ),
        ),
        GoRoute(
          path: '/directors',
          builder: (_, _) => const Scaffold(body: Text('导演页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(find.byKey(const Key('tofu-导演')), findsOneWidget);
    await tester.tap(find.text('导演'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/directors');
  });
}

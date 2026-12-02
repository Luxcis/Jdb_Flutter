import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/review_tile.dart';
import 'package:jade/features/reviews/screens/reviews_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TokenProvider implements TokenProvider {
  @override
  String? get token => null;
}

Map<String, dynamic> _pageResponse(int count, {int start = 0}) => {
  'success': 1,
  'data': {
    'reviews': [
      for (var index = 0; index < count; index++)
        {
          'id': start + index + 1,
          'username': '作者${start + index}',
          'watched_count': 3,
          'content': '内容${start + index}',
          'score': 5,
          'likes_count': 17,
          'created_at': '2016-09-24',
          'movie': {
            'id': 'm${start + index}',
            'number': 'ABC-00${start + index}',
            'title': '影片${start + index}',
            'thumb_url': 'cover-${start + index}.jpg',
            'release_date': '2026-08-05',
          },
        },
    ],
  },
};

/// 默认选中「最新」，为两个数据源预置响应，避免请求落到 no stub。
Future<FakeAdapter> _pumpReviews(
  WidgetTester tester, {
  List<Map<String, dynamic>>? latestResponses,
  List<Map<String, dynamic>>? discoverResponses,
  void Function()? onAuthError,
}) async {
  SharedPreferences.setMockInitialValues({
    StorageKeys.baseUrl: 'https://jdforrepam.com',
    StorageKeys.apiDomains: ['https://jdforrepam.com'],
  });
  final prefs = await SharedPreferences.getInstance();
  final api = await ApiClient.create(
    prefs: prefs,
    tokenProvider: _TokenProvider(),
    onAuthError: onAuthError ?? () {},
  );
  final adapter = FakeAdapter();
  api.setAdapterForTest(adapter);
  if (latestResponses != null) {
    adapter.enqueueSequence(Endpoints.reviewsHotly, latestResponses);
  } else {
    adapter.enqueue(Endpoints.reviewsHotly, _pageResponse(1, start: 5));
  }
  if (discoverResponses != null) {
    adapter.enqueueSequence(Endpoints.reviewsDiscover, discoverResponses);
  } else {
    adapter.enqueue(Endpoints.reviewsDiscover, _pageResponse(1));
  }
  await tester.pumpWidget(const MaterialApp(home: ReviewsScreen()));
  return adapter;
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 20; i++) {
    if (condition()) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _switchTab(WidgetTester tester, String label) async {
  final tab = find.text(label);
  await tester.ensureVisible(tab);
  await tester.pump();
  await tester.tap(tab);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Iterable<RequestOptions> _requestsTo(FakeAdapter adapter, String path) =>
    adapter.requests.where((request) => request.path == path);

RefreshIndicator _refreshIndicatorOf(WidgetTester tester, Key listKey) {
  final finder = find.ancestor(
    of: find.byKey(listKey),
    matching: find.byType(RefreshIndicator),
  );
  return tester.widget<RefreshIndicator>(finder.first);
}

void main() {
  testWidgets('默认选中最新 Tab 并请求 latest', (tester) async {
    final adapter = await _pumpReviews(tester);
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );

    expect(find.text('看短评'), findsOneWidget);
    final tabTexts = tester
        .widgetList<Tab>(find.byType(Tab))
        .map((tab) => tab.text)
        .toList();
    expect(tabTexts, ['随机', '最新', '上周热评', '月度热评', '季度热评', '年度热评', '全部']);
    final controller = tester.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(controller.index, 1);

    final request = _requestsTo(adapter, Endpoints.reviewsHotly).single;
    expect(request.uri.queryParameters, {
      'period': 'latest',
      'page': '1',
      'limit': '20',
    });
    expect(find.byType(ReviewTile), findsOneWidget);
    expect(find.text('内容5'), findsOneWidget);
    // 「随机」不是当前页，不应提前请求 discover。
    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), isEmpty);
  });

  testWidgets('切换到随机 Tab 请求 discover', (tester) async {
    final adapter = await _pumpReviews(tester);
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );

    await _switchTab(tester, '随机');
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsDiscover).isNotEmpty,
    );

    final request = _requestsTo(adapter, Endpoints.reviewsDiscover).single;
    expect(request.queryParameters, isEmpty);
    expect(find.text('内容0'), findsOneWidget);
  });

  testWidgets('切换 Tab 请求对应周期', (tester) async {
    final adapter = await _pumpReviews(tester);
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );
    adapter.enqueue(Endpoints.reviewsHotly, _pageResponse(1, start: 6));

    await _switchTab(tester, '年度热评');
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).length >= 2,
    );

    expect(
      _requestsTo(
        adapter,
        Endpoints.reviewsHotly,
      ).last.uri.queryParameters['period'],
      'yearly',
    );
  });

  testWidgets('滚动到底部请求下一页', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      latestResponses: [_pageResponse(20)],
    );
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('hot-reviews-latest')).evaluate().isNotEmpty,
    );
    await _pumpUntil(
      tester,
      () => find.byType(ReviewTile).evaluate().isNotEmpty,
    );

    await tester.drag(
      find.byKey(const Key('hot-reviews-latest')),
      const Offset(0, -10000),
    );
    await tester.pump();
    await _pumpUntil(
      tester,
      () => _requestsTo(
        adapter,
        Endpoints.reviewsHotly,
      ).any((request) => request.uri.queryParameters['page'] == '2'),
    );

    expect(
      _requestsTo(
        adapter,
        Endpoints.reviewsHotly,
      ).last.uri.queryParameters['page'],
      '2',
    );
  });

  testWidgets('请求失败显示错误并可重试', (tester) async {
    await _pumpReviews(
      tester,
      latestResponses: [
        {'success': 0, 'message': '失败'},
        _pageResponse(1, start: 7),
      ],
    );
    await _pumpUntil(
      tester,
      () => find.byType(ErrorRetryWidget).evaluate().isNotEmpty,
    );

    await tester.tap(find.text('重试'));
    await _pumpUntil(tester, () => find.text('内容7').evaluate().isNotEmpty);

    expect(find.text('内容7'), findsOneWidget);
  });

  testWidgets('空列表显示暂无短评', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      latestResponses: [_pageResponse(0)],
    );
    await _pumpUntil(tester, () => find.text('暂无短评').evaluate().isNotEmpty);

    expect(find.text('暂无短评'), findsOneWidget);
    expect(_requestsTo(adapter, Endpoints.reviewsHotly), hasLength(1));
  });

  testWidgets('下拉刷新保留短评列表并显示顶部指示器，成功后替换', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      latestResponses: [_pageResponse(1), _pageResponse(1, start: 1)],
    );
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('hot-reviews-latest')).evaluate().isNotEmpty,
    );
    await _pumpUntil(tester, () => find.text('内容0').evaluate().isNotEmpty);

    adapter.responseDelay = const Duration(milliseconds: 200);
    final refresh = _refreshIndicatorOf(
      tester,
      const Key('hot-reviews-latest'),
    ).onRefresh();
    await tester.pump();

    expect(find.text('内容0'), findsOneWidget);
    expect(find.byKey(const Key('reviews-refreshing')), findsOneWidget);

    adapter.responseDelay = Duration.zero;
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).length >= 2,
    );
    await refresh;

    expect(find.text('内容0'), findsNothing);
    expect(find.text('内容1'), findsOneWidget);
    expect(find.byKey(const Key('reviews-refreshing')), findsNothing);
  });

  testWidgets('未登录不显示登录引导，discover 鉴权失败按错误 UI 处理', (tester) async {
    var authErrorCount = 0;
    final adapter = await _pumpReviews(
      tester,
      latestResponses: [_pageResponse(1)],
      discoverResponses: [
        {'success': 0, 'action': 'JWTVerificationError', 'message': '请登录帐号'},
      ],
      onAuthError: () => authErrorCount++,
    );
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );

    await _switchTab(tester, '随机');
    await _pumpUntil(
      tester,
      () => find.byType(ErrorRetryWidget).evaluate().isNotEmpty,
    );

    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), hasLength(1));
    expect(authErrorCount, 0);
    expect(find.text('去登录'), findsNothing);
    expect(find.text('登录后查看随机短评'), findsNothing);
    expect(find.text('请登录帐号'), findsOneWidget);
  });

  testWidgets('随机 Tab 下拉刷新整批替换并显示顶部指示器', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      discoverResponses: [_pageResponse(1), _pageResponse(1, start: 1)],
    );
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );
    await _switchTab(tester, '随机');
    await _pumpUntil(tester, () => find.text('内容0').evaluate().isNotEmpty);

    adapter.responseDelay = const Duration(milliseconds: 200);
    final refresh = _refreshIndicatorOf(
      tester,
      const Key('discover-reviews'),
    ).onRefresh();
    await tester.pump();

    expect(find.text('内容0'), findsOneWidget);
    expect(find.byKey(const Key('reviews-refreshing')), findsOneWidget);

    adapter.responseDelay = Duration.zero;
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsDiscover).length >= 2,
    );
    await refresh;

    expect(find.text('内容0'), findsNothing);
    expect(find.text('内容1'), findsOneWidget);
    expect(find.byKey(const Key('reviews-refreshing')), findsNothing);
  });

  testWidgets('随机 Tab 滚动到底不请求下一页', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      discoverResponses: [_pageResponse(20)],
    );
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );
    await _switchTab(tester, '随机');
    await _pumpUntil(
      tester,
      () => find.byType(ReviewTile).evaluate().isNotEmpty,
    );

    await tester.drag(
      find.byKey(const Key('discover-reviews')),
      const Offset(0, -10000),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), hasLength(1));
  });

  testWidgets('切换 Tab 后返回随机列表不重复请求', (tester) async {
    final adapter = await _pumpReviews(tester);
    await _pumpUntil(tester, () => find.text('内容5').evaluate().isNotEmpty);

    await _switchTab(tester, '随机');
    await _pumpUntil(tester, () => find.text('内容0').evaluate().isNotEmpty);
    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), hasLength(1));

    await _switchTab(tester, '最新');
    await _pumpUntil(tester, () => find.text('内容5').evaluate().isNotEmpty);
    await _switchTab(tester, '随机');

    expect(find.text('内容0'), findsOneWidget);
    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), hasLength(1));
  });

  testWidgets('随机空列表显示暂无短评', (tester) async {
    final adapter = await _pumpReviews(
      tester,
      discoverResponses: [_pageResponse(0)],
    );
    await _pumpUntil(
      tester,
      () => _requestsTo(adapter, Endpoints.reviewsHotly).isNotEmpty,
    );
    await _switchTab(tester, '随机');
    await _pumpUntil(tester, () => find.text('暂无短评').evaluate().isNotEmpty);

    expect(find.text('暂无短评'), findsOneWidget);
    expect(_requestsTo(adapter, Endpoints.reviewsDiscover), hasLength(1));
  });
}

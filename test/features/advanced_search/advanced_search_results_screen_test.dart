import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_results_screen.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<GoRouter> pumpResults(
    WidgetTester tester, {
    required AdvancedSearchQuery query,
    required FakeAdvancedSearchDataSource dataSource,
    ValueChanged<AdvancedSearchQuery>? onQueryChanged,
  }) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/form',
      routes: [
        GoRoute(
          path: '/form',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.push(
                  '/results',
                  extra: AdvancedSearchResultsArgs(
                    query: query,
                    onQueryChanged: onQueryChanged,
                  ),
                ),
                child: const Text('去结果页'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/results',
          builder: (context, state) {
            final args = state.extra! as AdvancedSearchResultsArgs;
            return AdvancedSearchResultsScreen(
              query: args.query,
              onQueryChanged: args.onQueryChanged,
              dataSource: dataSource,
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    await tester.tap(find.text('去结果页'));
    // 影片封面使用网络占位动画，pumpAndSettle 不会收敛，使用有界 pump。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return router;
  }

  AdvancedSearchQuery fullQuery() => AdvancedSearchQuery(
    keywords: const ['喉奥', '户外'],
    releasedStart: DateTime(2020, 1),
    scoreMin: 3,
    conditions: const {AdvancedSearchCondition.downloadable},
  );

  Finder chipClose(String key) => find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byIcon(Icons.close),
  );

  testWidgets('条件汇总展示计数、顺序与不可删除的类型 chip', (tester) async {
    await pumpResults(
      tester,
      query: fullQuery(),
      dataSource: FakeAdvancedSearchDataSource(),
    );

    expect(find.text('检索结果'), findsOneWidget);
    expect(find.text('共 5 个条件'), findsOneWidget);
    expect(find.text('有码'), findsOneWidget);
    expect(find.text('喉奥 户外'), findsOneWidget);
    expect(find.text('发行 2020-01 ~ 不限'), findsOneWidget);
    expect(find.text('评分 3 ~ 不限'), findsOneWidget);
    expect(find.text('含磁链'), findsOneWidget);

    expect(chipClose('advanced-search-condition-type'), findsNothing);
    expect(chipClose('advanced-search-condition-keyword'), findsOneWidget);
    expect(chipClose('advanced-search-condition-released'), findsOneWidget);
    expect(chipClose('advanced-search-condition-score'), findsOneWidget);
    expect(chipClose('advanced-search-condition-downloadable'), findsOneWidget);
  });

  testWidgets('删除条件后实时按剩余条件重新请求第一页', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    await pumpResults(tester, query: fullQuery(), dataSource: dataSource);

    expect(dataSource.searchCalls, hasLength(1));
    expect(dataSource.searchCalls.single.page, 1);

    await tester.tap(chipClose('advanced-search-condition-keyword'));
    await tester.pumpAndSettle();

    expect(dataSource.searchCalls, hasLength(2));
    expect(dataSource.searchCalls.last.page, 1);
    expect(dataSource.searchCalls.last.query.keywords, isEmpty);
    expect(dataSource.searchCalls.last.query.conditions, {
      AdvancedSearchCondition.downloadable,
    });
    expect(find.text('喉奥 户外'), findsNothing);
    expect(find.text('共 4 个条件'), findsOneWidget);
  });

  testWidgets('删光非类型条件后自动返回表单且不再请求', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    final router = await pumpResults(
      tester,
      query: const AdvancedSearchQuery(keywords: ['abc']),
      dataSource: dataSource,
    );

    await tester.tap(chipClose('advanced-search-condition-keyword'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/form');
    expect(dataSource.searchCalls, hasLength(1));
  });

  testWidgets('清除全部返回表单且不再请求', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    final router = await pumpResults(
      tester,
      query: fullQuery(),
      dataSource: dataSource,
    );

    await tester.tap(find.byKey(const Key('advanced-search-clear-all')));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/form');
    expect(dataSource.searchCalls, hasLength(1));
  });

  testWidgets('修改按钮返回表单并同步删除结果', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    AdvancedSearchQuery? synced;
    final router = await pumpResults(
      tester,
      query: const AdvancedSearchQuery(
        keywords: ['abc'],
        conditions: {AdvancedSearchCondition.canPlay},
      ),
      dataSource: dataSource,
      onQueryChanged: (query) => synced = query,
    );

    await tester.tap(chipClose('advanced-search-condition-can_play'));
    await tester.pumpAndSettle();
    expect(synced?.conditions, isEmpty);

    await tester.tap(find.byKey(const Key('advanced-search-edit')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/form');
  });

  testWidgets('影片网格滚动到底部加载下一页', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      searchHandler: (query, page) async {
        if (page == 1) {
          return PagedResult(
            items: [for (var index = 0; index < 48; index++) fakeMovie(index)],
            currentPage: 1,
            totalPages: 2,
            total: 49,
          );
        }
        return PagedResult(
          items: [fakeMovie(99, prefix: 'PAGE2')],
          currentPage: 2,
          totalPages: 2,
          total: 49,
        );
      },
    );
    await pumpResults(
      tester,
      query: const AdvancedSearchQuery(),
      dataSource: dataSource,
    );

    expect(find.text('ABP-000'), findsOneWidget);
    for (var attempt = 0; attempt < 20; attempt++) {
      if (dataSource.searchCalls.length >= 2) break;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(dataSource.searchCalls, hasLength(2));
    expect(dataSource.searchCalls.last.page, 2);
  });

  testWidgets('首次请求失败展示错误并可重试', (tester) async {
    var shouldFail = true;
    final dataSource = FakeAdvancedSearchDataSource(
      searchHandler: (query, page) async {
        if (shouldFail) throw Exception('boom');
        return PagedResult(
          items: [fakeMovie(1)],
          currentPage: page,
          totalPages: page,
          total: 1,
        );
      },
    );
    await pumpResults(
      tester,
      query: const AdvancedSearchQuery(),
      dataSource: dataSource,
    );

    expect(find.text('加载失败，请重试'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('ABP-001'), findsOneWidget);
  });

  testWidgets('空结果显示空状态', (tester) async {
    await pumpResults(
      tester,
      query: const AdvancedSearchQuery(),
      dataSource: FakeAdvancedSearchDataSource(),
    );

    expect(find.text('暂无数据'), findsOneWidget);
  });
}

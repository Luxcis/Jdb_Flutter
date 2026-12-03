import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_picker_screen.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ValueNotifier<List<AdvancedSearchItem>?>> pumpPicker(
    WidgetTester tester, {
    required AdvancedSearchKind kind,
    required FakeAdvancedSearchDataSource dataSource,
    List<AdvancedSearchItem> selected = const [],
  }) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final result = ValueNotifier<List<AdvancedSearchItem>?>(null);
    addTearDown(result.dispose);
    final router = GoRouter(
      initialLocation: '/host',
      routes: [
        GoRoute(
          path: '/host',
          builder: (context, _) => Scaffold(
            body: ValueListenableBuilder<List<AdvancedSearchItem>?>(
              valueListenable: result,
              builder: (context, value, _) => Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      result.value = await context
                          .push<List<AdvancedSearchItem>>('/picker');
                    },
                    child: const Text('打开选择页'),
                  ),
                  if (value != null)
                    Text('结果 ${value.map((item) => item.name).join(',')}'),
                ],
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/picker',
          builder: (_, _) => AdvancedSearchPickerScreen(
            kind: kind,
            type: 0,
            selected: selected,
            dataSource: dataSource,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    await tester.tap(find.text('打开选择页'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('初始不请求并展示输入提示', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    await pumpPicker(
      tester,
      kind: AdvancedSearchKind.actor,
      dataSource: dataSource,
    );

    expect(find.text('输入名称后点“搜索”'), findsOneWidget);
    expect(dataSource.suggestCalls, isEmpty);
  });

  testWidgets('演员低于最小长度时提示且不发请求', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    await pumpPicker(
      tester,
      kind: AdvancedSearchKind.actor,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), 'a');
    await tester.tap(find.text('搜索'));
    await tester.pump();

    expect(find.text('请至少输入 2 个字符'), findsOneWidget);
    expect(dataSource.suggestCalls, isEmpty);
  });

  testWidgets('演员联想展示别名与作品数，多选最多 6 位', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) async => [
        for (var index = 0; index < 7; index++)
          fakeItem(
            'a$index',
            '演员$index',
            otherName: index == 0 ? '别名甲,别名乙' : null,
            videosCount: 44,
          ),
      ],
    );
    final result = await pumpPicker(
      tester,
      kind: AdvancedSearchKind.actor,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), '彩月');
    await tester.tap(find.text('搜索'));
    // 演员头像的网络占位动画不会自行结束，使用有界 pump。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(dataSource.suggestCalls.single.query, '彩月');
    expect(find.text('别名甲,别名乙 · 44 部'), findsOneWidget);

    for (var index = 0; index < 6; index++) {
      await tester.tap(find.text('演员$index'));
      await tester.pump();
    }
    expect(find.text('已选 6'), findsOneWidget);
    // 演员多选仍保留行内选中指示。
    expect(find.byIcon(Icons.check_circle), findsNWidgets(6));

    await tester.tap(find.text('演员6'));
    await tester.pump();
    expect(find.text('最多选 6 位演员'), findsOneWidget);

    await tester.tap(find.text('完成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(result.value, hasLength(6));
    expect(find.text('结果 演员0,演员1,演员2,演员3,演员4,演员5'), findsOneWidget);
  });

  testWidgets('单值实体最小长度 2、点击结果自动确认并返回', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) async => [
        fakeItem('s1', 'SOD女子社員', videosCount: 474),
        fakeItem('s2', 'SODstar', videosCount: 39),
      ],
    );
    final result = await pumpPicker(
      tester,
      kind: AdvancedSearchKind.series,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), 'S');
    await tester.tap(find.text('搜索'));
    await tester.pump();
    expect(find.text('请至少输入 2 个字符'), findsOneWidget);
    expect(dataSource.suggestCalls, isEmpty);

    await tester.enterText(find.byType(TextField), 'SOD');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('474 部'), findsOneWidget);
    // 单值实体列表不显示右侧选中框。
    expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsNothing);

    // 点击结果即自动确认并返回，无需再点完成。
    await tester.tap(find.text('SOD女子社員'));
    await tester.pumpAndSettle();
    expect(result.value?.single.name, 'SOD女子社員');
    expect(find.text('结果 SOD女子社員'), findsOneWidget);

    // 再次打开并选择其他结果时替换原选择。
    await tester.tap(find.text('打开选择页'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'SOD');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SODstar'));
    await tester.pumpAndSettle();
    expect(result.value?.single.name, 'SODstar');
  });

  testWidgets('单值实体点击当前已选项清除并返回', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) async => [
        fakeItem('s1', 'SOD女子社員', videosCount: 474),
      ],
    );
    final result = await pumpPicker(
      tester,
      kind: AdvancedSearchKind.series,
      dataSource: dataSource,
      selected: [fakeItem('s1', 'SOD女子社員', videosCount: 474)],
    );

    await tester.enterText(find.byType(TextField), 'SOD');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsNothing);

    await tester.tap(find.widgetWithText(ListTile, 'SOD女子社員'));
    await tester.pumpAndSettle();

    expect(result.value, isEmpty);
    expect(find.text('结果 '), findsOneWidget);
  });

  testWidgets('空结果展示无结果提示', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) async => const [],
    );
    await pumpPicker(
      tester,
      kind: AdvancedSearchKind.maker,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), 'MOOD');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();

    expect(find.text('未找到相关结果'), findsOneWidget);
  });

  testWidgets('请求失败展示错误并可重试', (tester) async {
    var shouldFail = true;
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) async {
        if (shouldFail) throw Exception('boom');
        return [fakeItem('m1', 'MOODYZ')];
      },
    );
    await pumpPicker(
      tester,
      kind: AdvancedSearchKind.maker,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), 'MOOD');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('加载失败，请重试'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('MOODYZ'), findsOneWidget);
  });

  testWidgets('新搜索会取消上一次未完成请求', (tester) async {
    final tokens = <CancelToken?>[];
    final first = Completer<List<AdvancedSearchItem>>();
    var call = 0;
    final dataSource = FakeAdvancedSearchDataSource(
      suggestHandler: (kind, query, type, token) {
        tokens.add(token);
        call++;
        if (call == 1) return first.future;
        return Future.value([fakeItem('a2', '结果二')]);
      },
    );
    await pumpPicker(
      tester,
      kind: AdvancedSearchKind.actor,
      dataSource: dataSource,
    );

    await tester.enterText(find.byType(TextField), 'ab');
    await tester.tap(find.text('搜索'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tokens, hasLength(2));
    expect(tokens.first?.isCancelled, isTrue);
    expect(find.text('结果二'), findsOneWidget);
    first.complete(const []);
  });
}

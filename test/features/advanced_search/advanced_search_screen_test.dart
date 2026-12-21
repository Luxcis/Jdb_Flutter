import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_results_screen.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_screen.dart';
import 'package:jade/features/advanced_search/widgets/advanced_search_form_widgets.dart';
import 'package:jade/router/routes.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String>> pumpForm(
    WidgetTester tester, {
    required AdvancedSearchScreen screen,
    FakeAdvancedSearchDataSource? resultsDataSource,
  }) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final captured = <String, String>{};
    final router = GoRouter(
      initialLocation: AppRoutes.advancedSearch,
      routes: [
        GoRoute(
          path: AppRoutes.advancedSearch,
          builder: (_, _) => screen,
          routes: [
            GoRoute(
              path: 'results',
              builder: (_, state) {
                captured
                  ..clear()
                  ..addAll(state.uri.queryParameters);
                if (resultsDataSource == null) {
                  return const Scaffold(body: Text('结果页'));
                }
                final args = state.extra! as AdvancedSearchResultsArgs;
                return AdvancedSearchResultsScreen(
                  query: args.query,
                  onQueryChanged: args.onQueryChanged,
                  dataSource: resultsDataSource,
                );
              },
            ),
            GoRoute(
              path: 'picker',
              builder: (context, _) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => context.pop<List<AdvancedSearchItem>>([
                      const AdvancedSearchItem(
                        id: 'a1',
                        name: '妃光莉',
                        videosCount: 44,
                      ),
                    ]),
                    child: const Text('选择演员'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    return captured;
  }

  testWidgets('默认状态展示完整表单与默认选中项', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    expect(find.text('高级检索'), findsOneWidget);
    expect(find.text('基本'), findsOneWidget);
    expect(find.text('人物与厂商'), findsOneWidget);
    expect(find.text('类别'), findsOneWidget);
    expect(find.text('条件'), findsOneWidget);
    expect(find.text('排序'), findsOneWidget);
    expect(find.text('点选类别，可多选'), findsOneWidget);
    expect(find.text('不限'), findsNWidgets(9));

    final censored = tester.widget<ChoiceChip>(
      find.byKey(const Key('advanced-search-type-0')),
    );
    expect(censored.selected, isTrue);
    expect(
      tester
          .widget<ChoiceChip>(
            find.byKey(const Key('advanced-search-sort-relevance')),
          )
          .selected,
      isTrue,
    );
    final conditions = tester.widgetList<FilterChip>(
      find.byWidgetPredicate((widget) => widget is FilterChip),
    );
    expect(conditions.every((chip) => !chip.selected), isTrue);
  });

  testWidgets('条件行两端与底部对齐且分区隔线为细线', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    final actorRow = find.byKey(const Key('advanced-search-row-actor'));
    final label = find.descendant(of: actorRow, matching: find.text('演员'));
    final secondary = find.descendant(of: actorRow, matching: find.text('可多选'));
    final value = find.descendant(of: actorRow, matching: find.text('不限'));
    final chevron = find.descendant(
      of: actorRow,
      matching: find.byIcon(Icons.chevron_right),
    );

    // 名称贴左：标签左缘与行左缘对齐。
    expect(
      tester.getTopLeft(label).dx,
      closeTo(tester.getTopLeft(actorRow).dx, 0.1),
    );
    // 值文本右对齐，箭头贴住行尾。
    expect(tester.widget<Text>(value).textAlign, TextAlign.right);
    expect(
      tester.getTopRight(chevron).dx,
      closeTo(tester.getTopRight(actorRow).dx, 0.1),
    );

    final labelBottom = tester.getBottomLeft(label).dy;
    expect(tester.getBottomLeft(secondary).dy, closeTo(labelBottom, 0.1));
    expect(tester.getBottomLeft(value).dy, closeTo(labelBottom, 0.1));

    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(dividers, isNotEmpty);
    expect(dividers.every((divider) => divider.thickness == 1), isTrue);
  });

  testWidgets('类型与条件可切换', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    await tester.tap(find.byKey(const Key('advanced-search-type-2')));
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('advanced-search-type-2')))
          .selected,
      isTrue,
    );

    await tester.tap(
      find.byKey(const Key('advanced-search-condition-can_play')),
    );
    await tester.pump();
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const Key('advanced-search-condition-can_play')),
          )
          .selected,
      isTrue,
    );
  });

  testWidgets('关键字超过 5 个时阻止提交并提示', (tester) async {
    final captured = await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    await tester.enterText(
      find.byKey(const Key('advanced-search-keyword')),
      'a b c d e f',
    );
    await tester.tap(find.byKey(const Key('advanced-search-submit')));
    await tester.pump();

    expect(find.text('关键字最多 5 个'), findsOneWidget);
    expect(captured, isEmpty);
    expect(find.text('结果页'), findsNothing);
  });

  testWidgets('提交按契约生成路由参数', (tester) async {
    final captured = await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    await tester.enterText(
      find.byKey(const Key('advanced-search-keyword')),
      '  abc   def ',
    );
    await tester.tap(find.byKey(const Key('advanced-search-type-2')));
    await tester.pump();
    await tester.tap(find.text('任一'));
    await tester.pump();
    await tester.tap(find.text('发行日期'));
    await tester.pump();
    await tester.tap(
      find.byKey(const Key('advanced-search-condition-downloadable')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('advanced-search-submit')));
    await tester.pumpAndSettle();

    expect(captured, {
      'type': '2',
      'qm': 'any',
      'sort_by': 'release',
      'q': 'abc def',
      'downloadable': '1',
    });
  });

  testWidgets('重置清空关键字并恢复默认条件', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(
        dataSource: FakeAdvancedSearchDataSource(),
        initialQuery: AdvancedSearchQuery(
          type: AdvancedSearchType.fc2,
          keywords: const ['abc'],
          scoreMin: 4.5,
          actors: const [AdvancedSearchItem(id: 'a1', name: '妃光莉')],
          tags: const [AdvancedSearchTagItem(id: 't1', name: '魔鬼系')],
          conditions: const {AdvancedSearchCondition.canPlay},
        ),
      ),
    );

    await tester.tap(find.text('重置'));
    await tester.pump();

    final keywordField = tester.widget<TextField>(
      find.byKey(const Key('advanced-search-keyword')),
    );
    expect(keywordField.controller?.text, '');
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('advanced-search-type-0')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const Key('advanced-search-condition-can_play')),
          )
          .selected,
      isFalse,
    );
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-actor')),
          )
          .value,
      '不限',
    );
    expect(find.text('点选类别，可多选'), findsOneWidget);
  });

  testWidgets('演员选择页返回后回填名称', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    await tester.tap(find.byKey(const Key('advanced-search-row-actor')));
    await tester.pumpAndSettle();
    expect(find.text('选择演员'), findsOneWidget);

    await tester.tap(find.text('选择演员'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-actor')),
          )
          .value,
      '妃光莉',
    );
  });

  testWidgets('单值实体选择页返回后回填对应行', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: FakeAdvancedSearchDataSource()),
    );

    await tester.tap(find.byKey(const Key('advanced-search-row-maker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择演员'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-maker')),
          )
          .value,
      '妃光莉',
    );
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-actor')),
          )
          .value,
      '不限',
    );
  });

  testWidgets('类别弹层多选最多 6 个并回填 chips', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource(
      tagsHandler: (_) async => [
        AdvancedSearchTagGroup(
          category: '类别',
          categoryId: 'c1',
          tags: [
            for (var index = 0; index < 7; index++)
              AdvancedSearchTagItem(id: 't$index', name: '标签$index'),
          ],
        ),
      ],
    );
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();
    expect(dataSource.tagCalls, [0]);

    for (var index = 0; index < 6; index++) {
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('advanced-search-tag-list')),
          matching: find.text('标签$index'),
        ),
      );
      await tester.pump();
    }
    await tester.tap(find.text('标签6'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('最多选 6 个类别'), findsOneWidget);
    // 提示绘制在所有面板之上的覆层中，弹层保持打开。
    expect(find.byKey(AppSnackBar.overlayKey), findsOneWidget);
    expect(find.byKey(const Key('advanced-search-tag-list')), findsOneWidget);

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.byType(InputChip), findsNWidgets(6));
    expect(find.text('点选类别，可多选'), findsNothing);
  });

  testWidgets('评分与日期弹层可设置与清除条件', (tester) async {
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(
        dataSource: FakeAdvancedSearchDataSource(),
        initialQuery: AdvancedSearchQuery(
          releasedStart: DateTime(2020, 1),
          scoreMin: 4.5,
        ),
      ),
    );

    await tester.tap(
      find.byKey(const Key('advanced-search-row-released-start')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('不限')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-released-start')),
          )
          .value,
      '不限',
    );

    // 再次打开并确认，默认选中当前年月。
    await tester.tap(
      find.byKey(const Key('advanced-search-row-released-start')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-released-start')),
          )
          .value,
      AdvancedSearchQuery.formatYearMonth(DateTime.now()),
    );

    await tester.tap(find.byKey(const Key('advanced-search-row-score-min')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('不限')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-score-min')),
          )
          .value,
      '不限',
    );

    await tester.tap(find.byKey(const Key('advanced-search-row-score-min')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('3.5')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AdvancedSearchValueRow>(
            find.byKey(const Key('advanced-search-row-score-min')),
          )
          .value,
      '3.5',
    );
  });

  testWidgets('结果页删光条件后返回表单并同步清空关键字', (tester) async {
    final dataSource = FakeAdvancedSearchDataSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
      resultsDataSource: dataSource,
    );

    await tester.enterText(
      find.byKey(const Key('advanced-search-keyword')),
      'abc',
    );
    await tester.tap(find.byKey(const Key('advanced-search-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('检索结果'), findsOneWidget);
    expect(find.text('共 2 个条件'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('advanced-search-condition-keyword')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('高级检索'), findsOneWidget);
    final keywordField = tester.widget<TextField>(
      find.byKey(const Key('advanced-search-keyword')),
    );
    expect(keywordField.controller?.text, '');
  });

  const tagGroups = [
    AdvancedSearchTagGroup(
      category: '题材',
      categoryId: 'subject',
      tags: [
        AdvancedSearchTagItem(id: '23', name: '剧情', videosCount: 1),
        AdvancedSearchTagItem(id: '51', name: '喜剧', videosCount: 1),
        AdvancedSearchTagItem(id: 'vr', name: 'VR', videosCount: 1),
      ],
    ),
    AdvancedSearchTagGroup(
      category: '年份',
      categoryId: 'year',
      tags: [AdvancedSearchTagItem(id: '2025', name: '2025', videosCount: 1)],
    ),
  ];

  FakeAdvancedSearchDataSource tagSource() =>
      FakeAdvancedSearchDataSource(tagsHandler: (_) async => tagGroups);

  testWidgets('类别弹层搜索实时过滤且不重复请求标签', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();
    expect(dataSource.tagCalls, [0]);

    final field = find.byKey(const Key('advanced-search-tag-search-field'));
    expect(field, findsOneWidget);

    await tester.enterText(field, '剧情');
    await tester.pump();

    expect(find.widgetWithText(FilterChip, '剧情'), findsOneWidget);
    expect(find.text('喜剧'), findsNothing);
    expect(find.text('VR'), findsNothing);
    expect(find.text('2025'), findsNothing);
    expect(dataSource.tagCalls, [0]);

    await tester.enterText(field, '不存在');
    await tester.pump();

    expect(
      find.byKey(const Key('advanced-search-tag-search-empty')),
      findsOneWidget,
    );
    expect(find.text('未找到匹配的类别'), findsOneWidget);

    await tester.tap(find.byKey(const Key('advanced-search-tag-search-clear')));
    await tester.pump();

    expect(find.text('喜剧'), findsOneWidget);
    expect(find.text('VR'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(dataSource.tagCalls, [0]);
  });

  testWidgets('类别弹层搜索忽略 ASCII 大小写', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('advanced-search-tag-search-field')),
      'vr',
    );
    await tester.pump();

    expect(find.text('VR'), findsOneWidget);
    expect(find.text('剧情'), findsNothing);
  });

  testWidgets('类别弹层搜索不改变已选且再次打开清空搜索', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('喜剧'));
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('advanced-search-tag-search-field')),
      '剧情',
    );
    await tester.pump();
    expect(find.widgetWithText(FilterChip, '喜剧'), findsNothing);
    expect(
      find.byKey(const Key('advanced-search-tag-selected-51')),
      findsOneWidget,
    );

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, '喜剧'), findsOneWidget);

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const Key('advanced-search-tag-search-field')),
    );
    expect(field.controller!.text, isEmpty);
    expect(find.widgetWithText(FilterChip, '喜剧'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, '剧情'), findsOneWidget);
  });

  testWidgets('类别弹层键盘弹出时避让', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();

    expect(
      find.byKey(const Key('advanced-search-tag-search-field')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    final listBottom = tester
        .getBottomLeft(find.byKey(const Key('advanced-search-tag-list')))
        .dy;
    expect(listBottom, lessThanOrEqualTo(2600 - 300 + 0.1));
  });

  testWidgets('类别弹层已选草稿 chips 可单个取消', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();

    final list = find.byKey(const Key('advanced-search-tag-list'));
    await tester.tap(find.descendant(of: list, matching: find.text('剧情')));
    await tester.pump();
    await tester.tap(find.descendant(of: list, matching: find.text('喜剧')));
    await tester.pump();

    expect(
      find.byKey(const Key('advanced-search-tag-selected-23')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('advanced-search-tag-selected-51')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('advanced-search-tag-selected-51')),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('advanced-search-tag-selected-51')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('advanced-search-tag-selected-23')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilterChip>(
            find.descendant(
              of: list,
              matching: find.widgetWithText(FilterChip, '喜剧'),
            ),
          )
          .selected,
      isFalse,
    );

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, '剧情'), findsOneWidget);
    expect(find.widgetWithText(InputChip, '喜剧'), findsNothing);
  });

  testWidgets('类别弹层重置清空草稿且不关闭弹层', (tester) async {
    final dataSource = tagSource();
    await pumpForm(
      tester,
      screen: AdvancedSearchScreen(dataSource: dataSource),
    );

    await tester.tap(find.byKey(const Key('advanced-search-tags-entry')));
    await tester.pumpAndSettle();

    final list = find.byKey(const Key('advanced-search-tag-list'));
    await tester.tap(find.descendant(of: list, matching: find.text('剧情')));
    await tester.pump();
    await tester.tap(find.descendant(of: list, matching: find.text('喜剧')));
    await tester.pump();

    expect(
      find.byKey(const Key('advanced-search-tag-selected')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('advanced-search-tag-reset')));
    await tester.pump();

    expect(find.byKey(const Key('advanced-search-tag-selected')), findsNothing);
    expect(find.text('完成'), findsOneWidget);
    expect(
      tester
          .widget<FilterChip>(
            find.descendant(
              of: list,
              matching: find.widgetWithText(FilterChip, '剧情'),
            ),
          )
          .selected,
      isFalse,
    );

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.text('点选类别，可多选'), findsOneWidget);
    expect(find.byType(InputChip), findsNothing);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';

AdvancedSearchItem _item(String id, String name) =>
    AdvancedSearchItem(id: id, name: name);

AdvancedSearchTagItem _tag(String id, String name) =>
    AdvancedSearchTagItem(id: id, name: name);

void main() {
  test('默认条件只发送五个必发参数', () {
    const query = AdvancedSearchQuery();

    expect(query.toApiQuery(), {
      'type': 0,
      'qm': 'all',
      'sort_by': 'relevance',
      'page': 1,
      'limit': 48,
    });
    expect(query.hasNonTypeConditions, isFalse);
  });

  test('全部条件按文档契约编码', () {
    final query = AdvancedSearchQuery(
      type: AdvancedSearchType.uncensored,
      matchMode: AdvancedSearchMatchMode.any,
      sort: AdvancedSearchSort.release,
      keywords: const ['abc', 'def'],
      releasedStart: DateTime(2020, 1),
      releasedEnd: DateTime(2020, 12),
      scoreMin: 4.5,
      scoreMax: 5,
      actors: [_item('1', '演员1'), _item('2', '演员2')],
      maker: _item('m1', '片商'),
      series: _item('s1', '系列'),
      director: _item('d1', '导演'),
      publisher: _item('p1', '发行商'),
      tags: [_tag('t1', '类别1'), _tag('t2', '类别2')],
      conditions: const {
        AdvancedSearchCondition.canPlay,
        AdvancedSearchCondition.hasCnsub,
      },
    );

    expect(query.toApiQuery(page: 3), {
      'type': 1,
      'qm': 'any',
      'sort_by': 'release',
      'page': 3,
      'limit': 48,
      'q': 'abc def',
      'released_start': '2020-01-01',
      'released_end': '2020-12-31',
      'score_min': '4.5',
      'score_max': '5',
      'actor_ids': '1,2',
      'maker_id': 'm1',
      'series_id': 's1',
      'director_id': 'd1',
      'publisher_id': 'p1',
      'tag_ids': 't1,t2',
      'can_play': '1',
      'has_cnsub': '1',
    });
  });

  test('评分整数不带小数点，非整数保留小数', () {
    expect(AdvancedSearchQuery.formatScore(5), '5');
    expect(AdvancedSearchQuery.formatScore(4.5), '4.5');
    expect(AdvancedSearchQuery.formatScore(0), '0');
  });

  test('日期起始取当月第一天、截止取当月最后一天', () {
    expect(
      AdvancedSearchQuery.firstDayOfMonth(DateTime(2020, 2)),
      '2020-02-01',
    );
    expect(AdvancedSearchQuery.lastDayOfMonth(DateTime(2020, 2)), '2020-02-29');
    expect(
      AdvancedSearchQuery.lastDayOfMonth(DateTime(2021, 12)),
      '2021-12-31',
    );
  });

  test('路由参数可回读为同等的查询条件', () {
    final query = AdvancedSearchQuery(
      type: AdvancedSearchType.western,
      matchMode: AdvancedSearchMatchMode.any,
      sort: AdvancedSearchSort.release,
      keywords: const ['abc', 'def'],
      releasedStart: DateTime(2020, 1),
      releasedEnd: DateTime(2020, 12),
      scoreMin: 3,
      scoreMax: 4.5,
      actors: [_item('1', '演员1')],
      maker: _item('m1', '片商'),
      tags: [_tag('t1', '类别1')],
      conditions: const {AdvancedSearchCondition.downloadable},
    );

    final parsed = AdvancedSearchQuery.fromRouteQuery(query.toRouteQuery());

    expect(parsed.type, AdvancedSearchType.western);
    expect(parsed.matchMode, AdvancedSearchMatchMode.any);
    expect(parsed.sort, AdvancedSearchSort.release);
    expect(parsed.keywords, ['abc', 'def']);
    expect(parsed.releasedStart, DateTime(2020, 1));
    expect(parsed.releasedEnd, DateTime(2020, 12));
    expect(parsed.scoreMin, 3);
    expect(parsed.scoreMax, 4.5);
    expect(parsed.actors.single.id, '1');
    expect(parsed.maker?.id, 'm1');
    expect(parsed.tags.single.id, 't1');
    expect(parsed.conditions, {AdvancedSearchCondition.downloadable});
    expect(parsed.toRouteQuery(), query.toRouteQuery());
  });

  test('去除非类型条件后仅保留影片类型', () {
    final query = AdvancedSearchQuery(
      type: AdvancedSearchType.fc2,
      keywords: const ['abc'],
      conditions: const {AdvancedSearchCondition.isSingle},
    );

    final cleared = query.withoutNonTypeConditions();

    expect(cleared.type, AdvancedSearchType.fc2);
    expect(cleared.hasNonTypeConditions, isFalse);
    expect(cleared.toApiQuery(), {
      'type': 3,
      'qm': 'all',
      'sort_by': 'relevance',
      'page': 1,
      'limit': 48,
    });
  });

  test('copyWith 可显式清空可空字段', () {
    final query = AdvancedSearchQuery(
      releasedStart: DateTime(2020, 1),
      scoreMin: 4.5,
      maker: _item('m1', '片商'),
    );

    final cleared = query.copyWith(
      releasedStart: null,
      scoreMin: null,
      maker: null,
    );

    expect(cleared.releasedStart, isNull);
    expect(cleared.scoreMin, isNull);
    expect(cleared.maker, isNull);
  });

  test('关键字按空白拆分并忽略多余空格', () {
    expect(AdvancedSearchQuery.splitKeywords('  abc   def '), ['abc', 'def']);
    expect(AdvancedSearchQuery.splitKeywords('   '), isEmpty);
  });
}

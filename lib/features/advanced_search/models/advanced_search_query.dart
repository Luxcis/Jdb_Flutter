import 'package:jade/core/network/api_data.dart';

/// 高级搜索的影片类型。服务端只有 0–4 五种，没有「全部类型」。
enum AdvancedSearchType {
  censored(0, '有码'),
  uncensored(1, '无码'),
  western(2, '欧美'),
  fc2(3, 'FC2'),
  carton(4, '动漫');

  const AdvancedSearchType(this.value, this.label);

  final int value;
  final String label;

  static AdvancedSearchType fromValue(Object? raw) {
    final value = apiIntOrNull(raw);
    for (final type in values) {
      if (type.value == value) return type;
    }
    return censored;
  }
}

/// 关键字匹配方式：全部匹配（AND）或任一匹配（OR）。
enum AdvancedSearchMatchMode {
  all('all', '全部'),
  any('any', '任一');

  const AdvancedSearchMatchMode(this.value, this.label);

  final String value;
  final String label;

  static AdvancedSearchMatchMode fromValue(Object? raw) {
    return raw == any.value ? any : all;
  }
}

/// 结果排序方式。
enum AdvancedSearchSort {
  relevance('relevance', '相关度'),
  release('release', '发行日期');

  const AdvancedSearchSort(this.value, this.label);

  final String value;
  final String label;

  static AdvancedSearchSort fromValue(Object? raw) {
    return raw == release.value ? release : relevance;
  }
}

/// 布尔条件开关及其请求参数名。
enum AdvancedSearchCondition {
  canPlay('can_play', '可播放'),
  downloadable('downloadable', '含磁链'),
  hasCnsub('has_cnsub', '字幕'),
  isSingle('is_single', '单体'),
  hasPreviewImages('has_preview_images', '含预览图'),
  hasPreviewVideo('has_preview_video', '含预告片');

  const AdvancedSearchCondition(this.param, this.label);

  final String param;
  final String label;
}

/// 联想选择页的实体类型。
enum AdvancedSearchKind {
  actor('actor', '演员', multiSelect: true, minQueryLength: 2),
  maker('maker', '片商', multiSelect: false, minQueryLength: 2),
  series('series', '系列', multiSelect: false, minQueryLength: 2),
  director('director', '导演', multiSelect: false, minQueryLength: 2),
  publisher('publisher', '发行商', multiSelect: false, minQueryLength: 2);

  const AdvancedSearchKind(
    this.value,
    this.label, {
    required this.multiSelect,
    required this.minQueryLength,
  });

  final String value;
  final String label;

  /// 演员可多选（最多 6 位），其余四类单选。
  final bool multiSelect;

  /// 触发联想请求的最小字符数（五类统一 2 个字符）。
  final int minQueryLength;

  static AdvancedSearchKind fromValue(Object? raw) {
    for (final kind in values) {
      if (kind.value == raw) return kind;
    }
    return actor;
  }
}

/// 联想结果与已选实体。名称仅用于展示，请求只使用 [id]。
class AdvancedSearchItem {
  const AdvancedSearchItem({
    required this.id,
    required this.name,
    this.otherName,
    this.avatarUrl,
    this.type,
    this.videosCount = 0,
  });

  final String id;
  final String name;
  final String? otherName;
  final String? avatarUrl;
  final int? type;
  final int videosCount;

  factory AdvancedSearchItem.fromJson(Map<String, dynamic> json) {
    return AdvancedSearchItem(
      id: apiString(json['id']) ?? '',
      name: apiString(json['name']) ?? '',
      otherName: _nonEmpty(apiString(json['other_name'])),
      avatarUrl: _nonEmpty(apiString(json['avatar_url'])),
      type: apiIntOrNull(json['type']),
      videosCount: apiInt(json['videos_count'], 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'other_name': otherName,
    'avatar_url': avatarUrl,
    'type': type,
    'videos_count': videosCount,
  };
}

/// 类别选择使用的标签（来自标签接口，不经过联想接口）。
class AdvancedSearchTagItem {
  const AdvancedSearchTagItem({
    required this.id,
    required this.name,
    this.videosCount = 0,
  });

  final String id;
  final String name;
  final int videosCount;

  factory AdvancedSearchTagItem.fromJson(Map<String, dynamic> json) {
    return AdvancedSearchTagItem(
      id: apiString(json['id']) ?? '',
      name: apiString(json['name']) ?? '',
      videosCount: apiInt(json['videos_count'], 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'videos_count': videosCount,
  };
}

/// 标签接口按分类返回的标签分组。
class AdvancedSearchTagGroup {
  const AdvancedSearchTagGroup({
    required this.category,
    required this.categoryId,
    required this.tags,
  });

  final String category;
  final String categoryId;
  final List<AdvancedSearchTagItem> tags;

  factory AdvancedSearchTagGroup.fromJson(Map<String, dynamic> json) {
    return AdvancedSearchTagGroup(
      category: apiString(json['category']) ?? '',
      categoryId: apiString(json['category_id']) ?? '',
      tags: apiList(
        json['tags'],
        const [],
      ).map(AdvancedSearchTagItem.fromJson).toList(growable: false),
    );
  }
}

const Object _unset = Object();

/// 高级搜索的全部条件。
///
/// 五个必发参数（type/qm/sort_by/page/limit）由 [toApiQuery] 生成；
/// 其余条件仅在设置时发送。布尔条件选中发字符串 `"1"`，未选中不发送。
class AdvancedSearchQuery {
  const AdvancedSearchQuery({
    this.type = AdvancedSearchType.censored,
    this.matchMode = AdvancedSearchMatchMode.all,
    this.sort = AdvancedSearchSort.relevance,
    this.keywords = const [],
    this.releasedStart,
    this.releasedEnd,
    this.scoreMin,
    this.scoreMax,
    this.actors = const [],
    this.maker,
    this.series,
    this.director,
    this.publisher,
    this.tags = const [],
    this.conditions = const {},
  });

  /// App 固定每页 48 条。
  static const int pageSize = 48;

  /// 关键字上限。
  static const int maxKeywords = 5;

  /// 演员多选上限。
  static const int maxActors = 6;

  /// 类别多选上限。
  static const int maxTags = 6;

  final AdvancedSearchType type;
  final AdvancedSearchMatchMode matchMode;
  final AdvancedSearchSort sort;
  final List<String> keywords;
  final DateTime? releasedStart;
  final DateTime? releasedEnd;
  final double? scoreMin;
  final double? scoreMax;
  final List<AdvancedSearchItem> actors;
  final AdvancedSearchItem? maker;
  final AdvancedSearchItem? series;
  final AdvancedSearchItem? director;
  final AdvancedSearchItem? publisher;
  final List<AdvancedSearchTagItem> tags;
  final Set<AdvancedSearchCondition> conditions;

  /// 除影片类型外是否存在任何条件；结果页据此决定是否返回表单。
  bool get hasNonTypeConditions =>
      keywords.isNotEmpty ||
      releasedStart != null ||
      releasedEnd != null ||
      scoreMin != null ||
      scoreMax != null ||
      actors.isNotEmpty ||
      maker != null ||
      series != null ||
      director != null ||
      publisher != null ||
      tags.isNotEmpty ||
      conditions.isNotEmpty;

  /// 清除除影片类型外的全部条件。
  AdvancedSearchQuery withoutNonTypeConditions() => copyWith(
    keywords: const [],
    releasedStart: null,
    releasedEnd: null,
    scoreMin: null,
    scoreMax: null,
    actors: const [],
    maker: null,
    series: null,
    director: null,
    publisher: null,
    tags: const [],
    conditions: const {},
  );

  AdvancedSearchQuery copyWith({
    AdvancedSearchType? type,
    AdvancedSearchMatchMode? matchMode,
    AdvancedSearchSort? sort,
    List<String>? keywords,
    Object? releasedStart = _unset,
    Object? releasedEnd = _unset,
    Object? scoreMin = _unset,
    Object? scoreMax = _unset,
    List<AdvancedSearchItem>? actors,
    Object? maker = _unset,
    Object? series = _unset,
    Object? director = _unset,
    Object? publisher = _unset,
    List<AdvancedSearchTagItem>? tags,
    Set<AdvancedSearchCondition>? conditions,
  }) {
    return AdvancedSearchQuery(
      type: type ?? this.type,
      matchMode: matchMode ?? this.matchMode,
      sort: sort ?? this.sort,
      keywords: keywords ?? this.keywords,
      releasedStart: identical(releasedStart, _unset)
          ? this.releasedStart
          : releasedStart as DateTime?,
      releasedEnd: identical(releasedEnd, _unset)
          ? this.releasedEnd
          : releasedEnd as DateTime?,
      scoreMin: identical(scoreMin, _unset)
          ? this.scoreMin
          : scoreMin as double?,
      scoreMax: identical(scoreMax, _unset)
          ? this.scoreMax
          : scoreMax as double?,
      actors: actors ?? this.actors,
      maker: identical(maker, _unset)
          ? this.maker
          : maker as AdvancedSearchItem?,
      series: identical(series, _unset)
          ? this.series
          : series as AdvancedSearchItem?,
      director: identical(director, _unset)
          ? this.director
          : director as AdvancedSearchItem?,
      publisher: identical(publisher, _unset)
          ? this.publisher
          : publisher as AdvancedSearchItem?,
      tags: tags ?? this.tags,
      conditions: conditions ?? this.conditions,
    );
  }

  /// 接口参数：五个必发参数始终存在，其余条件有值才加入。
  Map<String, dynamic> toApiQuery({int page = 1, int limit = pageSize}) {
    final params = <String, dynamic>{
      'type': type.value,
      'qm': matchMode.value,
      'sort_by': sort.value,
      'page': page,
      'limit': limit,
    };
    if (keywords.isNotEmpty) params['q'] = keywords.join(' ');
    if (releasedStart case final start?) {
      params['released_start'] = firstDayOfMonth(start);
    }
    if (releasedEnd case final end?) {
      params['released_end'] = lastDayOfMonth(end);
    }
    if (scoreMin case final min?) params['score_min'] = formatScore(min);
    if (scoreMax case final max?) params['score_max'] = formatScore(max);
    if (actors.isNotEmpty) {
      params['actor_ids'] = actors.map((item) => item.id).join(',');
    }
    if (maker case final item?) params['maker_id'] = item.id;
    if (series case final item?) params['series_id'] = item.id;
    if (director case final item?) params['director_id'] = item.id;
    if (publisher case final item?) params['publisher_id'] = item.id;
    if (tags.isNotEmpty) {
      params['tag_ids'] = tags.map((item) => item.id).join(',');
    }
    for (final condition in conditions) {
      params[condition.param] = '1';
    }
    return params;
  }

  /// 结果页路由参数：与接口参数同名，但不含 page/limit。
  Map<String, String> toRouteQuery() {
    final params = <String, String>{
      'type': '${type.value}',
      'qm': matchMode.value,
      'sort_by': sort.value,
    };
    if (keywords.isNotEmpty) params['q'] = keywords.join(' ');
    if (releasedStart case final start?) {
      params['released_start'] = firstDayOfMonth(start);
    }
    if (releasedEnd case final end?) {
      params['released_end'] = lastDayOfMonth(end);
    }
    if (scoreMin case final min?) params['score_min'] = formatScore(min);
    if (scoreMax case final max?) params['score_max'] = formatScore(max);
    if (actors.isNotEmpty) {
      params['actor_ids'] = actors.map((item) => item.id).join(',');
    }
    if (maker case final item?) params['maker_id'] = item.id;
    if (series case final item?) params['series_id'] = item.id;
    if (director case final item?) params['director_id'] = item.id;
    if (publisher case final item?) params['publisher_id'] = item.id;
    if (tags.isNotEmpty) {
      params['tag_ids'] = tags.map((item) => item.id).join(',');
    }
    for (final condition in conditions) {
      params[condition.param] = '1';
    }
    return params;
  }

  factory AdvancedSearchQuery.fromRouteQuery(Map<String, String> params) {
    final conditions = <AdvancedSearchCondition>{
      for (final condition in AdvancedSearchCondition.values)
        if (params[condition.param] == '1') condition,
    };
    return AdvancedSearchQuery(
      type: AdvancedSearchType.fromValue(params['type']),
      matchMode: AdvancedSearchMatchMode.fromValue(params['qm']),
      sort: AdvancedSearchSort.fromValue(params['sort_by']),
      keywords: _splitKeywords(params['q']),
      releasedStart: _parseYearMonth(params['released_start']),
      releasedEnd: _parseYearMonth(params['released_end']),
      scoreMin: double.tryParse(params['score_min'] ?? ''),
      scoreMax: double.tryParse(params['score_max'] ?? ''),
      actors: [
        for (final id in _splitIds(params['actor_ids']))
          AdvancedSearchItem(id: id, name: ''),
      ],
      maker: _parseSingleItem(params['maker_id']),
      series: _parseSingleItem(params['series_id']),
      director: _parseSingleItem(params['director_id']),
      publisher: _parseSingleItem(params['publisher_id']),
      tags: [
        for (final id in _splitIds(params['tag_ids']))
          AdvancedSearchTagItem(id: id, name: ''),
      ],
      conditions: conditions,
    );
  }

  /// 评分按整数不带小数点、非整数保留小数的字符串输出。
  static String formatScore(double value) {
    if (value == value.roundToDouble()) return '${value.toInt()}';
    return '$value';
  }

  static String formatYearMonth(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$year-$month';
  }

  /// 起始月取当月 1 日。
  static String firstDayOfMonth(DateTime date) => '${formatYearMonth(date)}-01';

  /// 截止月取当月最后一天。
  static String lastDayOfMonth(DateTime date) {
    final lastDay = DateTime(date.year, date.month + 1, 0).day;
    return '${formatYearMonth(date)}-${lastDay.toString().padLeft(2, '0')}';
  }

  static List<String> splitKeywords(String text) =>
      text.split(RegExp(r'\s+')).where((part) => part.isNotEmpty).toList();

  static List<String> _splitKeywords(String? text) =>
      text == null ? const [] : splitKeywords(text);

  static List<String> _splitIds(String? text) {
    if (text == null || text.isEmpty) return const [];
    return text
        .split(',')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
  }

  static AdvancedSearchItem? _parseSingleItem(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    return AdvancedSearchItem(id: id.trim(), name: '');
  }

  static DateTime? _parseYearMonth(String? value) {
    if (value == null || value.isEmpty) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month);
  }
}

String? _nonEmpty(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

import 'dart:collection';

import 'package:flutter/foundation.dart';

typedef CategoryFilterGroupOrder = ({String categoryId, List<String> tagIds});

enum CategorySort {
  release('发布日期', 'release'),
  update('更新时间', 'update'),
  score('评分', 'score'),
  hit('热度', 'hit'),
  wantWatch('想看人数', 'want_watch_count'),
  watched('看过人数', 'watched_count');

  const CategorySort(this.label, this.value);

  final String label;
  final String value;
}

@immutable
class CategoryFilter {
  const CategoryFilter({
    this.main,
    this.year,
    this.duration,
    this.month,
    this.sort = CategorySort.release,
    this.orderBy = 'desc',
  }) : extraByCategory = const {};

  CategoryFilter._withExtras({
    required this.main,
    required this.year,
    required this.duration,
    required this.month,
    required Map<String, Set<String>> extraByCategory,
    required this.sort,
    required this.orderBy,
  }) : extraByCategory = _immutableExtras(extraByCategory);

  final String? main;
  final String? year;
  final String? duration;
  final String? month;
  final Map<String, Set<String>> extraByCategory;
  final CategorySort sort;
  final String orderBy;

  /// 固定为单选的类别组。
  static const Set<String> _singleSelectCategories = {
    'main',
    'year',
    'duration',
    'month',
  };

  /// 类别页每个 Tab 最多可选类别数量。
  static const int maxSelectedTags = 5;

  /// 全部已选类别数量（单选组与动态多选组合计）。
  int get selectedCount =>
      (main != null ? 1 : 0) +
      (year != null ? 1 : 0) +
      (duration != null ? 1 : 0) +
      (month != null ? 1 : 0) +
      extraByCategory.values.fold(
        0,
        (total, values) => total + values.length,
      );

  static Map<String, Set<String>> _immutableExtras(
    Map<String, Set<String>> extras,
  ) => Map.unmodifiable({
    for (final entry in extras.entries)
      entry.key: Set.unmodifiable(LinkedHashSet<String>.of(entry.value)),
  });

  Set<String> selectedValues(String categoryId) {
    final single = switch (categoryId) {
      'main' => main,
      'year' => year,
      'duration' => duration,
      'month' => month,
      _ => null,
    };
    if (single != null) return {single};
    return Set.unmodifiable(extraByCategory[categoryId] ?? const {});
  }

  /// 本次切换是否允许：取消与单选组内替换不增加数量，其余按上限判断。
  bool canToggle(
    String categoryId,
    String value, {
    int maxSelected = maxSelectedTags,
  }) {
    final selected = selectedValues(categoryId);
    if (selected.contains(value)) return true;
    if (_singleSelectCategories.contains(categoryId) &&
        selected.isNotEmpty) {
      return true;
    }
    return selectedCount < maxSelected;
  }

  CategoryFilter toggle(String categoryId, String value) {
    if (_singleSelectCategories.contains(categoryId)) {
      final selected = selectedValues(categoryId);
      final current = selected.isEmpty ? null : selected.first;
      return _copySingle(categoryId, current == value ? null : value);
    }
    final extras = {
      for (final entry in extraByCategory.entries)
        entry.key: LinkedHashSet<String>.of(entry.value),
    };
    final values = extras.putIfAbsent(categoryId, LinkedHashSet.new);
    values.contains(value) ? values.remove(value) : values.add(value);
    if (values.isEmpty) extras.remove(categoryId);
    return copyWith(extraByCategory: extras);
  }

  CategoryFilter _copySingle(String categoryId, String? value) =>
      CategoryFilter._withExtras(
        main: categoryId == 'main' ? value : main,
        year: categoryId == 'year' ? value : year,
        duration: categoryId == 'duration' ? value : duration,
        month: categoryId == 'month' ? value : month,
        extraByCategory: extraByCategory,
        sort: sort,
        orderBy: orderBy,
      );

  CategoryFilter copyWith({
    Map<String, Set<String>>? extraByCategory,
    CategorySort? sort,
    String? orderBy,
  }) => CategoryFilter._withExtras(
    main: main,
    year: year,
    duration: duration,
    month: month,
    extraByCategory: extraByCategory ?? this.extraByCategory,
    sort: sort ?? this.sort,
    orderBy: orderBy ?? this.orderBy,
  );

  String toFilterBy(int type, List<CategoryFilterGroupOrder> groupOrder) {
    if (type < 0 || type > 4) {
      throw RangeError.range(type, 0, 4, 'type');
    }
    final extras = <String>{};
    for (final group in groupOrder) {
      final selected = extraByCategory[group.categoryId];
      if (selected == null) continue;
      for (final tagId in group.tagIds) {
        if (selected.contains(tagId)) extras.add(tagId);
      }
    }
    return [
      '$type',
      't',
      main ?? '',
      extras.join(','),
      year ?? '',
      duration ?? '',
      _serializedMonth,
    ].join(':');
  }

  String get _serializedMonth {
    final value = month;
    if (value == null) return '';
    final number = int.tryParse(value);
    return number != null && number >= 1 && number <= 9
        ? number.toString().padLeft(2, '0')
        : value;
  }
}

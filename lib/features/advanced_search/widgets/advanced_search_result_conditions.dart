import 'package:flutter/material.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';

/// 结果页顶部条件汇总：计数、清除全部与可删除的条件 chips。
class AdvancedSearchResultConditions extends StatelessWidget {
  const AdvancedSearchResultConditions({
    super.key,
    required this.query,
    required this.onChanged,
  });

  final AdvancedSearchQuery query;
  final ValueChanged<AdvancedSearchQuery> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chips = _buildChips();
    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('共 ${chips.length} 个条件', style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton(
                key: const Key('advanced-search-clear-all'),
                onPressed: () => onChanged(query.withoutNonTypeConditions()),
                child: const Text('清除全部'),
              ),
            ],
          ),
          Wrap(spacing: 8, runSpacing: 8, children: chips),
        ],
      ),
    );
  }

  List<Widget> _buildChips() {
    final chips = <Widget>[
      _chip(
        key: const Key('advanced-search-condition-type'),
        label: query.type.label,
      ),
    ];
    if (query.keywords.isNotEmpty) {
      chips.add(
        _chip(
          key: const Key('advanced-search-condition-keyword'),
          label: query.keywords.join(' '),
          onDeleted: () => onChanged(query.copyWith(keywords: const [])),
        ),
      );
    }
    if (query.releasedStart != null || query.releasedEnd != null) {
      final start = query.releasedStart == null
          ? '不限'
          : AdvancedSearchQuery.formatYearMonth(query.releasedStart!);
      final end = query.releasedEnd == null
          ? '不限'
          : AdvancedSearchQuery.formatYearMonth(query.releasedEnd!);
      chips.add(
        _chip(
          key: const Key('advanced-search-condition-released'),
          label: '发行 $start ~ $end',
          onDeleted: () =>
              onChanged(query.copyWith(releasedStart: null, releasedEnd: null)),
        ),
      );
    }
    if (query.scoreMin != null || query.scoreMax != null) {
      final min = query.scoreMin == null
          ? '不限'
          : AdvancedSearchQuery.formatScore(query.scoreMin!);
      final max = query.scoreMax == null
          ? '不限'
          : AdvancedSearchQuery.formatScore(query.scoreMax!);
      chips.add(
        _chip(
          key: const Key('advanced-search-condition-score'),
          label: '评分 $min ~ $max',
          onDeleted: () =>
              onChanged(query.copyWith(scoreMin: null, scoreMax: null)),
        ),
      );
    }
    if (query.actors.isNotEmpty) {
      final names = query.actors
          .map((item) => item.name)
          .where((name) => name.isNotEmpty)
          .toList(growable: false);
      chips.add(
        _chip(
          key: const Key('advanced-search-condition-actors'),
          label: names.isEmpty
              ? '演员 ${query.actors.length} 位'
              : '演员 ${names.join('、')}',
          onDeleted: () => onChanged(query.copyWith(actors: const [])),
        ),
      );
    }
    final singleEntities =
        <(Key, String, AdvancedSearchItem?, AdvancedSearchQuery Function())>[
          (
            const Key('advanced-search-condition-maker'),
            '片商',
            query.maker,
            () => query.copyWith(maker: null),
          ),
          (
            const Key('advanced-search-condition-series'),
            '系列',
            query.series,
            () => query.copyWith(series: null),
          ),
          (
            const Key('advanced-search-condition-director'),
            '导演',
            query.director,
            () => query.copyWith(director: null),
          ),
          (
            const Key('advanced-search-condition-publisher'),
            '发行商',
            query.publisher,
            () => query.copyWith(publisher: null),
          ),
        ];
    for (final (key, label, item, clear) in singleEntities) {
      if (item == null) continue;
      chips.add(
        _chip(
          key: key,
          label: item.name.isEmpty ? label : '$label ${item.name}',
          onDeleted: () => onChanged(clear()),
        ),
      );
    }
    if (query.tags.isNotEmpty) {
      final names = query.tags
          .map((item) => item.name)
          .where((name) => name.isNotEmpty)
          .toList(growable: false);
      chips.add(
        _chip(
          key: const Key('advanced-search-condition-tags'),
          label: names.isEmpty
              ? '类别 ${query.tags.length} 个'
              : '类别 ${names.join('、')}',
          onDeleted: () => onChanged(query.copyWith(tags: const [])),
        ),
      );
    }
    for (final condition in AdvancedSearchCondition.values) {
      if (!query.conditions.contains(condition)) continue;
      chips.add(
        _chip(
          key: Key('advanced-search-condition-${condition.param}'),
          label: condition.label,
          onDeleted: () => onChanged(
            query.copyWith(
              conditions: {
                for (final item in query.conditions)
                  if (item != condition) item,
              },
            ),
          ),
        ),
      );
    }
    return chips;
  }

  Widget _chip({
    required Key key,
    required String label,
    VoidCallback? onDeleted,
  }) {
    return Builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return Chip(
          key: key,
          label: Text(label),
          labelStyle: TextStyle(color: colors.onSecondaryContainer),
          backgroundColor: colors.secondaryContainer,
          side: BorderSide.none,
          deleteButtonTooltipMessage: onDeleted == null ? null : '删除',
          deleteIcon: onDeleted == null
              ? null
              : Icon(Icons.close, size: 18, color: colors.onSecondaryContainer),
          deleteIconColor: colors.onSecondaryContainer,
          onDeleted: onDeleted,
        );
      },
    );
  }
}

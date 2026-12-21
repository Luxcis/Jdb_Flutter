import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_picker_screen.dart';
import 'package:jade/features/advanced_search/screens/advanced_search_results_screen.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';
import 'package:jade/features/advanced_search/widgets/advanced_search_form_widgets.dart';
import 'package:jade/features/advanced_search/widgets/advanced_search_tag_sheet.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/router/routes.dart';

/// 高级检索条件编辑页。
class AdvancedSearchScreen extends StatefulWidget {
  const AdvancedSearchScreen({super.key, this.dataSource, this.initialQuery});

  final AdvancedSearchDataSource? dataSource;
  final AdvancedSearchQuery? initialQuery;

  @override
  State<AdvancedSearchScreen> createState() => _AdvancedSearchScreenState();
}

class _AdvancedSearchScreenState extends State<AdvancedSearchScreen> {
  late final AdvancedSearchDataSource _dataSource =
      widget.dataSource ?? AdvancedSearchService.resolve();
  late final TextEditingController _keywordController;
  late AdvancedSearchQuery _query;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery ?? const AdvancedSearchQuery();
    _keywordController = TextEditingController(text: _query.keywords.join(' '));
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  void _update(AdvancedSearchQuery query) => setState(() => _query = query);

  void _reset() {
    _keywordController.clear();
    setState(() => _query = const AdvancedSearchQuery());
  }

  Future<void> _submit() async {
    final keywords = AdvancedSearchQuery.splitKeywords(_keywordController.text);
    if (keywords.length > AdvancedSearchQuery.maxKeywords) {
      AppSnackBar.show(context, const SnackBar(content: Text('关键字最多 5 个')));
      return;
    }
    final query = _query.copyWith(keywords: keywords);
    setState(() => _query = query);
    await context.push(
      Uri(
        path: AppRoutes.advancedSearchResults,
        queryParameters: query.toRouteQuery(),
      ).toString(),
      extra: AdvancedSearchResultsArgs(
        query: query,
        onQueryChanged: _handleQueryChanged,
      ),
    );
    if (!mounted) return;
    _syncKeywordText();
    setState(() {});
  }

  /// 结果页删除条件时同步回表单。
  void _handleQueryChanged(AdvancedSearchQuery query) {
    if (!mounted) return;
    setState(() => _query = query);
    _syncKeywordText();
  }

  void _syncKeywordText() {
    final text = _query.keywords.join(' ');
    if (_keywordController.text != text) _keywordController.text = text;
  }

  Future<void> _openPicker(AdvancedSearchKind kind) async {
    final selected = switch (kind) {
      AdvancedSearchKind.actor => _query.actors,
      AdvancedSearchKind.maker => [?_query.maker],
      AdvancedSearchKind.series => [?_query.series],
      AdvancedSearchKind.director => [?_query.director],
      AdvancedSearchKind.publisher => [?_query.publisher],
    };
    final result = await context.push<List<AdvancedSearchItem>>(
      Uri(
        path: AppRoutes.advancedSearchPicker,
        queryParameters: {'kind': kind.value, 'type': '${_query.type.value}'},
      ).toString(),
      extra: AdvancedSearchPickerArgs(
        kind: kind,
        type: _query.type.value,
        selected: selected,
      ),
    );
    if (!mounted || result == null) return;
    final first = result.isEmpty ? null : result.first;
    setState(() {
      _query = switch (kind) {
        AdvancedSearchKind.actor => _query.copyWith(actors: result),
        AdvancedSearchKind.maker => _query.copyWith(maker: first),
        AdvancedSearchKind.series => _query.copyWith(series: first),
        AdvancedSearchKind.director => _query.copyWith(director: first),
        AdvancedSearchKind.publisher => _query.copyWith(publisher: first),
      };
    });
  }

  Future<void> _openTags() async {
    final result = await showAdvancedSearchTagSheet(
      context,
      dataSource: _dataSource,
      type: _query.type.value,
      selected: _query.tags,
    );
    if (!mounted || result == null) return;
    setState(() => _query = _query.copyWith(tags: result));
  }

  Future<void> _pickReleased({required bool start}) async {
    final current = start ? _query.releasedStart : _query.releasedEnd;
    final selection = await showAdvancedSearchYearMonthSheet(
      context,
      title: start ? '发行日期起' : '发行日期迄',
      initial: current,
    );
    if (!mounted || selection == null) return;
    setState(() {
      _query = start
          ? _query.copyWith(releasedStart: selection.value)
          : _query.copyWith(releasedEnd: selection.value);
    });
  }

  Future<void> _pickScore({required bool min}) async {
    final current = min ? _query.scoreMin : _query.scoreMax;
    final selection = await showAdvancedSearchScoreSheet(
      context,
      title: min ? '最低评分' : '最高评分',
      initial: current,
    );
    if (!mounted || selection == null) return;
    setState(() {
      _query = min
          ? _query.copyWith(scoreMin: selection.value)
          : _query.copyWith(scoreMax: selection.value);
    });
  }

  String get _actorsText {
    if (_query.actors.isEmpty) return '不限';
    final names = _query.actors
        .map((item) => item.name)
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    return names.isEmpty ? '${_query.actors.length} 位' : names.join('、');
  }

  String _singleText(AdvancedSearchItem? item) =>
      item == null || item.name.isEmpty ? '不限' : item.name;

  String get _releasedStartText => _query.releasedStart == null
      ? '不限'
      : AdvancedSearchQuery.formatYearMonth(_query.releasedStart!);

  String get _releasedEndText => _query.releasedEnd == null
      ? '不限'
      : AdvancedSearchQuery.formatYearMonth(_query.releasedEnd!);

  String get _scoreMinText => _query.scoreMin == null
      ? '不限'
      : AdvancedSearchQuery.formatScore(_query.scoreMin!);

  String get _scoreMaxText => _query.scoreMax == null
      ? '不限'
      : AdvancedSearchQuery.formatScore(_query.scoreMax!);

  void _toggleCondition(AdvancedSearchCondition condition) {
    final conditions = {..._query.conditions};
    if (!conditions.remove(condition)) conditions.add(condition);
    _update(_query.copyWith(conditions: conditions));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('高级检索'),
        actions: [TextButton(onPressed: _reset, child: const Text('重置'))],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          AdvancedSearchSection(
            title: '基本',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in AdvancedSearchType.values)
                      ChoiceChip(
                        key: Key('advanced-search-type-${type.value}'),
                        label: Text(type.label),
                        selected: _query.type == type,
                        showCheckmark: false,
                        onSelected: (_) => _update(_query.copyWith(type: type)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('advanced-search-keyword'),
                  controller: _keywordController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_submit()),
                  decoration: InputDecoration(
                    hintText: '关键字（空格分隔，最多 5 个）',
                    filled: true,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Text('关键字符合'),
                    const Spacer(),
                    SegmentedButton<AdvancedSearchMatchMode>(
                      segments: [
                        for (final mode in AdvancedSearchMatchMode.values)
                          ButtonSegment(value: mode, label: Text(mode.label)),
                      ],
                      selected: {_query.matchMode},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) =>
                          _update(_query.copyWith(matchMode: selection.first)),
                    ),
                  ],
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-released-start'),
                  label: '发行日期起',
                  value: _releasedStartText,
                  active: _query.releasedStart != null,
                  onTap: () => _pickReleased(start: true),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-released-end'),
                  label: '发行日期迄',
                  value: _releasedEndText,
                  active: _query.releasedEnd != null,
                  onTap: () => _pickReleased(start: false),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-score-min'),
                  label: '最低评分',
                  value: _scoreMinText,
                  active: _query.scoreMin != null,
                  onTap: () => _pickScore(min: true),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-score-max'),
                  label: '最高评分',
                  value: _scoreMaxText,
                  active: _query.scoreMax != null,
                  onTap: () => _pickScore(min: false),
                ),
              ],
            ),
          ),
          const Divider(height: 16, thickness: 1),
          AdvancedSearchSection(
            title: '人物与厂商',
            child: Column(
              children: [
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-actor'),
                  label: '演员',
                  secondaryLabel: '可多选',
                  value: _actorsText,
                  active: _query.actors.isNotEmpty,
                  onTap: () => _openPicker(AdvancedSearchKind.actor),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-maker'),
                  label: '片商 / 卖家',
                  value: _singleText(_query.maker),
                  active: _query.maker != null,
                  onTap: () => _openPicker(AdvancedSearchKind.maker),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-series'),
                  label: '系列',
                  value: _singleText(_query.series),
                  active: _query.series != null,
                  onTap: () => _openPicker(AdvancedSearchKind.series),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-director'),
                  label: '导演',
                  value: _singleText(_query.director),
                  active: _query.director != null,
                  onTap: () => _openPicker(AdvancedSearchKind.director),
                ),
                AdvancedSearchValueRow(
                  key: const Key('advanced-search-row-publisher'),
                  label: '发行商',
                  value: _singleText(_query.publisher),
                  active: _query.publisher != null,
                  onTap: () => _openPicker(AdvancedSearchKind.publisher),
                ),
              ],
            ),
          ),
          const Divider(height: 16, thickness: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: InkWell(
              key: const Key('advanced-search-tags-entry'),
              onTap: _openTags,
              child: Row(
                children: [
                  Text(
                    '类别',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '可多选',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _query.tags.isEmpty
                ? Text(
                    '点选类别，可多选',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in _query.tags)
                        InputChip(
                          label: Text(tag.name),
                          labelStyle: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          backgroundColor: Colors.transparent,
                          deleteIconColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          onDeleted: () => _update(
                            _query.copyWith(
                              tags: [
                                for (final item in _query.tags)
                                  if (item.id != tag.id) item,
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 16, thickness: 1),
          AdvancedSearchSection(
            title: '条件',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final condition in AdvancedSearchCondition.values)
                  FilterChip(
                    key: Key('advanced-search-condition-${condition.param}'),
                    label: Text(condition.label),
                    selected: _query.conditions.contains(condition),
                    showCheckmark: false,
                    onSelected: (_) => _toggleCondition(condition),
                  ),
              ],
            ),
          ),
          const Divider(height: 16, thickness: 1),
          AdvancedSearchSection(
            title: '排序',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sort in AdvancedSearchSort.values)
                  ChoiceChip(
                    key: Key('advanced-search-sort-${sort.value}'),
                    label: Text(sort.label),
                    selected: _query.sort == sort,
                    showCheckmark: false,
                    onSelected: (_) => _update(_query.copyWith(sort: sort)),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          height: 48,
          child: FilledButton(
            key: const Key('advanced-search-submit'),
            onPressed: _submit,
            child: const Text('搜索'),
          ),
        ),
      ),
    );
  }
}

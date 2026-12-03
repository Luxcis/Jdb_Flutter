import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jade/features/categories/models/category_filter.dart';
import 'package:jade/features/categories/models/category_tag.dart';
import 'package:jade/features/categories/services/category_tab_controller.dart';

class CategoryFilterSheet extends StatefulWidget {
  const CategoryFilterSheet({
    super.key,
    required this.controller,
    this.listScrollController,
  });

  final CategoryTabController controller;

  /// 筛选列表的滚动控制器；由打开方持有，可在收起再展开时恢复位置。
  final ScrollController? listScrollController;

  @override
  State<CategoryFilterSheet> createState() => _CategoryFilterSheetState();
}

class _CategoryFilterSheetState extends State<CategoryFilterSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  /// 达到选择上限后的面板内提示，下一次成功切换后消失。
  bool _limitReached = false;

  CategoryTabController get controller => widget.controller;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 按搜索词过滤分组；保留原分组与组内标签顺序。
  List<CategoryTagGroup> _filteredGroups() {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return controller.groups;
    return [
      for (final group in controller.groups)
        if (group.tags.any((tag) => tag.name.toLowerCase().contains(needle)))
          CategoryTagGroup(
            category: group.category,
            categoryId: group.categoryId,
            tags: [
              for (final tag in group.tags)
                if (tag.name.toLowerCase().contains(needle)) tag,
            ],
          ),
    ];
  }

  /// 当前已选标签（按分组与组内顺序），用于已选区展示与单个取消。
  List<({String categoryId, CategoryTagItem tag})> _selectedTags() {
    final result = <({String categoryId, CategoryTagItem tag})>[];
    for (final group in controller.groups) {
      final selected = controller.filter.selectedValues(group.categoryId);
      for (final tag in group.tags) {
        if (selected.contains(tag.id)) {
          result.add((categoryId: group.categoryId, tag: tag));
        }
      }
    }
    return result;
  }

  void _toggle(String categoryId, String value) {
    if (!controller.canToggleFilter(categoryId, value)) {
      setState(() => _limitReached = true);
      return;
    }
    setState(() => _limitReached = false);
    unawaited(controller.toggleFilter(categoryId, value));
  }

  void _reset() {
    setState(() => _limitReached = false);
    unawaited(controller.resetFilters());
  }

  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final hasGroups = controller.groups.isNotEmpty;
        final groups = _filteredGroups();
        final selectedTags = _selectedTags();
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Text('筛选', style: theme.textTheme.titleLarge),
                    const Spacer(),
                    PopupMenuButton<CategorySort>(
                      key: const Key('category-sort-menu'),
                      initialValue: controller.filter.sort,
                      onSelected: controller.changeSort,
                      itemBuilder: (_) => [
                        for (final sort in CategorySort.values)
                          PopupMenuItem(value: sort, child: Text(sort.label)),
                      ],
                      child: Text(controller.filter.sort.label),
                    ),
                    if (controller.filter.sort == CategorySort.release)
                      IconButton(
                        key: const Key('category-order-toggle'),
                        tooltip: controller.filter.orderBy == 'desc'
                            ? '降序'
                            : '升序',
                        onPressed: controller.toggleOrder,
                        icon: Icon(
                          controller.filter.orderBy == 'desc'
                              ? Icons.south
                              : Icons.north,
                        ),
                      ),
                  ],
                ),
              ),
              if (hasGroups)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    key: const Key('category-filter-search-field'),
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: '搜索类别',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              key: const Key('category-filter-search-clear'),
                              tooltip: '清除',
                              icon: const Icon(Icons.clear),
                              onPressed: _clearSearch,
                            ),
                      isDense: true,
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              if (selectedTags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          key: const Key('category-filter-selected'),
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final entry in selectedTags)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InputChip(
                                    key: Key(
                                      'category-filter-selected-'
                                      '${entry.categoryId}-${entry.tag.id}',
                                    ),
                                    label: Text(entry.tag.name),
                                    labelStyle: TextStyle(
                                      color: theme.colorScheme.onPrimary,
                                    ),
                                    backgroundColor: theme.colorScheme.primary,
                                    deleteIconColor:
                                        theme.colorScheme.onPrimary,
                                    onDeleted: () => _toggle(
                                      entry.categoryId,
                                      entry.tag.id,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('category-filter-reset'),
                        onPressed: _reset,
                        child: const Text('重置'),
                      ),
                    ],
                  ),
                ),
              if (_limitReached)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '最多选 ${CategoryFilter.maxSelectedTags} 个类别',
                      key: const Key('category-filter-limit-notice'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: _FilterBody(
                  controller: controller,
                  groups: groups,
                  onToggle: _toggle,
                  scrollController: widget.listScrollController,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FilterBody extends StatelessWidget {
  const _FilterBody({
    required this.controller,
    required this.groups,
    required this.onToggle,
    this.scrollController,
  });

  final CategoryTabController controller;
  final List<CategoryTagGroup> groups;
  final void Function(String categoryId, String value) onToggle;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    if (controller.tagsLoading && controller.groups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (controller.tagsError != null && controller.groups.isEmpty) {
      return Center(
        child: TextButton.icon(
          onPressed: controller.retryTags,
          icon: const Icon(Icons.refresh),
          label: const Text('筛选内容加载失败，点击重试'),
        ),
      );
    }
    if (controller.groups.isEmpty) {
      return const Center(
        key: Key('category-filter-empty'),
        child: Text('暂无筛选项'),
      );
    }
    if (groups.isEmpty) {
      return const Center(
        key: Key('category-filter-search-empty'),
        child: Text('未找到匹配的类别'),
      );
    }
    return ListView.separated(
      key: const Key('category-filter-list'),
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final group = groups[index];
        final selected = controller.filter.selectedValues(group.categoryId);
        return Row(
          key: Key('category-filter-group-${group.categoryId}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(group.category),
              ),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in group.tags)
                    FilterChip(
                      key: Key(
                        'category-filter-${group.categoryId}-${item.id}',
                      ),
                      label: Text(item.name),
                      selected: selected.contains(item.id),
                      onSelected: (_) => onToggle(group.categoryId, item.id),
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

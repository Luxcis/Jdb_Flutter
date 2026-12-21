import 'package:flutter/material.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';

/// 打开类别多选弹层；返回 null 表示取消，返回列表表示确认后的选择。
Future<List<AdvancedSearchTagItem>?> showAdvancedSearchTagSheet(
  BuildContext context, {
  required AdvancedSearchDataSource dataSource,
  required int type,
  required List<AdvancedSearchTagItem> selected,
}) {
  return showModalBottomSheet<List<AdvancedSearchTagItem>>(
    context: context,
    isScrollControlled: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.85,
      child: _TagSheet(dataSource: dataSource, type: type, selected: selected),
    ),
  );
}

class _TagSheet extends StatefulWidget {
  const _TagSheet({
    required this.dataSource,
    required this.type,
    required this.selected,
  });

  final AdvancedSearchDataSource dataSource;
  final int type;
  final List<AdvancedSearchTagItem> selected;

  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  late final List<AdvancedSearchTagItem> _draft = List.of(widget.selected);
  final _searchController = TextEditingController();
  String _query = '';
  List<AdvancedSearchTagGroup> _groups = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final groups = await widget.dataSource.getTags(type: widget.type);
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  bool _isSelected(AdvancedSearchTagItem item) =>
      _draft.any((selected) => selected.id == item.id);

  /// 按搜索词过滤分组；保留原分组与组内标签顺序。
  List<AdvancedSearchTagGroup> _filteredGroups() {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) return _groups;
    return [
      for (final group in _groups)
        if (group.tags.any((tag) => tag.name.toLowerCase().contains(needle)))
          AdvancedSearchTagGroup(
            category: group.category,
            categoryId: group.categoryId,
            tags: [
              for (final tag in group.tags)
                if (tag.name.toLowerCase().contains(needle)) tag,
            ],
          ),
    ];
  }

  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _query = '';
    });
  }

  void _toggle(AdvancedSearchTagItem item) {
    setState(() {
      final index = _draft.indexWhere((selected) => selected.id == item.id);
      if (index >= 0) {
        _draft.removeAt(index);
        return;
      }
      if (_draft.length >= AdvancedSearchQuery.maxTags) {
        AppSnackBar.show(context, const SnackBar(content: Text('最多选 6 个类别')));
        return;
      }
      _draft.add(item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Text('类别', style: theme.textTheme.titleLarge),
                  const SizedBox(width: 8),
                  Text(
                    '可多选',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_draft),
                    child: const Text('完成'),
                  ),
                ],
              ),
            ),
            if (!_loading && _error == null && _groups.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  key: const Key('advanced-search-tag-search-field'),
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: '搜索类别',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('advanced-search-tag-search-clear'),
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
            if (_draft.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        key: const Key('advanced-search-tag-selected'),
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final item in _draft)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InputChip(
                                  key: Key(
                                    'advanced-search-tag-selected-${item.id}',
                                  ),
                                  label: Text(item.name),
                                  labelStyle: TextStyle(
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                  backgroundColor: theme.colorScheme.primary,
                                  deleteIconColor: theme.colorScheme.onPrimary,
                                  onDeleted: () => _toggle(item),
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
                      key: const Key('advanced-search-tag-reset'),
                      onPressed: () => setState(_draft.clear),
                      child: const Text('重置'),
                    ),
                  ],
                ),
              ),
            Expanded(child: _buildBody(theme)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _groups.isEmpty) {
      return Center(
        child: TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: Text('${userFacingErrorMessage(_error!)}，点击重试'),
        ),
      );
    }
    if (_groups.isEmpty) {
      return const Center(child: Text('暂无类别'));
    }
    final groups = _filteredGroups();
    if (groups.isEmpty) {
      return const Center(
        key: Key('advanced-search-tag-search-empty'),
        child: Text('未找到匹配的类别'),
      );
    }
    return ListView.separated(
      key: const Key('advanced-search-tag-list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final group = groups[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              group.category,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in group.tags)
                  FilterChip(
                    label: Text(item.name),
                    selected: _isSelected(item),
                    showCheckmark: false,
                    onSelected: (_) => _toggle(item),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

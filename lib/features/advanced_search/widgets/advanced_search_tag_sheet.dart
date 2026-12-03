import 'package:flutter/material.dart';
import 'package:jade/core/utils/user_facing_error.dart';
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
  List<AdvancedSearchTagGroup> _groups = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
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

  void _toggle(AdvancedSearchTagItem item) {
    setState(() {
      final index = _draft.indexWhere((selected) => selected.id == item.id);
      if (index >= 0) {
        _draft.removeAt(index);
        return;
      }
      if (_draft.length >= AdvancedSearchQuery.maxTags) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('最多选 6 个类别')));
        return;
      }
      _draft.add(item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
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
          Expanded(child: _buildBody(theme)),
        ],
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
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _groups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final group = _groups[index];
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

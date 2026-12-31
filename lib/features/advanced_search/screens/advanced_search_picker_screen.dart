import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/cached_image.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';

/// 从表单页传入联想选择页的参数。
class AdvancedSearchPickerArgs {
  const AdvancedSearchPickerArgs({
    required this.kind,
    required this.type,
    this.selected = const [],
  });

  final AdvancedSearchKind kind;
  final int type;
  final List<AdvancedSearchItem> selected;
}

/// 演员/片商/系列/导演/发行商共用的联想选择页。
class AdvancedSearchPickerScreen extends StatefulWidget {
  const AdvancedSearchPickerScreen({
    super.key,
    required this.kind,
    required this.type,
    this.selected = const [],
    this.dataSource,
  });

  final AdvancedSearchKind kind;
  final int type;
  final List<AdvancedSearchItem> selected;
  final AdvancedSearchDataSource? dataSource;

  @override
  State<AdvancedSearchPickerScreen> createState() =>
      _AdvancedSearchPickerScreenState();
}

class _AdvancedSearchPickerScreenState
    extends State<AdvancedSearchPickerScreen> {
  static const _initialHint = '输入名称后搜索';

  final _controller = TextEditingController();
  late final AdvancedSearchDataSource _dataSource =
      widget.dataSource ?? AdvancedSearchService.resolve();
  late final List<AdvancedSearchItem> _selected = List.of(widget.selected);
  List<AdvancedSearchItem> _items = const [];
  CancelToken? _cancelToken;
  bool _loading = false;
  Object? _error;
  String? _message = _initialHint;

  @override
  void dispose() {
    _cancelToken?.cancel('dispose');
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      _cancelCurrent();
      setState(() {
        _items = const [];
        _error = null;
        _loading = false;
        _message = _initialHint;
      });
      return;
    }
    if (query.length < widget.kind.minQueryLength) {
      _cancelCurrent();
      setState(() {
        _items = const [];
        _error = null;
        _loading = false;
        _message = '请至少输入 ${widget.kind.minQueryLength} 个字符';
      });
      return;
    }
    _cancelCurrent();
    final token = CancelToken();
    _cancelToken = token;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final items = await _dataSource.suggest(
        kind: widget.kind,
        query: query,
        type: widget.type,
        cancelToken: token,
      );
      if (!mounted || token.isCancelled) return;
      if (items.isEmpty) {
        setState(() {
          _items = items;
          _loading = false;
          _message = '未找到结果';
        });
      } else {
        setState(() {
          _items = items;
          _loading = false;
          _message = null;
        });
      }
    } catch (error) {
      if (!mounted ||
          token.isCancelled ||
          (error is DioException && CancelToken.isCancel(error))) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _cancelCurrent() {
    _cancelToken?.cancel('new search');
    _cancelToken = null;
  }

  void _toggle(AdvancedSearchItem item) {
    final index = _selected.indexWhere((selected) => selected.id == item.id);
    if (index >= 0) {
      setState(() => _selected.removeAt(index));
      // 单值实体：点击已选项即清除并返回表单。
      if (!widget.kind.multiSelect) _done();
      return;
    }
    if (widget.kind.multiSelect) {
      if (_selected.length >= AdvancedSearchQuery.maxActors) {
        AppSnackBar.show(context, const SnackBar(content: Text('最多选 6 位演员')));
        return;
      }
      setState(() => _selected.add(item));
      return;
    }
    setState(
      () => _selected
        ..clear()
        ..add(item),
    );
    // 单值实体：点击结果即自动确认并返回表单。
    _done();
  }

  void _remove(AdvancedSearchItem item) {
    setState(() => _selected.removeWhere((selected) => selected.id == item.id));
  }

  void _done() {
    context.pop<List<AdvancedSearchItem>>(List.unmodifiable(_selected));
  }

  bool _isSelected(AdvancedSearchItem item) =>
      _selected.any((selected) => selected.id == item.id);

  String _subtitle(AdvancedSearchItem item) {
    final otherName = item.otherName?.trim();
    final count = '${item.videosCount} 部';
    if (otherName == null || otherName.isEmpty) return count;
    return '$otherName，$count';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => unawaited(_search()),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: '搜索${widget.kind.label}',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清除',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_controller.clear),
                  ),
            isDense: true,
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: _search, child: const Text('搜索')),
          TextButton(onPressed: _done, child: const Text('完成')),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('已选 ${_selected.length}'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in _selected)
                        InputChip(
                          label: Text(item.name),
                          labelStyle: TextStyle(
                            color: theme.colorScheme.onPrimary,
                          ),
                          backgroundColor: theme.colorScheme.primary,
                          deleteIconColor: theme.colorScheme.onPrimary,
                          onDeleted: () => _remove(item),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(child: _buildResults(theme)),
        ],
      ),
    );
  }

  Widget _buildResults(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error case final error?) {
      return ErrorRetryWidget(
        message: userFacingErrorMessage(error),
        onRetry: _search,
      );
    }
    final message = _message;
    if (message != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = _items[index];
        final selected = _isSelected(item);
        return ListTile(
          leading: widget.kind == AdvancedSearchKind.actor
              ? ClipOval(
                  child: SizedBox.square(
                    dimension: 40,
                    child: CachedImage(
                      item.avatarUrl ?? '',
                      fit: BoxFit.cover,
                      memCacheWidth: 80,
                      fallbackAsset: 'assets/images/actor_unknow_200x200.jpg',
                    ),
                  ),
                )
              : null,
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            _subtitle(item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          // 单值实体点击即返回，不需要右侧选中框；演员多选保留选中指示。
          trailing: widget.kind.multiSelect
              ? Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                )
              : null,
          onTap: () => _toggle(item),
        );
      },
    );
  }
}

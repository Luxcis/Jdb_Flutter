import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/core/widgets/movie_grid_view.dart';
import 'package:jade/core/widgets/pagination_controller.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';
import 'package:jade/features/advanced_search/widgets/advanced_search_result_conditions.dart';

/// 从表单页传入结果页的参数（含显示名称与条件变更回调）。
class AdvancedSearchResultsArgs {
  const AdvancedSearchResultsArgs({required this.query, this.onQueryChanged});

  final AdvancedSearchQuery query;
  final ValueChanged<AdvancedSearchQuery>? onQueryChanged;
}

/// 高级检索结果页：条件汇总 chips 可删除并实时重搜。
class AdvancedSearchResultsScreen extends StatefulWidget {
  const AdvancedSearchResultsScreen({
    super.key,
    required this.query,
    this.onQueryChanged,
    this.dataSource,
  });

  final AdvancedSearchQuery query;
  final ValueChanged<AdvancedSearchQuery>? onQueryChanged;
  final AdvancedSearchDataSource? dataSource;

  @override
  State<AdvancedSearchResultsScreen> createState() =>
      _AdvancedSearchResultsScreenState();
}

class _AdvancedSearchResultsScreenState
    extends State<AdvancedSearchResultsScreen> {
  late final AdvancedSearchDataSource _dataSource =
      widget.dataSource ?? AdvancedSearchService.resolve();
  late AdvancedSearchQuery _query;
  late final PaginationController<MovieSummary> _controller;

  @override
  void initState() {
    super.initState();
    _query = widget.query;
    _controller = PaginationController<MovieSummary>(fetch: _fetchPage)
      ..fetchMore();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<PagedResult<MovieSummary>> _fetchPage(int page) =>
      _dataSource.searchMovies(_query, page: page);

  void _applyQuery(AdvancedSearchQuery query) {
    setState(() => _query = query);
    widget.onQueryChanged?.call(query);
    if (!query.hasNonTypeConditions) {
      // 除影片类型外的条件已全部删除：不再请求，直接退回表单页。
      if (context.canPop()) context.pop();
      return;
    }
    unawaited(_controller.reloadWith(_fetchPage));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('检索结果'),
        actions: [
          TextButton(
            key: const Key('advanced-search-edit'),
            onPressed: () {
              if (context.canPop()) context.pop();
            },
            child: const Text('修改'),
          ),
        ],
      ),
      body: Column(
        children: [
          AdvancedSearchResultConditions(query: _query, onChanged: _applyQuery),
          Expanded(
            child: MovieGridView(
              controller: _controller,
              scrollToTopOnReload: true,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/core/widgets/movie_grid_view.dart';
import 'package:jade/core/widgets/pagination_controller.dart';
import 'package:jade/core/widgets/sort_select.dart';
import 'package:jade/features/home/services/latest_movies_service.dart';

class LatestTypeTab extends StatefulWidget {
  const LatestTypeTab({
    super.key,
    required this.type,
    required this.defaultFilter,
    this.includeCrackPlay = false,
    this.dataSource,
  });

  final String type;
  final String defaultFilter;

  /// 是否显示「LTX可播放」筛选项（仅「最新影片」页启用）。
  final bool includeCrackPlay;
  final LatestMoviesDataSource? dataSource;

  @override
  State<LatestTypeTab> createState() => _LatestTypeTabState();
}

class _LatestTypeTabState extends State<LatestTypeTab>
    with AutomaticKeepAliveClientMixin {
  static const _baseFilterOptions = <({String label, String value})>[
    (label: '全部', value: 'all'),
    (label: '可播放', value: 'can_play'),
    (label: '含磁链', value: 'magnets'),
    (label: '含字幕', value: 'subtitle'),
  ];
  static const _crackPlayFilterOption = (label: 'LTX可播放', value: 'crack_play');
  static const _sortOptions = [
    (label: '发布日期', value: 'release'),
    (label: '更新时间', value: 'update'),
  ];

  late final LatestMoviesDataSource _source;
  late final PaginationController<MovieSummary> _controller;
  late String _filter;
  var _sort = 'update';

  bool get _filterIsAll => _filter == 'all';

  List<({String label, String value})> get _filterOptions =>
      widget.includeCrackPlay
      ? [
          _baseFilterOptions[0],
          _baseFilterOptions[1],
          _crackPlayFilterOption,
          _baseFilterOptions[2],
          _baseFilterOptions[3],
        ]
      : _baseFilterOptions;

  @override
  void initState() {
    super.initState();
    _source = widget.dataSource ?? defaultLatestMoviesDataSource();
    _filter = widget.defaultFilter;
    _controller = PaginationController<MovieSummary>(fetch: _fetchPage);
    unawaited(_controller.fetchMore());
  }

  Future<PagedResult<MovieSummary>> _fetchPage(int page) => _source.getMovies(
    type: widget.type,
    filterBy: _filter,
    sortBy: _filterIsAll ? 'release' : _sort,
    page: page,
  );

  void _changeFilter(String value) {
    if (value == _filter) return;
    setState(() => _filter = value);
    _controller.reloadWith(_fetchPage);
  }

  void _changeSort(String? value) {
    if (value == null || value == _sort) return;
    setState(() => _sort = value);
    _controller.reloadWith(_fetchPage);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: const Key('latest-tab-filter'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 6,
                    children: [
                      for (final option in _filterOptions)
                        ChoiceChip(
                          label: Text(option.label),
                          selected: option.value == _filter,
                          onSelected: (_) => _changeFilter(option.value),
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SortSelect<String>(
                key: const Key('latest-tab-sort'),
                compact: true,
                options: _sortOptions,
                value: _filterIsAll ? 'release' : _sort,
                onChanged: _filterIsAll ? null : _changeSort,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(child: MovieGridView(controller: _controller)),
      ],
    );
  }
}

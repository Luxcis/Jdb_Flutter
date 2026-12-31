import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/movie_list_tile.dart';
import 'package:jade/core/widgets/pagination_controller.dart';
import 'package:jade/features/rankings/models/top250_filter.dart';
import 'package:jade/features/rankings/services/ranking_service.dart';
import 'package:jade/features/rankings/widgets/rank_tabs.dart';

/// Top250 排行榜 Tab：含筛选、下拉刷新与无限滚动。
///
/// 登录态不在此判断：未登录进入时直接请求，接口鉴权错误由统一鉴权
/// 自动跳转登录页。
class Top250Tab extends StatefulWidget {
  const Top250Tab({super.key, required this.filter});

  final Top250Filter filter;

  @override
  State<Top250Tab> createState() => _Top250TabState();
}

class _Top250TabState extends State<Top250Tab>
    with AutomaticKeepAliveClientMixin {
  static const _pageSize = 50;
  static const _maxRank = 250;

  late final PaginationController<MovieSummary> _controller =
      PaginationController(fetch: _fetchPage);

  @override
  void initState() {
    super.initState();
    _controller.fetchMore();
  }

  Future<PagedResult<MovieSummary>> _fetchPage(int page) async {
    final service = RankingService.tryCreate();
    if (service == null) return emptyMoviePage(page: page);
    final requestStartRank = widget.filter.startRank + (page - 1) * _pageSize;
    final result = await service.getTop250(
      startRank: requestStartRank,
      type: widget.filter.type,
      typeValue: widget.filter.typeValue,
      ignoreWatched: widget.filter.ignoreWatched,
      limit: _pageSize,
    );
    // 开启「未标看过」后服务端会剔除已看影片，单页条目可能不足 _pageSize，
    // 不能按「不足一页」判断末页；改按 start_rank 上限收敛：
    // 下一批起始名次超过 250 或本页为空即结束，保证不会无限请求。
    final nextStartRank = requestStartRank + _pageSize;
    final exhausted = result.items.isEmpty || nextStartRank > _maxRank;
    return PagedResult(
      items: result.items,
      currentPage: page,
      totalPages: exhausted ? page : page + 1,
      total: _maxRank - widget.filter.startRank + 1,
    );
  }

  @override
  void didUpdateWidget(covariant Top250Tab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter.type != widget.filter.type ||
        oldWidget.filter.typeValue != widget.filter.typeValue ||
        oldWidget.filter.startRank != widget.filter.startRank ||
        oldWidget.filter.ignoreWatched != widget.filter.ignoreWatched) {
      _controller.reloadWith(_fetchPage);
    }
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
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final phase = _controller.phase;
        switch (phase) {
          case PaginationPhase.initialError:
            return ErrorRetryWidget(
              message: userFacingErrorMessage(_controller.error!),
              onRetry: _controller.refresh,
            );
          case PaginationPhase.initialLoading:
            return const Center(child: CircularProgressIndicator());
          case PaginationPhase.empty:
          case PaginationPhase.content:
          case PaginationPhase.loadingMore:
          case PaginationPhase.refreshing:
          case PaginationPhase.loadMoreError:
            break;
        }
        final showFooter =
            phase == PaginationPhase.loadingMore ||
            phase == PaginationPhase.loadMoreError;
        return RefreshIndicator(
          onRefresh: () => _controller.refresh(preserveItems: true),
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollEndNotification &&
                      notification.metrics.extentAfter < 200 &&
                      _controller.error == null) {
                    _controller.fetchMore();
                  }
                  return false;
                },
                child: ListView.builder(
                  key: const Key('top250-list'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: _controller.items.length + (showFooter ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _controller.items.length) {
                      if (phase == PaginationPhase.loadingMore) {
                        return const Padding(
                          key: Key('top250-loading-more'),
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      return Top250LoadMoreError(
                        onRetry: _controller.fetchMore,
                      );
                    }
                    final movie = _controller.items[index];
                    return MovieListTile(
                      movie: movie,
                      rank: movie.ranking ?? widget.filter.startRank + index,
                      onTap: () => context.push('/movie/${movie.id}'),
                    );
                  },
                ),
              ),
              if (phase == PaginationPhase.refreshing)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(key: Key('top250-refreshing')),
                ),
            ],
          ),
        );
      },
    );
  }
}

class Top250LoadMoreError extends StatelessWidget {
  const Top250LoadMoreError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton.icon(
        key: const Key('top250-load-more-retry'),
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('加载失败，点击重试'),
      ),
    );
  }
}

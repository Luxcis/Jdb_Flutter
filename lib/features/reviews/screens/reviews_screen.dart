import 'package:flutter/material.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/core/models/review.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/empty_state.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/pagination_controller.dart';
import 'package:jade/core/widgets/review_tile.dart';
import 'package:jade/features/reviews/models/review_period.dart';
import 'package:jade/features/reviews/services/reviews_service.dart';

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen>
    with TickerProviderStateMixin {
  static const tabs = ['随机', '最新', '上周热评', '月度热评', '季度热评', '年度热评', '全部'];
  static const periods = [
    ReviewPeriod.latest,
    ReviewPeriod.weekly,
    ReviewPeriod.monthly,
    ReviewPeriod.quarterly,
    ReviewPeriod.yearly,
    ReviewPeriod.all,
  ];

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    // 「随机」保持在第一位，但默认选中「最新」（索引 1）。
    _tabController = TabController(
      length: tabs.length,
      vsync: this,
      initialIndex: 1,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('看短评'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: [for (final tab in tabs) Tab(text: tab)],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // 随机短评：接口无查询参数、无分页，单次返回一整批。
          const _ReviewList(),
          for (final period in periods) _ReviewList(period: period),
        ],
      ),
    );
  }
}

class _ReviewList extends StatefulWidget {
  const _ReviewList({this.period});

  /// 为 null 时表示「随机」Tab，走 discover 一批式接口。
  final ReviewPeriod? period;

  @override
  State<_ReviewList> createState() => _ReviewListState();
}

class _ReviewListState extends State<_ReviewList>
    with AutomaticKeepAliveClientMixin {
  late final PaginationController<Review> _controller = PaginationController(
    fetch: _fetchPage,
  );

  bool get _isDiscover => widget.period == null;

  String get _listKey =>
      _isDiscover ? 'discover-reviews' : 'hot-reviews-${widget.period!.value}';

  Future<PagedResult<Review>> _fetchPage(int page) async {
    final service = ReviewsService.tryCreate();
    if (service == null) {
      throw StateError('网络客户端未初始化');
    }
    try {
      if (_isDiscover) {
        final items = await service.getDiscoverReviews();
        // 接口固定返回一整批，无分页：始终视为单页，避免触底追加。
        return PagedResult(
          items: items,
          currentPage: 1,
          totalPages: 1,
          total: items.length,
        );
      }
      return await service.getHotReviews(period: widget.period!, page: page);
    } catch (error, stackTrace) {
      debugPrint(
        'reviews load failed (${widget.period?.value ?? 'discover'}): '
        '$error\n$stackTrace',
      );
      rethrow;
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller.fetchMore();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.error != null && _controller.items.isEmpty) {
          return ErrorRetryWidget(
            message: userFacingErrorMessage(_controller.error!),
            onRetry: _controller.refresh,
          );
        }
        if (_controller.isLoading && _controller.items.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_controller.items.isEmpty) {
          return const EmptyState(message: '暂无短评');
        }
        final showFooter = _controller.isLoading || _controller.error != null;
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
                child: ListView.separated(
                  key: Key(_listKey),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: _controller.items.length + (showFooter ? 1 : 0),
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, indent: 16, endIndent: 16),
                  itemBuilder: (context, index) {
                    if (index == _controller.items.length) {
                      if (_controller.isLoading) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      return Center(
                        child: TextButton.icon(
                          onPressed: _controller.fetchMore,
                          icon: const Icon(Icons.refresh),
                          label: const Text('加载失败，点击重试'),
                        ),
                      );
                    }
                    return ReviewTile(review: _controller.items[index]);
                  },
                ),
              ),
              if (_controller.isRefreshing)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    key: Key('reviews-refreshing'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

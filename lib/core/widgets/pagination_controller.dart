import 'package:flutter/foundation.dart';
import 'package:jade/core/models/paged_result.dart';

typedef PageFetcher<T> = Future<PagedResult<T>> Function(int page);

/// 分页列表当前呈现阶段。
///
/// 由 [PaginationController] 内部字段派生，是列表视图判态的唯一入口；
/// 原有 `isLoading / isRefreshing / error / items / hasMore` getter 继续保留，
/// 供现有调用方与测试使用。
enum PaginationPhase {
  /// 首屏加载中（无已有数据）。
  initialLoading,

  /// 首屏加载失败（无已有数据），可整页重试。
  initialError,

  /// 首屏加载成功但结果为空。
  empty,

  /// 列表有内容且空闲（是否还能追加见 [PaginationController.hasMore]）。
  content,

  /// 列表有内容，追加下一页加载中。
  loadingMore,

  /// 列表有内容，保留旧内容的刷新进行中。
  refreshing,

  /// 列表有内容，追加下一页失败，等待尾部重试。
  loadMoreError,
}

class PaginationController<T> extends ChangeNotifier {
  PaginationController({required PageFetcher<T> fetch}) : _fetch = fetch;

  PageFetcher<T> _fetch;
  final List<T> _items = [];
  int _page = 0;
  int _generation = 0;
  int _reloadEpoch = 0;
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _pendingRefresh = false;
  bool _hasMore = true;
  Object? _error;

  List<T> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get hasMore => _hasMore;
  Object? get error => _error;

  /// 当前呈现阶段；视图应优先对该值做穷尽 `switch`，不要自行组合布尔字段。
  PaginationPhase get phase {
    if (_error != null) {
      return _items.isEmpty
          ? PaginationPhase.initialError
          : PaginationPhase.loadMoreError;
    }
    if (_items.isEmpty) {
      return _isLoading
          ? PaginationPhase.initialLoading
          : PaginationPhase.empty;
    }
    if (_isRefreshing) return PaginationPhase.refreshing;
    if (_isLoading) return PaginationPhase.loadingMore;
    return PaginationPhase.content;
  }

  /// 每次 reloadWith 自增；追加加载（fetchMore）不会自增。
  int get reloadEpoch => _reloadEpoch;

  Future<void> fetchMore() async {
    if (_isLoading || !_hasMore) return;
    final generation = _generation;
    final fetch = _fetch;
    final requestedPage = _page + 1;
    _isLoading = true;
    _isRefreshing = _pendingRefresh;
    _error = null;
    notifyListeners();
    try {
      final result = await fetch(requestedPage);
      if (generation != _generation) return;
      _page = result.currentPage;
      if (_pendingRefresh) {
        _pendingRefresh = false;
        _items.clear();
      }
      _items.addAll(result.items);
      _hasMore = _page < result.totalPages;
    } catch (error) {
      if (generation == _generation) {
        // 保留 _pendingRefresh：刷新失败后旧内容仍在，用户重试时第 1 页
        // 成功会先清空旧内容再整体替换，避免新旧数据拼接。
        // 用户只看到统一中文文案，原始异常保留在日志中便于排查。
        debugPrint('PaginationController page $requestedPage failed: $error');
        _error = error;
      }
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  Future<void> reloadWith(
    PageFetcher<T> fetch, {
    bool preserveItems = false,
  }) async {
    _generation++;
    _reloadEpoch++;
    _fetch = fetch;
    _page = 0;
    if (!preserveItems) _items.clear();
    _pendingRefresh = preserveItems && _items.isNotEmpty;
    _hasMore = true;
    _isLoading = false;
    _isRefreshing = false;
    _error = null;
    notifyListeners();
    await fetchMore();
  }

  Future<void> refresh({bool preserveItems = true}) =>
      reloadWith(_fetch, preserveItems: preserveItems);

  void reshuffle() {
    _items.shuffle();
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}

import 'package:flutter/foundation.dart';
import 'package:jade/core/models/review.dart';
import 'package:jade/features/movie_detail/models/movie_review_sort.dart';

/// 详情页独立数据区块的加载阶段。
enum DetailSectionPhase {
  /// 尚未开始或正在加载（旧数据可能仍保留）。
  loading,

  /// 加载成功（列表可能为空）。
  loaded,

  /// 加载失败，等待重试。
  failed,
}

/// 详情页单个数据区块的加载状态：
/// 各区块独立通知，加载/出错/重试只重建自己的子树，不刷新整页。
class DetailSectionState<T> extends ChangeNotifier {
  DetailSectionState({this.initiallyLoading = true})
    : _loading = initiallyLoading;

  /// 进入页面即发起加载的区块保持 true；按需加载的区块创建 false。
  final bool initiallyLoading;

  List<T> _items = const [];
  Object? _error;
  bool _loading;

  List<T> get items => _items;
  Object? get error => _error;
  bool get loading => _loading;

  /// 当前阶段；视图用穷尽 `switch` 处理，避免组合 `loading` 与 `error`。
  DetailSectionPhase get phase {
    if (_loading) return DetailSectionPhase.loading;
    if (_error != null) return DetailSectionPhase.failed;
    return DetailSectionPhase.loaded;
  }

  bool _disposed = false;

  void beginLoad() {
    if (_disposed) return;
    _loading = true;
    _error = null;
    notifyListeners();
  }

  void loaded(List<T> items) {
    if (_disposed) return;
    _items = List.unmodifiable(items);
    _error = null;
    _loading = false;
    notifyListeners();
  }

  void failed(Object error) {
    if (_disposed) return;
    _error = error;
    _loading = false;
    notifyListeners();
  }

  /// 短评类区块的「沿用空状态」策略：请求失败时展示空列表而非错误态。
  void failedAsEmpty() {
    if (_disposed) return;
    _items = const [];
    _error = null;
    _loading = false;
    notifyListeners();
  }

  void reset({List<T> items = const []}) {
    if (_disposed) return;
    _items = List.unmodifiable(items);
    _error = null;
    _loading = initiallyLoading;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 短评区块的加载阶段；失败沿用空状态，与既有交互一致。
enum ReviewSectionPhase { idle, loading, loaded, failedEmpty }

/// 基本信息卡上的「我的短评状态」：当前短评 + 突变加载中。
/// 独立通知，状态变化只驱动「基本信息」Tab 重建。
class ReviewStatusState extends ChangeNotifier {
  ReviewStatusState({Review? review, bool mutationLoading = false})
    : _review = review,
      _mutationLoading = mutationLoading;

  Review? _review;
  bool _mutationLoading = false;

  Review? get review => _review;
  bool get mutationLoading => _mutationLoading;

  bool _disposed = false;

  void updateReview(Review? review) {
    if (_disposed) return;
    _review = review;
    notifyListeners();
  }

  void setMutationLoading(bool loading) {
    if (_disposed) return;
    _mutationLoading = loading;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 短评区块状态：列表 + 当前排序 + 加载中。
/// 失败沿用空状态（与既有交互一致），错误仅记入 error 供日志/调试。
class ReviewSectionState extends ChangeNotifier {
  ReviewSectionState({MovieReviewSort sort = MovieReviewSort.hotly})
    : _sort = sort;

  List<Review> _items = const [];
  MovieReviewSort _sort;
  bool _loading = false;
  bool _failedEmpty = false;
  int _requestId = 0;
  bool _disposed = false;

  List<Review> get items => _items;
  MovieReviewSort get sort => _sort;
  bool get loading => _loading;

  ReviewSectionPhase get phase {
    if (_loading) return ReviewSectionPhase.loading;
    if (_failedEmpty) return ReviewSectionPhase.failedEmpty;
    if (_items.isEmpty) return ReviewSectionPhase.idle;
    return ReviewSectionPhase.loaded;
  }

  /// 开始加载 [newSort] 对应的短评，返回本次请求的代际。
  ///
  /// 调用方把代际传回 [loaded] / [failedAsEmpty]，只有仍是最新请求的结果
  /// 才会写回状态，避免切换排序后旧响应覆盖新列表。
  int beginLoad(MovieReviewSort newSort) {
    if (_disposed) return _requestId;
    _sort = newSort;
    _loading = true;
    _failedEmpty = false;
    _requestId++;
    notifyListeners();
    return _requestId;
  }

  void loaded(List<Review> reviews, {required int requestId}) {
    if (_disposed || requestId != _requestId) return;
    _items = List.unmodifiable(reviews);
    _loading = false;
    _failedEmpty = false;
    notifyListeners();
  }

  void failedAsEmpty({required int requestId}) {
    if (_disposed || requestId != _requestId) return;
    _items = const [];
    _loading = false;
    _failedEmpty = true;
    notifyListeners();
  }

  void reset() {
    if (_disposed) return;
    _items = const [];
    _loading = false;
    _failedEmpty = false;
    _requestId++;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

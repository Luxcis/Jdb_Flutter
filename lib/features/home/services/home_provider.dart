import 'package:flutter/foundation.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/features/home/services/home_service.dart';

/// 首页分区标识。
enum HomeSectionKind { recommends, latest, magnets }

/// 单个分区的数据与加载状态。
@immutable
class HomeSection {
  const HomeSection({
    this.items = const [],
    this.isLoading = false,
    this.error,
  });

  final List<MovieSummary> items;
  final bool isLoading;
  final String? error;

  /// 标记分区开始加载（保留旧数据，清除错误）。
  HomeSection startLoading() => HomeSection(items: items, isLoading: true);

  /// 标记分区加载失败（保留旧数据，记录面向用户的错误文案）。
  HomeSection fail(Object error) =>
      HomeSection(items: items, error: userFacingErrorMessage(error));

  bool get isEmpty => items.isEmpty;
}

class HomeProvider extends ChangeNotifier {
  HomeProvider(this._service);

  final HomeService _service;

  HomeSection _recommends = const HomeSection();
  HomeSection _latest = const HomeSection();
  HomeSection _magnetUpdates = const HomeSection();
  bool _isLatestRefreshing = false;
  bool _isMagnetRefreshing = false;
  bool _isRefreshingAll = false;
  Future<bool>? _activeRefresh;
  int _latestPage = 1;
  int _magnetPage = 1;

  /// 每个分区最近一次请求的代际；旧请求完成时若代际已变则不写回，
  /// 避免在途的换组/重试/首次加载响应覆盖更新的刷新结果。
  final Map<HomeSectionKind, int> _sectionGenerations = {
    HomeSectionKind.recommends: 0,
    HomeSectionKind.latest: 0,
    HomeSectionKind.magnets: 0,
  };

  HomeSection get recommends => _recommends;
  HomeSection get latest => _latest;
  HomeSection get magnetUpdates => _magnetUpdates;
  bool get isLatestRefreshing => _isLatestRefreshing;
  bool get isMagnetRefreshing => _isMagnetRefreshing;
  bool get isRefreshingAll => _isRefreshingAll;
  int get latestPage => _latestPage;
  int get magnetPage => _magnetPage;

  /// 递增指定分区的请求代际，返回本次请求的代际。
  int _beginSectionRequest(HomeSectionKind kind) =>
      _sectionGenerations[kind] = _sectionGenerations[kind]! + 1;

  bool _isCurrentSectionRequest(HomeSectionKind kind, int generation) =>
      _sectionGenerations[kind] == generation;

  /// 并发加载三个分区，各自独立成功或失败。
  Future<void> loadAll() async {
    await Future.wait([
      loadSection(HomeSectionKind.recommends),
      loadSection(HomeSectionKind.latest),
      loadSection(HomeSectionKind.magnets),
    ]);
  }

  /// 仅重试指定分区的第 1 页请求；加载中或整体刷新中则忽略。
  Future<void> retrySection(HomeSectionKind kind) async {
    if (_sectionOf(kind).isLoading || _isRefreshingAll) return;
    await loadSection(kind);
  }

  Future<void> loadSection(HomeSectionKind kind) async {
    final generation = _beginSectionRequest(kind);
    _setSection(kind, _sectionOf(kind).startLoading());
    try {
      final items = switch (kind) {
        HomeSectionKind.recommends => await _service.getRecommends(),
        HomeSectionKind.latest => await _service.getLatest(page: 1),
        HomeSectionKind.magnets => await _service.getMagnetUpdates(page: 1),
      };
      // 已被更新的请求（如下拉刷新）取代时丢弃本次结果。
      if (!_isCurrentSectionRequest(kind, generation)) return;
      if (kind == HomeSectionKind.latest) _latestPage = 1;
      if (kind == HomeSectionKind.magnets) _magnetPage = 1;
      _setSection(kind, HomeSection(items: items));
    } catch (error, stackTrace) {
      // 原始异常只写日志，分区状态保存面向用户的中文文案。
      debugPrint('home section ${kind.name} load failed: $error\n$stackTrace');
      if (!_isCurrentSectionRequest(kind, generation)) return;
      _setSection(kind, _sectionOf(kind).fail(error));
    }
  }

  HomeSection _sectionOf(HomeSectionKind kind) => switch (kind) {
    HomeSectionKind.recommends => _recommends,
    HomeSectionKind.latest => _latest,
    HomeSectionKind.magnets => _magnetUpdates,
  };

  void _setSection(HomeSectionKind kind, HomeSection section) {
    switch (kind) {
      case HomeSectionKind.recommends:
        _recommends = section;
      case HomeSectionKind.latest:
        _latest = section;
      case HomeSectionKind.magnets:
        _magnetUpdates = section;
    }
    notifyListeners();
  }

  Future<void> reshuffleLatest() async {
    if (_isLatestRefreshing || _isRefreshingAll || _latest.isLoading) return;
    _isLatestRefreshing = true;
    final generation = _beginSectionRequest(HomeSectionKind.latest);
    notifyListeners();
    final nextPage = _latestPage + 1;
    try {
      final movies = await _service.getLatest(page: nextPage);
      if (!_isCurrentSectionRequest(HomeSectionKind.latest, generation)) return;
      _latest = HomeSection(items: movies);
      _latestPage = nextPage;
    } catch (_) {
      // 被更新的请求（如下拉刷新）取代时不再上报换组失败，避免与刷新结果冲突。
      if (!_isCurrentSectionRequest(HomeSectionKind.latest, generation)) return;
      rethrow;
    } finally {
      _isLatestRefreshing = false;
      notifyListeners();
    }
  }

  Future<void> reshuffleMagnets() async {
    if (_isMagnetRefreshing || _isRefreshingAll || _magnetUpdates.isLoading) {
      return;
    }
    _isMagnetRefreshing = true;
    final generation = _beginSectionRequest(HomeSectionKind.magnets);
    notifyListeners();
    final nextPage = _magnetPage + 1;
    try {
      final movies = await _service.getMagnetUpdates(page: nextPage);
      if (!_isCurrentSectionRequest(HomeSectionKind.magnets, generation)) {
        return;
      }
      _magnetUpdates = HomeSection(items: movies);
      _magnetPage = nextPage;
    } catch (_) {
      if (!_isCurrentSectionRequest(HomeSectionKind.magnets, generation)) {
        return;
      }
      rethrow;
    } finally {
      _isMagnetRefreshing = false;
      notifyListeners();
    }
  }

  /// 下拉刷新：并行重载三个分区第 1 页。
  ///
  /// 刷新期间保留各分区现有内容（不进入 loading 占位）；成功的分区替换为
  /// 本次第 1 页数据并重置换组游标，失败的分区保持现有状态。返回三个分区
  /// 是否全部成功。刷新进行中重复调用复用同一请求，不重复发起接口调用。
  Future<bool> refreshAll() => _activeRefresh ??= _runRefreshAll();

  Future<bool> _runRefreshAll() async {
    try {
      _isRefreshingAll = true;
      notifyListeners();
      final results = await Future.wait([
        _refreshSection(HomeSectionKind.recommends),
        _refreshSection(HomeSectionKind.latest),
        _refreshSection(HomeSectionKind.magnets),
      ]);
      return results.every((succeeded) => succeeded);
    } finally {
      _isRefreshingAll = false;
      _activeRefresh = null;
      notifyListeners();
    }
  }

  Future<bool> _refreshSection(HomeSectionKind kind) async {
    final generation = _beginSectionRequest(kind);
    try {
      final items = switch (kind) {
        HomeSectionKind.recommends => await _service.getRecommends(),
        HomeSectionKind.latest => await _service.getLatest(page: 1),
        HomeSectionKind.magnets => await _service.getMagnetUpdates(page: 1),
      };
      // 被更新的请求取代时静默丢弃，不视为刷新失败。
      if (!_isCurrentSectionRequest(kind, generation)) return true;
      if (kind == HomeSectionKind.latest) _latestPage = 1;
      if (kind == HomeSectionKind.magnets) _magnetPage = 1;
      _setSection(kind, HomeSection(items: items));
      return true;
    } catch (error, stackTrace) {
      debugPrint('home refresh ${kind.name} failed: $error\n$stackTrace');
      if (!_isCurrentSectionRequest(kind, generation)) return true;
      // 本次刷新接管了被取代的首次加载/重试留下的加载态时，失败需结算该
      // 状态，否则分区会永久停留在加载占位且无法重试。
      final section = _sectionOf(kind);
      if (section.isLoading) {
        _setSection(
          kind,
          section.items.isEmpty
              ? section.fail(error)
              : HomeSection(items: section.items),
        );
      }
      return false;
    }
  }
}

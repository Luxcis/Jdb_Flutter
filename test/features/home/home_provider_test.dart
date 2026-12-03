import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/network/api_exception.dart';
import 'package:jade/features/home/services/home_provider.dart';
import 'package:jade/features/home/services/home_service.dart';

const _recommend = MovieSummary(
  id: 'recommend',
  number: 'R-1',
  title: 'Recommend',
  coverUrl: 'recommend.jpg',
);

MovieSummary _movie(String id) =>
    MovieSummary(id: id, number: id, title: id, coverUrl: '$id.jpg');

class _FakeHomeService implements HomeService {
  final latestPages = <int>[];
  final magnetPages = <int>[];
  int recommendCalls = 0;
  Object? recommendError;
  Object? latestError;
  Object? magnetError;
  Completer<void>? latestGate;
  final latestErrorQueue = <Object>[];
  List<MovieSummary>? latestResult;

  /// 按 getLatest 调用顺序（从 0 开始）注入的 gate 与错误，
  /// 用于构造「旧请求晚于新请求完成」的并发时序。
  final latestGates = <Completer<void>>[];
  final latestErrorsByCall = <int, Object>{};
  int _latestCallCount = 0;

  @override
  Future<List<MovieSummary>> getRecommends({String? period}) async {
    recommendCalls++;
    if (recommendError case final error?) throw error;
    return const [_recommend];
  }

  @override
  Future<List<String>> getRecommendPeriods() async => const [];

  @override
  Future<List<MovieSummary>> getLatest({int page = 1, int limit = 9}) async {
    latestPages.add(page);
    final callIndex = _latestCallCount++;
    final gate = callIndex < latestGates.length ? latestGates[callIndex] : null;
    if (gate != null) await gate.future;
    if (latestGate case final shared?) await shared.future;
    if (latestErrorsByCall[callIndex] case final error?) throw error;
    if (latestErrorQueue.isNotEmpty) throw latestErrorQueue.removeAt(0);
    if (latestError case final error?) throw error;
    return latestResult ?? [_movie('latest-$page')];
  }

  @override
  Future<List<MovieSummary>> getMagnetUpdates({
    int page = 1,
    int limit = 9,
  }) async {
    magnetPages.add(page);
    if (magnetError case final error?) throw error;
    return [_movie('magnet-$page')];
  }
}

void main() {
  test('两个首页分区从第 1 页开始并独立递增', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);

    await provider.loadAll();
    await provider.reshuffleLatest();
    await provider.reshuffleLatest();
    await provider.reshuffleMagnets();

    expect(service.latestPages, [1, 2, 3]);
    expect(service.magnetPages, [1, 2]);
    expect(provider.latestPage, 3);
    expect(provider.magnetPage, 2);
    expect(provider.latest.items.single.id, 'latest-3');
    expect(provider.magnetUpdates.items.single.id, 'magnet-2');
  });

  test('最新上架换组加载期间阻止重复请求', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestGate = Completer<void>();

    final first = provider.reshuffleLatest();
    final duplicate = provider.reshuffleLatest();

    expect(provider.isLatestRefreshing, isTrue);
    expect(service.latestPages, [1, 2]);
    service.latestGate!.complete();
    await Future.wait([first, duplicate]);
    expect(provider.isLatestRefreshing, isFalse);
  });

  test('换组失败保留当前页和影片并允许重试同一下一页', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestError = StateError('network');

    await expectLater(provider.reshuffleLatest(), throwsStateError);

    expect(provider.latestPage, 1);
    expect(provider.latest.items.single.id, 'latest-1');
    service.latestError = null;
    await provider.reshuffleLatest();
    expect(service.latestPages, [1, 2, 2]);
    expect(provider.latestPage, 2);
  });

  test('三个分区独立加载，一个挂起不影响其它分区', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestGate = Completer<void>();

    final load = provider.loadAll();
    await Future<void>.delayed(Duration.zero);

    expect(provider.recommends.isLoading, isFalse);
    expect(provider.recommends.items.single.id, 'recommend');
    expect(provider.latest.isLoading, isTrue);
    expect(provider.latest.error, isNull);
    expect(provider.magnetUpdates.isLoading, isFalse);
    expect(provider.magnetUpdates.items.single.id, 'magnet-1');

    service.latestGate!.complete();
    await load;
    expect(provider.latest.isLoading, isFalse);
    expect(provider.latest.items.single.id, 'latest-1');
  });

  test('单分区首次加载失败不影响其它分区', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestError = StateError('network');

    await provider.loadAll();

    expect(provider.latest.isLoading, isFalse);
    expect(provider.latest.error, isNotNull);
    expect(provider.latest.items, isEmpty);
    expect(provider.recommends.items.single.id, 'recommend');
    expect(provider.magnetUpdates.items.single.id, 'magnet-1');
  });

  test('retrySection 只重发失败分区并清除错误', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestError = StateError('network');
    await provider.loadAll();
    expect(provider.latest.error, isNotNull);

    service.latestError = null;
    await provider.retrySection(HomeSectionKind.latest);

    expect(provider.latest.error, isNull);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(service.latestPages, [1, 1]);
    expect(service.magnetPages, [1]);
    expect(provider.latestPage, 1);
  });

  test('重试推荐分区只重新请求推荐接口', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.recommendError = StateError('network');
    await provider.loadAll();
    expect(provider.recommends.error, isNotNull);

    service.recommendError = null;
    await provider.retrySection(HomeSectionKind.recommends);

    expect(provider.recommends.error, isNull);
    expect(provider.recommends.items.single.id, 'recommend');
    expect(service.recommendCalls, 2);
    expect(service.latestPages, [1]);
    expect(service.magnetPages, [1]);
  });

  test('分区失败保存面向用户的中文文案而不是异常字符串', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.recommendError = DioException(
      requestOptions: RequestOptions(path: '/api/v1/movies/recommend'),
      type: DioExceptionType.connectionTimeout,
    );
    service.latestError = StateError('bad json');
    service.magnetError = const ApiException(
      action: ApiErrorActions.parameterInvalid,
      message: '磁链数据不可用',
    );

    await provider.loadAll();

    expect(provider.recommends.error, '网络连接失败，请检查网络');
    expect(provider.latest.error, '加载失败，请重试');
    expect(provider.magnetUpdates.error, '磁链数据不可用');
    for (final error in [
      provider.recommends.error!,
      provider.latest.error!,
      provider.magnetUpdates.error!,
    ]) {
      expect(error, isNot(contains('DioException')));
      expect(error, isNot(contains('ApiException')));
    }
  });

  test('refreshAll 并行重载三个分区第 1 页并重置换组游标', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    await provider.reshuffleLatest();
    await provider.reshuffleLatest();
    await provider.reshuffleMagnets();
    service.latestPages.clear();
    service.magnetPages.clear();
    final recommendCallsBefore = service.recommendCalls;

    final succeeded = await provider.refreshAll();

    expect(succeeded, isTrue);
    expect(service.latestPages, [1]);
    expect(service.magnetPages, [1]);
    expect(service.recommendCalls, recommendCallsBefore + 1);
    expect(provider.latestPage, 1);
    expect(provider.magnetPage, 1);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(provider.magnetUpdates.items.single.id, 'magnet-1');
    expect(provider.isRefreshingAll, isFalse);
  });

  test('refreshAll 进行中保留旧内容且不切换为分区加载态', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestGate = Completer<void>();

    final refresh = provider.refreshAll();
    await Future<void>.delayed(Duration.zero);

    expect(provider.isRefreshingAll, isTrue);
    expect(provider.latest.isLoading, isFalse);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(provider.latest.error, isNull);
    expect(provider.recommends.items.single.id, 'recommend');
    expect(provider.magnetUpdates.items.single.id, 'magnet-1');

    service.latestGate!.complete();
    expect(await refresh, isTrue);
    expect(provider.isRefreshingAll, isFalse);
  });

  test('refreshAll 失败时保留旧内容与游标并返回 false', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    await provider.reshuffleLatest();
    service.latestError = StateError('network');

    final succeeded = await provider.refreshAll();

    expect(succeeded, isFalse);
    expect(provider.latest.items.single.id, 'latest-2');
    expect(provider.latest.error, isNull);
    expect(provider.recommends.items.single.id, 'recommend');
    expect(provider.magnetUpdates.items.single.id, 'magnet-1');
    expect(provider.latestPage, 2);
  });

  test('refreshAll 失败时原本为空的分区保持空态', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestResult = const [];
    await provider.loadAll();
    expect(provider.latest.isEmpty, isTrue);
    expect(provider.latest.error, isNull);

    service.latestError = StateError('network');
    final succeeded = await provider.refreshAll();

    expect(succeeded, isFalse);
    expect(provider.latest.isEmpty, isTrue);
    expect(provider.latest.error, isNull);
  });

  test('刷新写回后旧换组结果不覆盖刷新结果', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestPages.clear();
    // 换组先发起（page 2，第 0 次调用），刷新后发起（page 1，第 1 次调用）。
    final shuffleGate = Completer<void>();
    final refreshGate = Completer<void>();
    service.latestGates.addAll([shuffleGate, refreshGate]);

    final shuffle = provider.reshuffleLatest();
    final refresh = provider.refreshAll();
    await Future<void>.delayed(Duration.zero);
    expect(service.latestPages, [2, 1]);

    // 刷新先完成并写回第 1 页。
    refreshGate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(provider.latestPage, 1);

    // 旧换组后完成，结果被代际校验丢弃。
    shuffleGate.complete();
    await shuffle;
    expect(await refresh, isTrue);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(provider.latestPage, 1);
  });

  test('刷新进行中忽略换组与分区重试', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestPages.clear();
    service.magnetPages.clear();
    final recommendCallsBefore = service.recommendCalls;
    service.latestGate = Completer<void>();

    final refresh = provider.refreshAll();
    await Future<void>.delayed(Duration.zero);
    await provider.reshuffleLatest();
    await provider.reshuffleMagnets();
    await provider.retrySection(HomeSectionKind.latest);

    expect(service.latestPages, [1]);
    expect(service.magnetPages, [1]);
    expect(service.recommendCalls, recommendCallsBefore + 1);

    service.latestGate!.complete();
    expect(await refresh, isTrue);
  });

  test('刷新成功后旧加载失败不覆盖刷新结果', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    // 首次加载先发起（第 0 次调用）并在刷新写回后才失败。
    final loadGate = Completer<void>();
    final refreshGate = Completer<void>();
    service.latestGates.addAll([loadGate, refreshGate]);
    service.latestErrorsByCall[0] = StateError('stale failure');

    final load = provider.loadSection(HomeSectionKind.latest);
    final refresh = provider.refreshAll();
    await Future<void>.delayed(Duration.zero);

    // 刷新先完成并写回。
    refreshGate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(provider.latest.items.single.id, 'latest-1');
    expect(await refresh, isTrue);

    // 旧加载后完成并抛错，因代际过期被丢弃。
    loadGate.complete();
    await load;
    expect(provider.latest.error, isNull);
    expect(provider.latest.items.single.id, 'latest-1');
  });

  test('首次加载在途时刷新失败，分区结算为错误态而非永久加载', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    final loadGate = Completer<void>();
    final refreshGate = Completer<void>();
    service.latestGates.addAll([loadGate, refreshGate]);
    service.latestErrorsByCall[1] = StateError('refresh failed');

    final load = provider.loadSection(HomeSectionKind.latest);
    final refresh = provider.refreshAll();
    await Future<void>.delayed(Duration.zero);
    expect(provider.latest.isLoading, isTrue);

    refreshGate.complete();
    expect(await refresh, isFalse);
    // 刷新失败结算了旧的加载态：不再永久 loading，可重试。
    expect(provider.latest.isLoading, isFalse);
    expect(provider.latest.error, isNotNull);
    expect(provider.latest.items, isEmpty);

    loadGate.complete();
    await load;
    expect(provider.latest.isLoading, isFalse);
  });

  test('分区首次加载未完成时忽略换一组', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestGate = Completer<void>();

    final load = provider.loadSection(HomeSectionKind.latest);
    await Future<void>.delayed(Duration.zero);
    expect(provider.latest.isLoading, isTrue);

    await provider.reshuffleLatest();
    expect(service.latestPages, [1]);

    service.latestGate!.complete();
    await load;
  });

  test('refreshAll 失败时原本为错误态的分区保持错误提示', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    service.latestError = StateError('network');
    await provider.loadAll();
    final originalError = provider.latest.error;
    expect(originalError, isNotNull);

    final succeeded = await provider.refreshAll();

    expect(succeeded, isFalse);
    expect(provider.latest.error, originalError);
    expect(provider.latest.items, isEmpty);
  });

  test('refreshAll 进行中重复调用复用同一刷新请求', () async {
    final service = _FakeHomeService();
    final provider = HomeProvider(service);
    await provider.loadAll();
    service.latestPages.clear();
    service.magnetPages.clear();
    final recommendCallsBefore = service.recommendCalls;
    service.latestGate = Completer<void>();

    final first = provider.refreshAll();
    final second = provider.refreshAll();

    expect(identical(first, second), isTrue);
    expect(provider.isRefreshingAll, isTrue);
    expect(service.latestPages, [1]);
    expect(service.magnetPages, [1]);
    expect(service.recommendCalls, recommendCallsBefore + 1);

    service.latestGate!.complete();
    await Future.wait([first, second]);
    expect(provider.isRefreshingAll, isFalse);
  });
}

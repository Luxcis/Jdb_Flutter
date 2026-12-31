import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/router/routes.dart';
import 'package:jade/core/widgets/empty_state.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/movie_card.dart';
import 'package:jade/core/widgets/search_entry.dart';
import 'package:jade/core/widgets/section_header.dart';
import 'package:jade/features/home/services/home_provider.dart';
import 'package:jade/features/home/services/home_service.dart';
import 'package:jade/features/home/widgets/recommend_carousel.dart';
import 'package:jade/features/home/widgets/tofu_scroll.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeProvider? _provider;
  // 装配点判空一次：未登录/无连接时为 null，分区停留在加载占位态。
  final HomeService? _service = HomeService.resolve();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _load() {
    final service = _service;
    if (service == null) return;
    final provider = HomeProvider(service);
    setState(() => _provider = provider);
    for (final kind in HomeSectionKind.values) {
      provider
          .loadSection(kind)
          .then((_) {
            if (mounted) setState(() {});
          })
          .catchError((Object error, StackTrace stackTrace) {
            // loadSection 内部已把错误写入分区状态；这里兜底记录未预料的异常。
            debugPrint(
              'Home section ${kind.name} load failed: $error\n$stackTrace',
            );
            if (mounted) setState(() {});
          });
    }
  }

  Future<void> _retrySection(HomeSectionKind kind) async {
    final provider = _provider;
    if (provider == null) return;
    setState(() {});
    await provider.retrySection(kind);
    if (mounted) setState(() {});
  }

  Future<void> _refreshLatest() async {
    final provider = _provider;
    if (provider == null || provider.isLatestRefreshing) return;
    final refresh = provider.reshuffleLatest();
    setState(() {});
    try {
      await refresh;
    } catch (_) {
      if (mounted) _showRefreshError();
    } finally {
      if (mounted) setState(() {});
    }
  }

  Future<void> _refreshMagnets() async {
    final provider = _provider;
    if (provider == null || provider.isMagnetRefreshing) return;
    final refresh = provider.reshuffleMagnets();
    setState(() {});
    try {
      await refresh;
    } catch (_) {
      if (mounted) _showRefreshError();
    } finally {
      if (mounted) setState(() {});
    }
  }

  void _openHistoryRecommend() {
    context.push(AppRoutes.historyRecommend);
  }

  /// 下拉刷新：并行重载三个分区第 1 页；任一失败时保留旧内容并提示。
  Future<void> _refreshAll() async {
    final provider = _provider;
    if (provider == null) return;
    final refresh = provider.refreshAll();
    if (mounted) setState(() {});
    bool succeeded;
    try {
      succeeded = await refresh;
    } catch (_) {
      succeeded = false;
    }
    if (!mounted) return;
    setState(() {});
    if (!succeeded) {
      AppSnackBar.show(context, const SnackBar(content: Text('刷新失败，请重试')));
    }
  }

  void _showRefreshError() {
    AppSnackBar.show(context, const SnackBar(content: Text('换一组失败，请重试')));
  }

  @override
  Widget build(BuildContext context) {
    final p = _provider;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverToBoxAdapter(child: HomeSearchBar()),
              const SliverToBoxAdapter(child: TofuScroll()),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: '佳片推荐',
                  trailing: '往期推荐',
                  bold: true,
                  onTrailing: _openHistoryRecommend,
                ),
              ),
              _recommendSection(p?.recommends),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: '最新上架',
                  trailing: '全部',
                  onTrailing: () => context.push(
                    Uri(
                      path: AppRoutes.latestMovies,
                      queryParameters: {'section': 'latest', 'title': '最新影片'},
                    ).toString(),
                  ),
                ),
              ),
              _gridSection(p?.latest, kind: HomeSectionKind.latest),
              _shuffleButton(
                key: const Key('home-latest-shuffle'),
                isLoading: p?.isLatestRefreshing ?? false,
                isEnabled:
                    !(p?.isLatestRefreshing ?? false) &&
                    !(p?.isRefreshingAll ?? false) &&
                    !(p?.latest.isLoading ?? false),
                onPressed: _refreshLatest,
              ),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: '近期磁链更新',
                  trailing: '全部',
                  onTrailing: () => context.push(
                    Uri(
                      path: AppRoutes.latestMovies,
                      queryParameters: {'section': 'magnets', 'title': '磁链更新'},
                    ).toString(),
                  ),
                ),
              ),
              _gridSection(p?.magnetUpdates, kind: HomeSectionKind.magnets),
              _shuffleButton(
                key: const Key('home-magnets-shuffle'),
                isLoading: p?.isMagnetRefreshing ?? false,
                isEnabled:
                    !(p?.isMagnetRefreshing ?? false) &&
                    !(p?.isRefreshingAll ?? false) &&
                    !(p?.magnetUpdates.isLoading ?? false),
                onPressed: _refreshMagnets,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recommendSection(HomeSection? section) {
    final phase = section?.phase ?? HomeSectionPhase.initialLoading;
    switch (phase) {
      case HomeSectionPhase.initialLoading:
      case HomeSectionPhase.reloading:
        return _sectionLoading(
          height: 220,
          key: const Key('home-loading-recommends'),
        );
      case HomeSectionPhase.initialError:
      case HomeSectionPhase.failedWithContent:
        return _sectionError(
          message: section!.error!,
          onRetry: () => _retrySection(HomeSectionKind.recommends),
        );
      case HomeSectionPhase.empty:
        return const SliverToBoxAdapter(child: EmptyState());
      case HomeSectionPhase.content:
        return SliverToBoxAdapter(
          child: SizedBox(
            height: 220,
            child: RecommendCarousel(
              movies: section!.items,
              onMovieTap: (movie) => context.push('/movie/${movie.id}'),
            ),
          ),
        );
    }
  }

  Widget _gridSection(HomeSection? section, {required HomeSectionKind kind}) {
    final phase = section?.phase ?? HomeSectionPhase.initialLoading;
    switch (phase) {
      case HomeSectionPhase.initialLoading:
      case HomeSectionPhase.reloading:
        return _sectionLoading(
          height: 640,
          key: Key('home-loading-${kind.name}'),
        );
      case HomeSectionPhase.initialError:
      case HomeSectionPhase.failedWithContent:
        return _sectionError(
          message: section!.error!,
          onRetry: () => _retrySection(kind),
        );
      case HomeSectionPhase.empty:
      case HomeSectionPhase.content:
        return _buildGrid(section!.items);
    }
  }

  Widget _sectionLoading({required double height, required Key key}) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: height,
        key: key,
        child: const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _sectionError({
    required String message,
    required VoidCallback onRetry,
  }) {
    return SliverToBoxAdapter(
      child: ErrorRetryWidget(message: message, onRetry: onRetry),
    );
  }

  Widget _buildGrid(List items) {
    if (items.isEmpty) return const SliverToBoxAdapter(child: EmptyState());
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.56,
        ),
        delegate: SliverChildBuilderDelegate(
          (_, index) => MovieCard(movie: items[index]),
          childCount: items.length > 9 ? 9 : items.length,
        ),
      ),
    );
  }

  Widget _shuffleButton({
    required Key key,
    required bool isLoading,
    required bool isEnabled,
    required VoidCallback onPressed,
  }) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 72,
        child: Center(
          child: TextButton(
            key: key,
            onPressed: isEnabled ? onPressed : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                const Text('换一组'),
                if (isLoading)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  const Icon(Icons.refresh),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

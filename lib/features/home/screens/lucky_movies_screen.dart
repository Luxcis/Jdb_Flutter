import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/empty_state.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/movie_card.dart';
import 'package:jade/features/home/services/lucky_movies_service.dart';

/// 「随便看」随机影片页：进入即加载一整批影片，底部「换一批」重新获取并回顶。
class LuckyMoviesScreen extends StatefulWidget {
  const LuckyMoviesScreen({super.key, this.dataSource});

  final LuckyMoviesDataSource? dataSource;

  @override
  State<LuckyMoviesScreen> createState() => _LuckyMoviesScreenState();
}

class _LuckyMoviesScreenState extends State<LuckyMoviesScreen> {
  late final LuckyMoviesDataSource _source;
  final ScrollController _scrollController = ScrollController();

  List<MovieSummary> _movies = const [];
  Object? _error;
  bool _isInitialLoading = true;
  bool _isShuffling = false;

  @override
  void initState() {
    super.initState();
    _source = widget.dataSource ?? defaultLuckyMoviesDataSource();
    unawaited(_loadInitial());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isInitialLoading = true;
      _error = null;
    });
    try {
      final movies = await _source.getMovies();
      if (!mounted) return;
      setState(() {
        _movies = movies;
        _isInitialLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isInitialLoading = false;
      });
    }
  }

  Future<void> _shuffle() async {
    if (_isShuffling) return;
    setState(() => _isShuffling = true);
    try {
      final movies = await _source.getMovies();
      if (!mounted) return;
      // 整批替换而非追加：接口每次返回固定 20 条的完整数据。
      setState(() => _movies = movies);
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (_) {
      if (!mounted) return;
      // 失败保留当前列表，仅提示；按钮在 finally 中恢复可用。
      AppSnackBar.show(context, const SnackBar(content: Text('换一批失败，请重试')));
    } finally {
      if (mounted) setState(() => _isShuffling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('随便看')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isInitialLoading) {
      return const Center(
        key: Key('lucky-movies-initial-loading'),
        child: CircularProgressIndicator(),
      );
    }
    if (_error != null) {
      return ErrorRetryWidget(
        message: userFacingErrorMessage(_error!),
        onRetry: _loadInitial,
      );
    }
    if (_movies.isEmpty) return const EmptyState();

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(8),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.56,
            ),
            itemCount: _movies.length,
            itemBuilder: (context, index) => MovieCard(movie: _movies[index]),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 72,
            child: Center(
              child: TextButton(
                key: const Key('lucky-movies-shuffle'),
                onPressed: _isShuffling ? null : _shuffle,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Text('换一批'),
                    if (_isShuffling)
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
        ),
      ],
    );
  }
}

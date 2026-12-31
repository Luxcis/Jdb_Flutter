import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:jade/core/models/actor.dart';
import 'package:jade/core/utils/user_facing_error.dart';
import 'package:jade/core/widgets/actor_avatar_image.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/error_retry_widget.dart';
import 'package:jade/core/widgets/favorite_button.dart';
import 'package:jade/core/widgets/movie_grid_view.dart';
import 'package:jade/core/widgets/selectable_copy_search_text.dart';
import 'package:jade/features/actors/services/actor_movie_controller.dart';
import 'package:jade/features/actors/services/actor_service.dart';
import 'package:jade/features/actors/widgets/actor_info_sheet.dart';
import 'package:jade/features/actors/widgets/actor_movie_filter_sheet.dart';

class ActorDetailScreen extends StatefulWidget {
  const ActorDetailScreen({super.key, required this.id});

  final String id;

  @override
  State<ActorDetailScreen> createState() => _ActorDetailScreenState();
}

class _ActorDetailScreenState extends State<ActorDetailScreen> {
  ActorMovieController? _controller;
  ActorDetail? _detail;
  bool _isLoading = true;

  /// 加载失败时保存原始异常，展示前经 [userFacingErrorMessage] 转成中文文案。
  Object? _error;
  var _favoriteBusy = false;

  /// 切换收藏状态：未登录或正在请求时忽略。
  Future<void> _toggleFavorite() async {
    final detail = _detail;
    if (detail == null || _favoriteBusy) return;
    final service = ActorService.tryCreate();
    if (service == null) return;
    setState(() => _favoriteBusy = true);
    try {
      try {
        await service.setCollected(widget.id, collect: !detail.hasCollected);
      } catch (error, stackTrace) {
        developer.log(
          '收藏操作失败',
          name: 'actor-detail',
          error: error,
          stackTrace: stackTrace,
        );
        if (!mounted) return;
        AppSnackBar.show(context, const SnackBar(content: Text('操作失败，请重试')));
        return;
      }
      if (!mounted) return;
      setState(() {
        _detail = detail.copyWith(hasCollected: !detail.hasCollected);
      });
      AppSnackBar.show(
        context,
        SnackBar(content: Text(detail.hasCollected ? '已取消收藏' : '已收藏')),
      );
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 首次加载与页面内重试共用同一入口：先重置错误/加载态，
    // 并释放上一轮影片控制器，避免重试后残留旧的监听与请求。
    _controller?.dispose();
    _controller = null;
    _error = null;
    if (mounted) {
      setState(() => _isLoading = true);
    } else {
      _isLoading = true;
    }

    final service = ActorService.tryCreate();
    if (service == null) {
      if (!mounted) return;
      setState(() {
        _detail = ActorDetail(id: widget.id, name: '演员详情', avatarUrl: '');
        _isLoading = false;
      });
      return;
    }

    try {
      final detail = await service.getDetail(widget.id);
      if (!mounted) return;
      final type = detail.type;
      setState(() {
        _detail = detail;
        _isLoading = false;
      });
      if (type != null) {
        final controller = ActorMovieController(
          actorId: widget.id,
          type: type,
          filterTags: detail.filterTags,
          tags: detail.tags,
          service: service,
        );
        _controller = controller;
        await controller.initialize();
      }
    } catch (error, stackTrace) {
      debugPrint('actor detail load failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  void _showInfo() {
    final detail = _detail;
    if (detail == null) return;
    showActorInfoSheet(context, actor: detail);
  }

  void _showFilter() {
    final controller = _controller;
    if (controller == null) return;
    final height = MediaQuery.sizeOf(context).height * 2 / 3;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: BoxConstraints.tightFor(height: height),
      builder: (_) => ActorMovieFilterSheet(controller: controller),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('演员详情')),
        body: ErrorRetryWidget(
          message: userFacingErrorMessage(_error!),
          onRetry: _load,
        ),
      );
    }

    final detail = _detail!;
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(
        title: _SelectableActorName(
          name: detail.name,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        actions: [
          FavoriteButton(
            hasCollected: detail.hasCollected,
            busy: _favoriteBusy,
            onPressed: _toggleFavorite,
          ),
          IconButton(
            tooltip: '筛选',
            onPressed: _showFilter,
            icon: const Icon(Icons.filter_alt_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: ActorAvatarImage(detail),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${detail.movieCount} 部影片'),
                      const SizedBox(height: 2),
                      TextButton(
                        onPressed: _showInfo,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('更多信息'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: controller != null
                ? MovieGridView(controller: controller.movies)
                : const Center(child: Text('暂无影片')),
          ),
        ],
      ),
    );
  }
}

/// 演员名称：单行展示，长按进入选择态并提供「复制 / 搜索 / 全选」菜单，
/// 与影片详情页标题保持一致。
class _SelectableActorName extends StatelessWidget {
  const _SelectableActorName({required this.name, required this.style});

  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final textDirection = Directionality.of(context);
        final textScaler = MediaQuery.textScalerOf(context);
        // 名称被省略号截断时，选区可能覆盖省略号之后的隐藏文本；
        // 收敛为可见前缀，避免复制/搜索到不可见内容。
        final painter = TextPainter(
          text: TextSpan(text: name, style: style),
          maxLines: 1,
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout(maxWidth: maxWidth);
        final truncated = painter.didExceedMaxLines;
        painter.dispose();
        return SelectableCopySearchText(
          text: name,
          style: style,
          maxLines: 1,
          visiblePrefix: truncated
              ? visiblePrefixOf(
                  text: name,
                  style: style,
                  maxLines: 1,
                  maxWidth: maxWidth,
                  textDirection: textDirection,
                  textScaler: textScaler,
                )
              : name,
        );
      },
    );
  }
}

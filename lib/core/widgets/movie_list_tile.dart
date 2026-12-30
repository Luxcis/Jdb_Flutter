import 'package:flutter/material.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/widgets/movie_cover_image.dart';
import 'package:jade/core/widgets/rating_badge.dart';

/// Top250 排行榜列表项：左侧封面（叠名次角标与可播放标签）+ 右侧预览图轮播，
/// 下方为标题与番号 / 日期 / 磁链字幕状态元信息行。
class MovieListTile extends StatelessWidget {
  const MovieListTile({super.key, required this.movie, this.rank, this.onTap});

  final MovieSummary movie;
  final int? rank;
  final VoidCallback? onTap;

  /// 与 `MovieCard` 一致：小封面优先，缺失时回退大封面。
  String get _coverImageUrl {
    final thumbUrl = movie.thumbUrl;
    if (thumbUrl != null && thumbUrl.isNotEmpty) return thumbUrl;
    return movie.coverUrl;
  }

  /// 封面右下角可播放标签文案；不可播放时为 null。
  String? get _playLabel {
    if (!movie.canPlay) return null;
    return movie.playSubtitle != 0 ? '中字可播放' : '可播放';
  }

  /// 元信息行末尾的磁链/字幕状态标签（金色）；无内容时为 null。
  String? get _statusLabel {
    final hasMagnets = movie.magnetsCount > 0;
    final hasCnsub = movie.hasCnsub;
    final crackName = movie.crackMagnetModelName?.trim() ?? '';
    final parts = <String>[];
    if (hasMagnets) {
      if (crackName.isNotEmpty) {
        parts.add('含$crackName磁链');
        if (hasCnsub) parts.add('字幕');
      } else if (hasCnsub) {
        parts.add('含中字磁链');
      } else {
        parts.add('含磁链');
      }
    } else if (hasCnsub) {
      parts.add('字幕');
    }
    return parts.isEmpty ? null : parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final secondaryColor = colorScheme.onSurfaceVariant;
    final numberColor = theme.brightness == Brightness.dark
        ? const Color(0xFF8AB4F8)
        : const Color(0xFF4878C0);
    final statusColor = theme.brightness == Brightness.dark
        ? const Color(0xFFE0B45C)
        : const Color(0xFFA06A0F);
    final date = movie.releaseDate?.trim() ?? '';
    final status = _statusLabel;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 12.0;
                final contentWidth = constraints.maxWidth;
                // 封面 147:200 与预览 3:2 等高时，两者宽度占比为 0.735 : 1.5。
                final coverWidth = (contentWidth - gap) * 0.735 / 2.235;
                final previewWidth = contentWidth - gap - coverWidth;
                final height = coverWidth / 0.735;
                // 只按高度等比解码，避免同时指定宽高触发 ResizeImage 精确拉伸。
                final cacheHeight =
                    (height * MediaQuery.devicePixelRatioOf(context)).round();
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: coverWidth,
                      height: height,
                      child: _CoverBox(
                        coverUrl: _coverImageUrl,
                        title: movie.title,
                        rank: rank,
                        playLabel: _playLabel,
                        cacheHeight: cacheHeight,
                      ),
                    ),
                    const SizedBox(width: gap),
                    SizedBox(
                      width: previewWidth,
                      height: height,
                      child: _PreviewCarousel(
                        images: movie.previewImages,
                        title: movie.title,
                        width: previewWidth,
                        height: height,
                        cacheHeight: cacheHeight,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              movie.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                style: textTheme.labelSmall?.copyWith(color: secondaryColor),
                children: [
                  TextSpan(
                    text: movie.number,
                    style: TextStyle(color: numberColor),
                  ),
                  if (date.isNotEmpty) ...[
                    const TextSpan(text: ' / '),
                    TextSpan(text: date),
                  ],
                  if (status != null) ...[
                    const TextSpan(text: ' / '),
                    TextSpan(
                      text: status,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverBox extends StatelessWidget {
  const _CoverBox({
    required this.coverUrl,
    required this.title,
    required this.rank,
    required this.playLabel,
    required this.cacheHeight,
  });

  final String coverUrl;
  final String title;
  final int? rank;
  final String? playLabel;
  final int cacheHeight;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: const Color(0xFFAA9084),
            child: MovieCoverImage(
              coverUrl,
              variant: MovieImageVariant.thumbnail,
              semanticLabel: title,
              // 与参考图一致：封面按宽度适配并居中，上下留出底色，不裁切不拉伸。
              fit: BoxFit.fitWidth,
              memCacheHeight: cacheHeight,
            ),
          ),
          if (rank != null)
            Positioned(top: 6, left: 6, child: RatingBadge(rank: rank!)),
          if (playLabel != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                key: const Key('movie-list-play-label'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: const BoxDecoration(
                  color: Color(0xFFFC6A01),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(6)),
                ),
                child: Text(
                  playLabel!,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewCarousel extends StatefulWidget {
  const _PreviewCarousel({
    required this.images,
    required this.title,
    required this.width,
    required this.height,
    required this.cacheHeight,
  });

  final List<String> images;
  final String title;
  final double width;
  final double height;
  final int cacheHeight;

  @override
  State<_PreviewCarousel> createState() => _PreviewCarouselState();
}

class _PreviewCarouselState extends State<_PreviewCarousel> {
  final PageController _controller = PageController();
  var _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: const Color(0xFFF2F2F2),
        child: images.isEmpty
            ? Image.asset(
                'assets/images/noimage_600x404.jpg',
                key: const Key('movie-list-preview-placeholder'),
                width: widget.width,
                height: widget.height,
                fit: BoxFit.fitHeight,
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    key: const Key('movie-list-preview-pager'),
                    controller: _controller,
                    itemCount: images.length,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (_, i) => MovieCoverImage(
                      images[i],
                      variant: MovieImageVariant.cover,
                      semanticLabel: '${widget.title} 预览图 ${i + 1}',
                      // 与参考图一致：预览图按高度适配并居中，窄图左右留出浅灰底。
                      fit: BoxFit.fitHeight,
                      memCacheHeight: widget.cacheHeight,
                    ),
                  ),
                  if (images.length > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < images.length; i++)
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == _index
                                    ? const Color(0xFF3B82F6)
                                    : Colors.white70,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

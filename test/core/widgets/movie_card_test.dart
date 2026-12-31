import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/widgets/cached_image.dart';
import 'package:jade/core/widgets/movie_card.dart';
import 'package:jade/core/widgets/movie_list_tile.dart';
import 'package:jade/core/widgets/rating_badge.dart';
import 'package:jade/core/widgets/star_rating.dart';

void main() {
  testWidgets('MovieCard 渲染封面标题番号', (tester) async {
    final movie = MovieSummary(
      id: '1',
      number: 'SSIS-001',
      title: 'Test Movie',
      coverUrl: 'covers/x.jpg',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MovieCard(movie: movie)),
      ),
    );
    expect(find.text('Test Movie'), findsOneWidget);
    expect(find.text('SSIS-001'), findsOneWidget);
  });

  testWidgets('MovieCard 可隐藏标题且不保留标题占位', (tester) async {
    final movie = MovieSummary(
      id: '1',
      number: 'SSIS-001',
      title: '',
      coverUrl: 'covers/x.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MovieCard(movie: movie, showTitle: false)),
      ),
    );

    expect(find.text('SSIS-001'), findsOneWidget);
    expect(find.text(''), findsNothing);
    final captionColumn = tester.widget<Column>(
      find
          .descendant(of: find.byType(MovieCard), matching: find.byType(Column))
          .last,
    );
    expect(captionColumn.children, hasLength(1));
  });

  testWidgets('MovieCard 封面按比例完整缩放', (tester) async {
    final movie = MovieSummary(
      id: '1',
      number: 'SSIS-001',
      title: 'Test Movie',
      coverUrl: 'covers/x.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MovieCard(movie: movie)),
      ),
    );

    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.fit, BoxFit.contain);
  });

  testWidgets('MovieCard 封面优先使用 thumb_url', (tester) async {
    final movie = MovieSummary.fromJson({
      'id': '1',
      'number': 'SSIS-001',
      'title': 'Test Movie',
      'cover_url': 'covers/cover.jpg',
      'thumb_url': 'thumbs/thumb.jpg',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MovieCard(movie: movie)),
      ),
    );

    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.imageUrl, endsWith('thumbs/thumb.jpg'));
  });

  testWidgets('MovieCard 缺少 thumbUrl 时仍使用缩略图占位', (tester) async {
    final movie = MovieSummary(
      id: '1',
      number: 'SSIS-001',
      title: 'Test Movie',
      coverUrl: 'covers/cover.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MovieCard(movie: movie)),
      ),
    );

    final image = tester.widget<CachedImage>(find.byType(CachedImage));
    expect(image.fallbackAsset, 'assets/images/noimage_147x200.jpg');
  });

  testWidgets('MovieCard 点击后默认打开对应影片详情页', (tester) async {
    final movie = MovieSummary(
      id: 'movie-42',
      number: 'JDB-042',
      title: '默认导航影片',
      coverUrl: '',
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(body: MovieCard(movie: movie)),
        ),
        GoRoute(
          path: '/movie/:id',
          builder: (context, state) =>
              Scaffold(body: Text('详情 ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.byType(MovieCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(router.state.uri.path, '/movie/movie-42');
    expect(find.text('详情 movie-42'), findsOneWidget);
  });

  testWidgets('StarRating 渲染固定 5 颗星并按 10 分制折算', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: StarRating(score: 7.5, semanticLabel: '评分')),
      ),
    );

    final rating = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == '评分 7.5 分',
      ),
    );
    expect(rating.properties.label, '评分 7.5 分');
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.star_half_rounded), findsOneWidget);
    expect(find.byIcon(Icons.star_border_rounded), findsOneWidget);
  });

  group('MovieListTile', () {
    testWidgets('基础渲染标题、番号、日期', (tester) async {
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片标题',
        coverUrl: 'covers/test.jpg',
        releaseDate: '2024-01-01',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MovieListTile(movie: movie, rank: 1)),
        ),
      );
      await tester.pump();
      expect(find.text('测试影片标题'), findsOneWidget);
      expect(find.text('SSIS-001'), findsOneWidget);
      expect(find.text('2024-01-01'), findsOneWidget);
      expect(find.byType(RatingBadge), findsOneWidget);
    });

    testWidgets('有预览图时渲染 PageView 轮播与圆点，无占位图', (tester) async {
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片',
        coverUrl: 'covers/test.jpg',
        previewImages: const ['shots/a.jpg', 'shots/b.jpg'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MovieListTile(movie: movie)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('movie-list-preview-pager')), findsOneWidget);
      expect(
        find.byKey(const Key('movie-list-preview-placeholder')),
        findsNothing,
      );
      expect(find.byType(PageView), findsOneWidget);
    });

    testWidgets('封面按宽度适配、预览图按高度适配，均不拉伸且只按高度解码', (tester) async {
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片',
        coverUrl: 'covers/test.jpg',
        previewImages: const ['shots/a.jpg', 'shots/b.jpg'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MovieListTile(movie: movie)),
        ),
      );
      await tester.pump();

      final images = tester
          .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
          .toList();
      expect(images, hasLength(2));
      // 第 1 张为封面（fitWidth），第 2 张为当前预览图（fitHeight）。
      expect(images[0].fit, BoxFit.fitWidth);
      expect(images[1].fit, BoxFit.fitHeight);
      for (final image in images) {
        expect(image.memCacheHeight, isNotNull);
        expect(image.memCacheHeight! > 0, isTrue);
        // 只指定高度：宽高同时指定会被 ResizeImage 精确拉伸。
        expect(image.memCacheWidth, isNull);
      }
    });

    testWidgets('无预览图时渲染占位图且不显示圆点', (tester) async {
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片',
        coverUrl: 'covers/test.jpg',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MovieListTile(movie: movie)),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('movie-list-preview-placeholder')),
        findsOneWidget,
      );
      expect(find.byType(PageView), findsNothing);
    });

    testWidgets('封面优先使用小封面 thumb_url', (tester) async {
      final movie = MovieSummary.fromJson({
        'id': '1',
        'number': 'SSIS-001',
        'title': '测试影片',
        'cover_url': 'covers/cover.jpg',
        'thumb_url': 'thumbs/thumb.jpg',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MovieListTile(movie: movie)),
        ),
      );

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage).first,
      );
      expect(image.imageUrl, endsWith('thumbs/thumb.jpg'));
    });

    testWidgets('小封面缺失时回退大封面 cover_url', (tester) async {
      for (final thumbUrl in [null, '']) {
        final movie = MovieSummary.fromJson({
          'id': '1',
          'number': 'SSIS-001',
          'title': '测试影片',
          'cover_url': 'covers/cover.jpg',
          'thumb_url': thumbUrl,
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: MovieListTile(movie: movie)),
          ),
        );

        final image = tester.widget<CachedNetworkImage>(
          find.byType(CachedNetworkImage).first,
        );
        expect(image.imageUrl, endsWith('covers/cover.jpg'));
      }
    });

    testWidgets('可播放标签：中字可播放/可播放/不可播放不显示', (tester) async {
      Future<void> pump({required bool canPlay, required int subtitle}) async {
        final movie = MovieSummary(
          id: '1',
          number: 'SSIS-001',
          title: '测试影片',
          coverUrl: 'covers/test.jpg',
          canPlay: canPlay,
          playSubtitle: subtitle,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: MovieListTile(movie: movie)),
          ),
        );
        await tester.pump();
      }

      await pump(canPlay: true, subtitle: 1);
      expect(find.text('中字可播放'), findsOneWidget);

      await pump(canPlay: true, subtitle: 0);
      expect(find.text('可播放'), findsOneWidget);
      expect(find.text('中字可播放'), findsNothing);

      await pump(canPlay: false, subtitle: 1);
      expect(find.byKey(const Key('movie-list-play-label')), findsNothing);
    });

    testWidgets('元信息状态标签按磁链/字幕/破解模型组合展示', (tester) async {
      Future<void> pump(MovieSummary movie) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: MovieListTile(movie: movie)),
          ),
        );
        await tester.pump();
      }

      const base = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片',
        coverUrl: 'covers/test.jpg',
      );

      await pump(
        MovieSummary(
          id: base.id,
          number: base.number,
          title: base.title,
          coverUrl: base.coverUrl,
          releaseDate: '2024-01-01',
          magnetsCount: 2,
          hasCnsub: true,
        ),
      );
      expect(find.text('SSIS-001'), findsOneWidget);
      expect(find.text('2024-01-01'), findsOneWidget);
      expect(find.text('含中字磁链'), findsOneWidget);

      await pump(
        MovieSummary(
          id: base.id,
          number: base.number,
          title: base.title,
          coverUrl: base.coverUrl,
          magnetsCount: 2,
          hasCnsub: true,
          crackMagnetModelName: 'LTX',
        ),
      );
      expect(find.text('含LTX磁链 字幕'), findsOneWidget);

      await pump(
        MovieSummary(
          id: base.id,
          number: base.number,
          title: base.title,
          coverUrl: base.coverUrl,
          magnetsCount: 2,
        ),
      );
      expect(find.text('含磁链'), findsOneWidget);

      await pump(
        MovieSummary(
          id: base.id,
          number: base.number,
          title: base.title,
          coverUrl: base.coverUrl,
          hasCnsub: true,
        ),
      );
      expect(find.text('字幕'), findsOneWidget);

      await pump(base);
      expect(find.text('SSIS-001'), findsOneWidget);
    });

    testWidgets('预览图左右滑动切换且不触发点击跳转', (tester) async {
      var tapped = 0;
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '测试影片',
        coverUrl: 'covers/test.jpg',
        previewImages: const ['shots/a.jpg', 'shots/b.jpg'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovieListTile(movie: movie, onTap: () => tapped++),
          ),
        ),
      );
      await tester.pump();
      final pager = find.byKey(const Key('movie-list-preview-pager'));
      await tester.fling(pager, const Offset(-200, 0), 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tapped, 0);
      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller!.page, closeTo(1, 0.01));
    });

    testWidgets('320dp 窄屏无 overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final movie = MovieSummary(
        id: '1',
        number: 'SSIS-001',
        title: '一个很长的影片标题用来测试在两行内截断不会撑破卡片布局的宽度',
        coverUrl: 'covers/test.jpg',
        releaseDate: '2024-01-01',
        previewImages: const ['shots/a.jpg', 'shots/b.jpg', 'shots/c.jpg'],
        canPlay: true,
        playSubtitle: 1,
        magnetsCount: 3,
        hasCnsub: true,
        crackMagnetModelName: 'LTX',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(children: [MovieListTile(movie: movie, rank: 101)]),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}

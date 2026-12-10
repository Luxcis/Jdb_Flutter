import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/core/providers/auth_provider.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';
import 'package:jade/core/widgets/empty_state.dart';
import 'package:jade/core/widgets/movie_card.dart';
import 'package:jade/features/home/screens/lucky_movies_screen.dart';
import 'package:jade/features/home/services/lucky_movies_service.dart';
import 'package:jade/router/app_router.dart';
import 'package:jade/router/routes.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<FakeAdapter> _setupAuthedApi(AuthProvider auth) async {
  SharedPreferences.setMockInitialValues({
    StorageKeys.baseUrl: 'https://jdforrepam.com',
    StorageKeys.apiDomains: ['https://jdforrepam.com'],
  });
  final prefs = await SharedPreferences.getInstance();
  final api = await ApiClient.create(
    prefs: prefs,
    tokenProvider: auth,
    onAuthError: () {
      unawaited(auth.logout());
      AppRouter.goLoginForAuthError();
    },
  );
  final adapter = FakeAdapter();
  api.setAdapterForTest(adapter);
  return adapter;
}

class _ScriptedLuckySource implements LuckyMoviesDataSource {
  final _queue = <Future<List<MovieSummary>> Function()>[];
  int requestCount = 0;

  void enqueueSuccess(List<MovieSummary> movies) =>
      _queue.add(() async => movies);

  void enqueueError(Object error) => _queue.add(() async => throw error);

  void enqueuePending(Completer<List<MovieSummary>> completer) =>
      _queue.add(() => completer.future);

  @override
  Future<List<MovieSummary>> getMovies() {
    requestCount++;
    if (_queue.isEmpty) return Future.value(const []);
    return _queue.removeAt(0)();
  }
}

List<MovieSummary> _movies(String prefix, {int count = 20}) => [
  for (var i = 0; i < count; i++)
    MovieSummary(
      id: '$prefix-$i',
      number: 'N-$prefix-$i',
      title: '影片 $prefix-$i',
      coverUrl: '',
    ),
];

const _shuffleKey = Key('lucky-movies-shuffle');

Future<void> _pumpPage(
  WidgetTester tester,
  LuckyMoviesDataSource source,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: LuckyMoviesScreen(dataSource: source)),
  );
  await tester.pump();
  await tester.pump();
}

int _gridItemCount(WidgetTester tester) =>
    tester
        .widget<SliverGrid>(find.byType(SliverGrid))
        .delegate
        .estimatedChildCount ??
    -1;

double _scrollOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

void main() {
  testWidgets('进入页面自动请求一次并展示整批影片网格', (tester) async {
    final source = _ScriptedLuckySource()..enqueueSuccess(_movies('A'));
    await _pumpPage(tester, source);

    expect(source.requestCount, 1);
    expect(find.text('随便看'), findsOneWidget);
    expect(find.byType(MovieCard), findsWidgets);
    expect(find.text('影片 A-0'), findsOneWidget);
    expect(_gridItemCount(tester), 20);
  });

  testWidgets('列表底部展示换一批按钮与图标', (tester) async {
    final source = _ScriptedLuckySource()..enqueueSuccess(_movies('A'));
    await _pumpPage(tester, source);

    await tester.scrollUntilVisible(find.byKey(_shuffleKey), 300);

    expect(find.byKey(_shuffleKey), findsOneWidget);
    expect(find.text('换一批'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(_shuffleKey),
        matching: find.byIcon(Icons.refresh),
      ),
      findsOneWidget,
    );
  });

  testWidgets('换一批成功后整批替换并滚动回顶部', (tester) async {
    final source = _ScriptedLuckySource()
      ..enqueueSuccess(_movies('A'))
      ..enqueueSuccess(_movies('B'));
    await _pumpPage(tester, source);

    await tester.scrollUntilVisible(find.byKey(_shuffleKey), 300);
    expect(_scrollOffset(tester), greaterThan(0));

    await tester.tap(find.byKey(_shuffleKey));
    await tester.pump();
    await tester.pump();

    expect(source.requestCount, 2);
    expect(_gridItemCount(tester), 20);
    expect(_scrollOffset(tester), 0);
    expect(find.text('影片 B-0'), findsOneWidget);
    expect(find.text('影片 A-0'), findsNothing);
  });

  testWidgets('换一批请求进行中禁用按钮且重复点击不新增请求', (tester) async {
    final source = _ScriptedLuckySource()..enqueueSuccess(_movies('A'));
    final pending = Completer<List<MovieSummary>>();
    source.enqueuePending(pending);
    await _pumpPage(tester, source);

    await tester.scrollUntilVisible(find.byKey(_shuffleKey), 300);
    await tester.tap(find.byKey(_shuffleKey));
    await tester.pump();

    expect(source.requestCount, 2);
    final button = tester.widget<TextButton>(find.byKey(_shuffleKey));
    expect(button.onPressed, isNull);

    await tester.tap(find.byKey(_shuffleKey), warnIfMissed: false);
    await tester.pump();
    expect(source.requestCount, 2);
    expect(
      find.descendant(
        of: find.byKey(_shuffleKey),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );

    pending.complete(_movies('B'));
    await tester.pump();
    await tester.pump();
    expect(find.text('影片 B-0'), findsOneWidget);
  });

  testWidgets('换一批失败保留当前列表并提示', (tester) async {
    final source = _ScriptedLuckySource()
      ..enqueueSuccess(_movies('A'))
      ..enqueueError(StateError('boom'));
    await _pumpPage(tester, source);

    await tester.scrollUntilVisible(find.byKey(_shuffleKey), 300);
    await tester.tap(find.byKey(_shuffleKey));
    await tester.pump();
    await tester.pump();

    expect(find.text('换一批失败，请重试'), findsOneWidget);
    expect(_gridItemCount(tester), 20);
    // 仍停留在原批次（A-19 位于当前滚动底部视口内），未被替换或追加。
    expect(find.text('影片 A-19'), findsOneWidget);
    final button = tester.widget<TextButton>(find.byKey(_shuffleKey));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('首次加载失败展示重试入口，点击后重新请求', (tester) async {
    final source = _ScriptedLuckySource()..enqueueError(StateError('boom'));
    await _pumpPage(tester, source);

    expect(find.text('加载失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    source.enqueueSuccess(_movies('A'));
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();

    expect(source.requestCount, 2);
    expect(find.text('影片 A-0'), findsOneWidget);
  });

  testWidgets('接口返回空列表时展示空状态', (tester) async {
    final source = _ScriptedLuckySource()..enqueueSuccess(const []);
    await _pumpPage(tester, source);

    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('点击影片卡片进入影片详情路由', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final source = _ScriptedLuckySource()..enqueueSuccess(_movies('A'));
    final router = GoRouter(
      initialLocation: '/lucky-movies',
      routes: [
        GoRoute(
          path: '/lucky-movies',
          builder: (_, _) => LuckyMoviesScreen(dataSource: source),
        ),
        GoRoute(
          path: '/movie/:id',
          builder: (_, state) =>
              Scaffold(body: Text('详情 ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('影片 A-0'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/movie/A-0');
  });

  testWidgets('未登录进入页面不被路由拦截，接口鉴权错误时跳转登录页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = await AuthProvider.create(
      prefs,
      secure: InMemorySecureValueStore(),
    );
    final adapter = await _setupAuthedApi(auth);
    adapter.enqueue(Endpoints.moviesLucky, {
      'success': 0,
      'action': 'JWTVerificationError',
      'message': '请登录帐号',
    });
    // 登录页进入时会自动获取验证码；这里预先 stub，避免定时器悬空。
    adapter.enqueue(Endpoints.authCaptcha, {'success': 0, 'message': '服务繁忙'});
    final router = AppRouter.build(initialLocation: AppRoutes.luckyMovies);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    // 进入时不被路由拦截，页面正常构建并发起请求。
    expect(router.state.uri.path, AppRoutes.luckyMovies);
    expect(find.text('随便看'), findsOneWidget);

    for (var i = 0; i < 10 && router.state.uri.path != AppRoutes.login; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(router.state.uri.path, AppRoutes.login);
    expect(router.state.uri.queryParameters['from'], AppRoutes.luckyMovies);

    // push 进入登录页：来源页保留在返回栈中。
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(router.state.uri.path, AppRoutes.luckyMovies);
    expect(find.text('随便看'), findsOneWidget);
  });

  testWidgets('已登录进入路由正常展示随便看页面', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = await AuthProvider.create(
      prefs,
      secure: InMemorySecureValueStore(),
    );
    await auth.login(token: 't', user: {'id': 1});
    final adapter = await _setupAuthedApi(auth);
    adapter.enqueue(Endpoints.moviesLucky, {
      'success': 1,
      'data': {
        'movies': [
          {
            'id': 'm1',
            'number': 'ABC-001',
            'title': '影片 A-0',
            'cover_url': 'cover.jpg',
          },
        ],
      },
    });
    final router = AppRouter.build(initialLocation: AppRoutes.luckyMovies);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    for (var i = 0; i < 10 && find.text('影片 A-0').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(router.state.uri.path, AppRoutes.luckyMovies);
    expect(find.text('随便看'), findsOneWidget);
    expect(find.text('影片 A-0'), findsOneWidget);
  });
}

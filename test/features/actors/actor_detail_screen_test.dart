import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/features/actors/screens/actor_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoOpTokenProvider implements TokenProvider {
  const _NoOpTokenProvider();
  @override
  String? get token => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<FakeAdapter> setupAdapter() async {
    final prefs = await SharedPreferences.getInstance();
    // ActorDetailScreen 通过 instanceOrNull 读取单例，必须走 create 而非 forTest。
    final api = await ApiClient.create(
      prefs: prefs,
      tokenProvider: const _NoOpTokenProvider(),
      onAuthError: () {},
    );
    final adapter = FakeAdapter();
    api.setAdapterForTest(adapter);
    return adapter;
  }

  void enqueueActorDetail(FakeAdapter adapter, {required bool hasCollected}) {
    adapter.enqueue('${Endpoints.actors}/a1', {
      'success': 1,
      'data': {
        'actor': {'id': 'a1', 'name': '三上悠亜', 'avatar': '', 'type': 0},
        'has_collected': hasCollected,
        'filter_tags': [
          {'id': 'f1', 'name': '名称筛选', 'videos_count': 2},
        ],
        // 非空 tags 复现线上崩溃路径：收藏成功后的本地状态更新曾用
        // fromJson(toJson()) 往返，ActorTagItem 对象列表会触发类型转换异常。
        'tags': [
          {'id': 't1', 'name': '标签', 'videos_count': 3},
        ],
      },
    });
  }

  void enqueueEmptyMovies(FakeAdapter adapter) {
    adapter.enqueue(Endpoints.moviesTags, {
      'success': 1,
      'data': {
        'movies': <Map<String, dynamic>>[],
        'current_page': 1,
        'total_pages': 1,
      },
    });
  }

  // 页面含 CachedImage 头像，占位 spinner 永不停止，用有界 pump 序列推进。
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> pumpDetailPage(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ActorDetailScreen(id: 'a1')),
    );
    await settle(tester);
  }

  testWidgets('已收藏演员进入详情页心形初始为实心', (tester) async {
    final adapter = await setupAdapter();
    enqueueActorDetail(adapter, hasCollected: true);
    enqueueEmptyMovies(adapter);

    await pumpDetailPage(tester);

    expect(find.text('三上悠亜'), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsNothing);
  });

  testWidgets('点击空心收藏按钮后请求成功并切换为实心', (tester) async {
    final adapter = await setupAdapter();
    enqueueActorDetail(adapter, hasCollected: false);
    enqueueEmptyMovies(adapter);
    adapter.enqueue('${Endpoints.actors}/a1/collect_actions', {
      'success': 1,
      'data': null,
    });

    await pumpDetailPage(tester);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);

    await tester.tap(find.byTooltip('收藏'));
    await settle(tester);

    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsNothing);
    expect(find.text('已收藏'), findsOneWidget);

    final request = adapter.requests.singleWhere(
      (r) => r.path == '${Endpoints.actors}/a1/collect_actions',
    );
    expect(request.method, 'POST');
    expect(request.data, isA<FormData>());
    expect(Map.fromEntries((request.data as FormData).fields), {
      'name': 'collect',
    });
  });

  testWidgets('点击实心收藏按钮后取消收藏并切换为空心', (tester) async {
    final adapter = await setupAdapter();
    enqueueActorDetail(adapter, hasCollected: true);
    enqueueEmptyMovies(adapter);
    adapter.enqueue('${Endpoints.actors}/a1/collect_actions', {
      'success': 1,
      'data': null,
    });

    await pumpDetailPage(tester);

    await tester.tap(find.byTooltip('取消收藏'));
    await settle(tester);

    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.text('已取消收藏'), findsOneWidget);

    final request = adapter.requests.singleWhere(
      (r) => r.path == '${Endpoints.actors}/a1/collect_actions',
    );
    expect(Map.fromEntries((request.data as FormData).fields), {
      'name': 'uncollect',
    });
  });

  testWidgets('收藏请求失败时状态不切换并提示', (tester) async {
    final adapter = await setupAdapter();
    enqueueActorDetail(adapter, hasCollected: false);
    enqueueEmptyMovies(adapter);
    adapter.throwFirst(
      '${Endpoints.actors}/a1/collect_actions',
      DioException(
        requestOptions: RequestOptions(
          path: '${Endpoints.actors}/a1/collect_actions',
        ),
        error: 'ParameterInvalid: name',
      ),
    );

    await pumpDetailPage(tester);

    await tester.tap(find.byTooltip('收藏'));
    await settle(tester);

    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.text('操作失败，请重试'), findsOneWidget);
  });

  testWidgets('加载失败展示中文错误文案与重试按钮，重试成功后展示内容', (tester) async {
    final adapter = await setupAdapter();
    adapter.throwFirst(
      '${Endpoints.actors}/a1',
      DioException(
        requestOptions: RequestOptions(path: '${Endpoints.actors}/a1'),
        type: DioExceptionType.connectionError,
        error: 'Connection refused',
      ),
    );
    enqueueActorDetail(adapter, hasCollected: false);
    enqueueEmptyMovies(adapter);

    await pumpDetailPage(tester);

    expect(find.text('网络连接失败，请检查网络'), findsOneWidget);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('Connection refused'), findsNothing);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await settle(tester);

    expect(find.text('三上悠亜'), findsOneWidget);
    expect(find.text('网络连接失败，请检查网络'), findsNothing);
  });

  testWidgets('长按演员名称弹出复制菜单，复制内容写入剪贴板', (tester) async {
    final adapter = await setupAdapter();
    enqueueActorDetail(adapter, hasCollected: false);
    enqueueEmptyMovies(adapter);

    final clipboardCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        clipboardCalls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await pumpDetailPage(tester);

    await tester.longPress(find.text('三上悠亜'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('复制'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('全选'), findsOneWidget);

    await tester.tap(find.text('全选'));
    await tester.pump();
    await tester.tap(find.text('复制'));
    await tester.pump();

    final setData = clipboardCalls.singleWhere(
      (call) => call.method == 'Clipboard.setData',
    );
    expect((setData.arguments as Map)['text'], '三上悠亜');
  });

  testWidgets('服务端返回中文 message 时错误态直接展示该文案', (tester) async {
    final adapter = await setupAdapter();
    adapter.enqueue('${Endpoints.actors}/a1', {
      'success': 0,
      'action': 'ParameterInvalid',
      'message': '演员不存在',
    });

    await pumpDetailPage(tester);

    expect(find.text('演员不存在'), findsOneWidget);
    expect(find.textContaining('ApiException'), findsNothing);
    expect(find.text('重试'), findsOneWidget);
  });
}

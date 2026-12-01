import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/features/rankings/services/ranking_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 创建测试用 ApiClient，装配 ResponseInterceptor 以解包 success/data。
Future<ApiClient> _createTestApi(FakeAdapter adapter) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('key_baseurl', 'https://jdforrepam.com');
  await prefs.setStringList('key_api_domains', ['https://jdforrepam.com']);
  final dm = await DomainManager.load(prefs);
  final dio = Dio(BaseOptions(baseUrl: dm.currentUrl));
  dio.httpClientAdapter = adapter;
  dio.interceptors.add(ResponseInterceptor(onAuthError: () {}));
  return ApiClient.forTest(dio: dio, domainManager: dm);
}

Map<String, dynamic> _movie(int rank, {Object? ranking}) => {
  'id': 'm-$rank',
  'number': 'M-$rank',
  'title': 'Movie $rank',
  'cover_url': 'cover.jpg',
  'ranking': ?ranking,
};

void _ok(FakeAdapter adapter, String path, Map<String, dynamic> data) {
  adapter.enqueue(path, {'success': 1, 'data': data});
}

List<Map<String, dynamic>> _movies(int from, int to) => [
  for (var rank = from; rank <= to; rank++) _movie(rank),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('综合榜单单页加载', () {
    late FakeAdapter adapter;
    late RankingService service;

    setUp(() async {
      adapter = FakeAdapter();
      service = RankingService(await _createTestApi(adapter));
    });

    test('满页时也只加载一页，不推断下一页', () async {
      _ok(adapter, Endpoints.rankings, {
        'movies': _movies(1, 20),
        'current_page': 1,
      });

      final result = await service.getRanking(type: '0');

      expect(result.items, hasLength(20));
      expect(result.currentPage, 1);
      expect(result.totalPages, 1);
    });

    test('请求不携带页码', () async {
      _ok(adapter, Endpoints.rankings, {
        'movies': _movies(1, 3),
        'current_page': 1,
      });

      await service.getRanking(type: '0', period: 'weekly');

      final query = adapter.requests.last.uri.queryParameters;
      expect(query['type'], '0');
      expect(query['period'], 'weekly');
      expect(query.containsKey('page'), isFalse);
    });

    test('响应携带 total_pages 时仍按单页处理', () async {
      _ok(adapter, Endpoints.rankings, {
        'movies': _movies(1, 3),
        'current_page': 1,
        'total_pages': 9,
      });

      final result = await service.getRanking(type: '0');

      expect(result.currentPage, 1);
      expect(result.totalPages, 1);
    });

    test('播放榜请求不携带页码，按单页处理', () async {
      _ok(adapter, Endpoints.rankingsPlayback, {
        'movies': _movies(1, 20),
        'current_page': 1,
      });

      final result = await service.getPlayback();

      expect(result.items, hasLength(20));
      expect(result.totalPages, 1);
      expect(
        adapter.requests.last.uri.queryParameters.containsKey('page'),
        isFalse,
      );
    });
  });

  group('Top250 响应解析', () {
    late FakeAdapter adapter;
    late RankingService service;

    setUp(() async {
      adapter = FakeAdapter();
      service = RankingService(await _createTestApi(adapter));
    });

    test('解析服务端 ranking 字段，缺失时为 null', () async {
      _ok(adapter, Endpoints.moviesTop, {
        'movies': [_movie(1, ranking: 1), _movie(4, ranking: '4'), _movie(7)],
        'current_page': 1,
      });

      final result = await service.getTop250();

      expect(result.items.map((movie) => movie.ranking), [1, 4, null]);
    });

    test('满页 50 条且缺少 total_pages 时 totalPages 为 2', () async {
      _ok(adapter, Endpoints.moviesTop, {'movies': _movies(1, 50)});

      final result = await service.getTop250();

      expect(result.items, hasLength(50));
      expect(result.totalPages, 2);
    });
  });
}

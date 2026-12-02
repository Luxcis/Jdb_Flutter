import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/features/home/services/lucky_movies_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('请求 lucky 路径且不携带任何查询参数', () async {
    final fixture = await _buildFixture();
    fixture.adapter.enqueue(Endpoints.moviesLucky, {
      'success': 1,
      'data': {'movies': []},
    });

    await fixture.service.getMovies();

    final request = fixture.adapter.requests.single;
    expect(request.method, 'GET');
    expect(request.path, Endpoints.moviesLucky);
    expect(request.path, '/api/v1/movies/lucky');
    expect(request.queryParameters, isEmpty);
    expect(request.uri.query, isEmpty);
  });

  test('解析整批 20 条影片摘要并保留字段', () async {
    final fixture = await _buildFixture();
    fixture.adapter.enqueue(Endpoints.moviesLucky, {
      'success': 1,
      'data': {
        'movies': [
          for (var i = 0; i < 20; i++)
            {
              'id': 'm$i',
              'number': 'SSIS-$i',
              'title': '影片 $i',
              'thumb_url': 'thumb$i.jpg',
              'cover_url': 'cover$i.jpg',
              'release_date': '2026-08-01',
              'score': '4.5',
            },
        ],
      },
    });

    final movies = await fixture.service.getMovies();

    expect(movies, hasLength(20));
    expect(movies.first.id, 'm0');
    expect(movies.first.number, 'SSIS-0');
    expect(movies.first.title, '影片 0');
    expect(movies.first.thumbUrl, 'thumb0.jpg');
    expect(movies.first.coverUrl, 'cover0.jpg');
    expect(movies.first.score, 4.5);
  });

  test('兼容 items 数组键', () async {
    final fixture = await _buildFixture();
    fixture.adapter.enqueue(Endpoints.moviesLucky, {
      'success': 1,
      'data': {
        'items': [
          {
            'id': 'm1',
            'number': 'ABC-001',
            'title': '兼容影片',
            'thumb_url': 'thumb.jpg',
          },
        ],
      },
    });

    final movies = await fixture.service.getMovies();

    expect(movies.single.id, 'm1');
    expect(movies.single.coverUrl, 'thumb.jpg');
  });

  test('请求失败时向上抛出异常', () async {
    final fixture = await _buildFixture();
    fixture.adapter.enqueue(Endpoints.moviesLucky, {
      'success': 0,
      'action': 'ParameterInvalid',
      'message': '请求参数有误',
    }, statusCode: 400);

    await expectLater(fixture.service.getMovies(), throwsA(anything));
  });
}

Future<({FakeAdapter adapter, LuckyMoviesService service})>
_buildFixture() async {
  final preferences = await SharedPreferences.getInstance();
  final domainManager = await DomainManager.load(preferences);
  final adapter = FakeAdapter();
  final dio = Dio(BaseOptions(baseUrl: domainManager.currentUrl))
    ..httpClientAdapter = adapter
    ..interceptors.add(ResponseInterceptor(onAuthError: () {}));
  final api = ApiClient.forTest(dio: dio, domainManager: domainManager);
  return (adapter: adapter, service: LuckyMoviesService(api));
}

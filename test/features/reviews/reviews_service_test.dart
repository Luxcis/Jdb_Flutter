import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/features/reviews/models/review_period.dart';
import 'package:jade/features/reviews/services/reviews_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Fixture {
  const _Fixture({required this.adapter, required this.service});
  final FakeAdapter adapter;
  final ReviewsService service;
}

class _TokenProvider implements TokenProvider {
  const _TokenProvider(this.token);

  @override
  final String? token;
}

Future<_Fixture> _createFixture({
  bool authenticated = false,
  void Function()? onAuthError,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final dm = await DomainManager.load(prefs);
  final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'));
  dio.interceptors.add(ResponseInterceptor(onAuthError: onAuthError ?? () {}));
  final api = ApiClient.forTest(
    dio: dio,
    domainManager: dm,
    tokenProvider: _TokenProvider(authenticated ? 'token' : null),
  );
  final adapter = FakeAdapter();
  dio.httpClientAdapter = adapter;
  return _Fixture(adapter: adapter, service: ReviewsService(api));
}

Map<String, dynamic> _response(int count) => {
  'success': 1,
  'data': {
    'reviews': [
      for (var index = 0; index < count; index++)
        {
          'id': index + 1,
          'username': '作者$index',
          'watched_count': 3,
          'content': '内容$index',
          'score': 5,
          'likes_count': 10,
          'created_at': '2026-08-05',
          'movie': {
            'id': 'm$index',
            'number': 'ABC-00$index',
            'title': '影片$index',
            'thumb_url': 'cover-$index.jpg',
            'release_date': '2026-08-05',
          },
        },
    ],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('六周期取值映射', () {
    expect(ReviewPeriod.values.map((period) => period.value), [
      'latest',
      'weekly',
      'monthly',
      'quarterly',
      'yearly',
      'all',
    ]);
  });

  test('携带 period/page/limit 并解析 movie', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsHotly, _response(1));

    final result = await fixture.service.getHotReviews(
      period: ReviewPeriod.quarterly,
      page: 2,
    );

    expect(fixture.adapter.requests.single.uri.queryParameters, {
      'period': 'quarterly',
      'page': '2',
      'limit': '20',
    });
    final review = result.items.single;
    expect(review.author?.name, '作者0');
    expect(review.movie?.number, 'ABC-000');
    expect(review.movie?.title, '影片0');
    expect(review.movie?.releaseDate, '2026-08-05');
  });

  test('满 20 条时推断存在下一页', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsHotly, _response(20));

    final result = await fixture.service.getHotReviews(
      period: ReviewPeriod.all,
    );

    expect(result.currentPage, 1);
    expect(result.totalPages, 2);
  });

  test('不足 20 条时视为最后一页', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsHotly, _response(5));

    final result = await fixture.service.getHotReviews(
      period: ReviewPeriod.all,
    );

    expect(result.currentPage, 1);
    expect(result.totalPages, 1);
  });

  test('空列表时不再分页', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsHotly, _response(0));

    final result = await fixture.service.getHotReviews(
      period: ReviewPeriod.all,
    );

    expect(result.items, isEmpty);
    expect(result.totalPages, 1);
  });

  test('discover 请求无查询参数并解析 movie', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsDiscover, _response(2));

    final reviews = await fixture.service.getDiscoverReviews();

    final request = fixture.adapter.requests.single;
    expect(request.path, Endpoints.reviewsDiscover);
    expect(request.queryParameters, isEmpty);
    expect(reviews, hasLength(2));
    expect(reviews.first.author?.name, '作者0');
    expect(reviews.first.movie?.number, 'ABC-000');
    expect(reviews.first.movie?.title, '影片0');
  });

  test('discover 兼容 items 数组键', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsDiscover, {
      'success': 1,
      'data': {
        'items': [
          {
            'id': 9,
            'username': '随机作者',
            'content': '随机内容',
            'score': 4,
            'likes_count': 3,
            'movie': {'id': 'm9', 'number': 'XYZ-009'},
          },
        ],
      },
    });

    final reviews = await fixture.service.getDiscoverReviews();

    expect(reviews, hasLength(1));
    expect(reviews.single.author?.name, '随机作者');
    expect(reviews.single.movie?.number, 'XYZ-009');
  });

  test('discover 请求错误向上抛出', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.reviewsDiscover, {
      'success': 0,
      'action': 'JWTVerificationError',
      'message': '请登录帐号',
    });

    expect(fixture.service.getDiscoverReviews(), throwsA(isA<DioException>()));
  });

  test('未登录 discover 鉴权失败不触发全局鉴权处理', () async {
    var authErrorCount = 0;
    final fixture = await _createFixture(onAuthError: () => authErrorCount++);
    fixture.adapter.enqueue(Endpoints.reviewsDiscover, {
      'success': 0,
      'action': 'JWTVerificationError',
      'message': '请登录帐号',
    });

    await expectLater(
      fixture.service.getDiscoverReviews(),
      throwsA(isA<DioException>()),
    );
    expect(authErrorCount, 0);
  });

  test('已登录 discover 鉴权失败仍触发全局鉴权处理', () async {
    var authErrorCount = 0;
    final fixture = await _createFixture(
      authenticated: true,
      onAuthError: () => authErrorCount++,
    );
    fixture.adapter.enqueue(Endpoints.reviewsDiscover, {
      'success': 0,
      'action': 'JWTVerificationError',
      'message': '请登录帐号',
    });

    await expectLater(
      fixture.service.getDiscoverReviews(),
      throwsA(isA<DioException>()),
    );
    expect(authErrorCount, 1);
  });
}

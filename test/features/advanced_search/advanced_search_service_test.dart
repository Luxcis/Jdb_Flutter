import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('高级检索请求路径、必发参数与分页响应解析', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.advancedSearch, {
      'success': 1,
      'data': {
        'movies': [
          {'id': 'movie-1', 'number': 'ABP-001', 'cover_url': 'cover.jpg'},
        ],
        'current_page': 2,
        'total_pages': 4,
        'total_count': 150,
      },
    });

    final result = await fixture.service.searchMovies(
      const AdvancedSearchQuery(
        type: AdvancedSearchType.uncensored,
        conditions: {AdvancedSearchCondition.canPlay},
      ),
      page: 2,
    );

    expect(fixture.adapter.requests.single.path, Endpoints.advancedSearch);
    expect(fixture.adapter.requests.single.queryParameters, {
      'type': 1,
      'qm': 'all',
      'sort_by': 'relevance',
      'page': 2,
      'limit': 48,
      'can_play': '1',
    });
    expect(result.currentPage, 2);
    expect(result.totalPages, 4);
    expect(result.total, 150);
    expect(result.items.single.number, 'ABP-001');
  });

  test('联想请求携带 kind/q/type 并解析条目字段', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.advancedSearchSuggestions, {
      'success': 1,
      'data': {
        'kind': 'actor',
        'items': [
          {
            'id': 12,
            'name': '妃光莉',
            'other_name': '彩月あかり,岩佐めい',
            'avatar_url': 'actors/12.jpg',
            'type': 1,
            'videos_count': '44',
          },
        ],
      },
    });

    final items = await fixture.service.suggest(
      kind: AdvancedSearchKind.actor,
      query: '彩月',
      type: 0,
      cancelToken: CancelToken(),
    );

    expect(fixture.adapter.requests.single.queryParameters, {
      'kind': 'actor',
      'q': '彩月',
      'type': 0,
    });
    expect(items.single.id, '12');
    expect(items.single.name, '妃光莉');
    expect(items.single.otherName, '彩月あかり,岩佐めい');
    expect(items.single.avatarUrl, 'actors/12.jpg');
    expect(items.single.videosCount, 44);
  });

  test('标签接口按类型拉取并解析分组', () async {
    final fixture = await _createFixture();
    fixture.adapter.enqueue(Endpoints.tagsV2, {
      'success': 1,
      'data': {
        'tags': [
          {
            'category': '类别',
            'category_id': 'c1',
            'tags': [
              {'id': 't1', 'name': '魔鬼系', 'videos_count': 10},
            ],
          },
        ],
      },
    });

    final groups = await fixture.service.getTags(type: 2);

    expect(fixture.adapter.requests.single.queryParameters, {'type': 2});
    expect(groups.single.category, '类别');
    expect(groups.single.tags.single.id, 't1');
    expect(groups.single.tags.single.name, '魔鬼系');
  });

  test('不可用数据源返回空结果', () async {
    const source = UnavailableAdvancedSearchDataSource();

    final result = await source.searchMovies(const AdvancedSearchQuery());
    final suggestions = await source.suggest(
      kind: AdvancedSearchKind.maker,
      query: 'abcd',
      type: 0,
    );
    final tags = await source.getTags(type: 0);

    expect(result.items, isEmpty);
    expect(suggestions, isEmpty);
    expect(tags, isEmpty);
  });
}

Future<({FakeAdapter adapter, AdvancedSearchService service})>
_createFixture() async {
  final preferences = await SharedPreferences.getInstance();
  final domainManager = await DomainManager.load(preferences);
  final adapter = FakeAdapter();
  final dio = Dio(BaseOptions(baseUrl: domainManager.currentUrl))
    ..httpClientAdapter = adapter
    ..interceptors.add(ResponseInterceptor(onAuthError: () {}));
  final api = ApiClient.forTest(dio: dio, domainManager: domainManager);
  return (adapter: adapter, service: AdvancedSearchService(api));
}

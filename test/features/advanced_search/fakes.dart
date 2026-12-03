import 'package:dio/dio.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';
import 'package:jade/features/advanced_search/services/advanced_search_service.dart';

typedef SearchHandler =
    Future<PagedResult<MovieSummary>> Function(
      AdvancedSearchQuery query,
      int page,
    );
typedef SuggestHandler =
    Future<List<AdvancedSearchItem>> Function(
      AdvancedSearchKind kind,
      String query,
      int type,
      CancelToken? cancelToken,
    );
typedef TagsHandler = Future<List<AdvancedSearchTagGroup>> Function(int type);

/// 可配置的高级检索数据源，记录调用参数供断言。
class FakeAdvancedSearchDataSource implements AdvancedSearchDataSource {
  FakeAdvancedSearchDataSource({
    this.searchHandler,
    this.suggestHandler,
    this.tagsHandler,
  });

  SearchHandler? searchHandler;
  SuggestHandler? suggestHandler;
  TagsHandler? tagsHandler;

  final List<({AdvancedSearchQuery query, int page})> searchCalls = [];
  final List<({AdvancedSearchKind kind, String query, int type})> suggestCalls =
      [];
  final List<int> tagCalls = [];

  @override
  Future<PagedResult<MovieSummary>> searchMovies(
    AdvancedSearchQuery query, {
    int page = 1,
  }) {
    searchCalls.add((query: query, page: page));
    final handler = searchHandler;
    if (handler != null) return handler(query, page);
    return Future.value(
      PagedResult(
        items: const [],
        currentPage: page,
        totalPages: page,
        total: 0,
      ),
    );
  }

  @override
  Future<List<AdvancedSearchItem>> suggest({
    required AdvancedSearchKind kind,
    required String query,
    required int type,
    CancelToken? cancelToken,
  }) {
    suggestCalls.add((kind: kind, query: query, type: type));
    final handler = suggestHandler;
    if (handler != null) return handler(kind, query, type, cancelToken);
    return Future.value(const []);
  }

  @override
  Future<List<AdvancedSearchTagGroup>> getTags({required int type}) {
    tagCalls.add(type);
    final handler = tagsHandler;
    if (handler != null) return handler(type);
    return Future.value(const []);
  }
}

MovieSummary fakeMovie(int index, {String prefix = 'ABP'}) => MovieSummary(
  id: 'movie-$index',
  number: '$prefix-${index.toString().padLeft(3, '0')}',
  title: '影片 $index',
  coverUrl: '',
);

AdvancedSearchItem fakeItem(
  String id,
  String name, {
  String? otherName,
  int videosCount = 0,
}) => AdvancedSearchItem(
  id: id,
  name: name,
  otherName: otherName,
  videosCount: videosCount,
);

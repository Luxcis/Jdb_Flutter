import 'package:dio/dio.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/core/models/paged_result.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/features/advanced_search/models/advanced_search_query.dart';

abstract interface class AdvancedSearchDataSource {
  Future<PagedResult<MovieSummary>> searchMovies(
    AdvancedSearchQuery query, {
    int page = 1,
  });

  Future<List<AdvancedSearchItem>> suggest({
    required AdvancedSearchKind kind,
    required String query,
    required int type,
    CancelToken? cancelToken,
  });

  Future<List<AdvancedSearchTagGroup>> getTags({required int type});
}

class AdvancedSearchService implements AdvancedSearchDataSource {
  AdvancedSearchService(this._api);

  /// 从全局 ApiClient 单例解析数据源；未初始化时返回空态数据源。
  static AdvancedSearchDataSource resolve() {
    final api = ApiClient.instanceOrNull;
    return api == null
        ? const UnavailableAdvancedSearchDataSource()
        : AdvancedSearchService(api);
  }

  final ApiClient _api;

  @override
  Future<PagedResult<MovieSummary>> searchMovies(
    AdvancedSearchQuery query, {
    int page = 1,
  }) async {
    final response = await _api.get(
      Endpoints.advancedSearch,
      queryParameters: query.toApiQuery(page: page),
    );
    return apiPageResult(
      response.data,
      keys: const ['movies', 'items'],
      page: page,
      pageSize: AdvancedSearchQuery.pageSize,
      fromJson: (json) =>
          MovieSummary.fromJson(normalizeMovieSummaryJson(json)),
    );
  }

  @override
  Future<List<AdvancedSearchItem>> suggest({
    required AdvancedSearchKind kind,
    required String query,
    required int type,
    CancelToken? cancelToken,
  }) async {
    final response = await _api.get(
      Endpoints.advancedSearchSuggestions,
      queryParameters: {'kind': kind.value, 'q': query, 'type': type},
      cancelToken: cancelToken,
    );
    return apiList(response.data, const [
      'items',
    ]).map(AdvancedSearchItem.fromJson).toList(growable: false);
  }

  @override
  Future<List<AdvancedSearchTagGroup>> getTags({required int type}) async {
    final response = await _api.get(
      Endpoints.tagsV2,
      queryParameters: {'type': type},
    );
    return apiList(response.data, const [
      'tags',
    ]).map(AdvancedSearchTagGroup.fromJson).toList(growable: false);
  }
}

/// 无 API 客户端（未初始化连接）时的兜底：返回空结果，页面按空态展示。
class UnavailableAdvancedSearchDataSource implements AdvancedSearchDataSource {
  const UnavailableAdvancedSearchDataSource();

  @override
  Future<PagedResult<MovieSummary>> searchMovies(
    AdvancedSearchQuery query, {
    int page = 1,
  }) async => PagedResult(
    items: const [],
    currentPage: page,
    totalPages: page,
    total: 0,
  );

  @override
  Future<List<AdvancedSearchItem>> suggest({
    required AdvancedSearchKind kind,
    required String query,
    required int type,
    CancelToken? cancelToken,
  }) async => const [];

  @override
  Future<List<AdvancedSearchTagGroup>> getTags({required int type}) async =>
      const [];
}

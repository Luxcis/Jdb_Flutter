import 'package:jade/core/models/movie.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/api_data.dart';
import 'package:jade/core/network/endpoints.dart';

/// 「随便看」随机影片数据源：一次请求返回一整批影片，无分页。
abstract interface class LuckyMoviesDataSource {
  Future<List<MovieSummary>> getMovies();
}

/// 装配点判空：无可用连接时返回不可用数据源（空批）。
LuckyMoviesDataSource defaultLuckyMoviesDataSource() =>
    switch (ApiClient.instanceOrNull) {
      final api? => LuckyMoviesService(api),
      null => const UnavailableLuckyMoviesDataSource(),
    };

class LuckyMoviesService implements LuckyMoviesDataSource {
  LuckyMoviesService(this._api);

  final ApiClient _api;

  @override
  Future<List<MovieSummary>> getMovies() async {
    // 接口契约：GET /api/v1/movies/lucky，不携带任何查询参数。
    final response = await _api.get(Endpoints.moviesLucky);
    return apiList(response.data, const ['movies', 'items', 'data'])
        .map((json) => MovieSummary.fromJson(normalizeMovieSummaryJson(json)))
        .toList(growable: false);
  }
}

class UnavailableLuckyMoviesDataSource implements LuckyMoviesDataSource {
  const UnavailableLuckyMoviesDataSource();

  @override
  Future<List<MovieSummary>> getMovies() async => const [];
}

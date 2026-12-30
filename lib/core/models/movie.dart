import 'package:jade/core/models/actor.dart';
import 'package:jade/core/models/review.dart';
import 'package:jade/core/models/tag.dart';
import 'package:json_annotation/json_annotation.dart';

part 'movie.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake)
class MovieSummary {
  const MovieSummary({
    required this.id,
    required this.number,
    required this.title,
    required this.coverUrl,
    this.thumbUrl,
    this.releaseDate,
    this.duration,
    this.score,
    this.ranking,
    this.previewImages = const [],
    this.canPlay = false,
    this.playSubtitle = 0,
    this.hasCnsub = false,
    this.magnetsCount = 0,
    this.crackMagnetModelName,
  });
  final String id;
  final String number;
  final String title;
  final String coverUrl;
  final String? thumbUrl;
  final String? releaseDate;
  final int? duration;
  final double? score;

  /// 服务端返回的榜单名次。仅榜单类响应携带；过滤（如「未标看过」）后可跳号。
  final int? ranking;

  /// 预览图 URL 列表（`preview_images` 条目优先 `large_url`，缺失回退 `thumb_url`）。
  final List<String> previewImages;

  /// 是否可在线播放（`can_play`）。
  final bool canPlay;

  /// 播放字幕：非 0 表示播放时带中文字幕（`play_subtitle`）。
  final int playSubtitle;

  /// 是否有中文字幕（`has_cnsub`）。
  final bool hasCnsub;

  /// 当前总磁链数（`magnets_count`）。
  final int magnetsCount;

  /// 破解磁链模型名称（`crack_magnet_model.name`，如 `LTX`）。
  final String? crackMagnetModelName;

  factory MovieSummary.fromJson(Map<String, dynamic> json) =>
      _$MovieSummaryFromJson(json);
  Map<String, dynamic> toJson() => _$MovieSummaryToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class MovieDetail extends MovieSummary {
  const MovieDetail({
    required super.id,
    required super.number,
    required super.title,
    required super.coverUrl,
    super.thumbUrl,
    super.releaseDate,
    super.duration,
    super.score,
    super.ranking,
    this.previewVideoUrl,
    this.type = 0,
    this.numberLetter,
    this.directorId,
    this.director,
    this.makerId,
    this.maker,
    this.publisherId,
    this.publisher,
    this.seriesId,
    this.series,
    this.actors = const [],
    this.screenshots = const [],
    this.actorMovies = const [],
    this.relativeMovies = const [],
    this.tags = const [],
    this.tagItems = const [],
    this.topRankings = const [],
    this.review,
    this.magnetCount = 0,
    this.wantWatchCount = 0,
    this.watchedCount = 0,
    this.playable = false,
    this.hasSubtitle = false,
  });

  final int type;
  final String? previewVideoUrl;
  final String? numberLetter;
  final String? directorId;
  final String? director;
  final String? makerId;
  final String? maker;
  final String? publisherId;
  final String? publisher;
  final String? seriesId;
  final String? series;
  final List<ActorSummary> actors;
  final List<String> screenshots;
  final List<MovieSummary> actorMovies;
  final List<MovieSummary> relativeMovies;
  final List<String> tags;
  @JsonKey(includeToJson: false)
  final List<Tag> tagItems;
  final List<TopRanking> topRankings;

  /// 当前登录用户的影评状态；尚未标记该影片时为 `null`。
  @JsonKey(includeToJson: false)
  final Review? review;
  final int magnetCount;
  final int wantWatchCount;
  final int watchedCount;
  final bool playable;
  final bool hasSubtitle;
  factory MovieDetail.fromJson(Map<String, dynamic> json) =>
      _$MovieDetailFromJson(json);
  @override
  Map<String, dynamic> toJson() => _$MovieDetailToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class TopRanking {
  const TopRanking({this.ranking, this.title, this.topType});

  final int? ranking;
  final String? title;
  final int? topType;

  factory TopRanking.fromJson(Map<String, dynamic> json) =>
      _$TopRankingFromJson(json);
  Map<String, dynamic> toJson() => _$TopRankingToJson(this);
}

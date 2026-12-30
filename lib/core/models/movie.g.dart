// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'movie.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MovieSummary _$MovieSummaryFromJson(Map<String, dynamic> json) => MovieSummary(
  id: json['id'] as String,
  number: json['number'] as String,
  title: json['title'] as String,
  coverUrl: json['cover_url'] as String,
  thumbUrl: json['thumb_url'] as String?,
  releaseDate: json['release_date'] as String?,
  duration: (json['duration'] as num?)?.toInt(),
  score: (json['score'] as num?)?.toDouble(),
  ranking: (json['ranking'] as num?)?.toInt(),
  previewImages:
      (json['preview_images'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  canPlay: json['can_play'] as bool? ?? false,
  playSubtitle: (json['play_subtitle'] as num?)?.toInt() ?? 0,
  hasCnsub: json['has_cnsub'] as bool? ?? false,
  magnetsCount: (json['magnets_count'] as num?)?.toInt() ?? 0,
  crackMagnetModelName: json['crack_magnet_model_name'] as String?,
);

Map<String, dynamic> _$MovieSummaryToJson(MovieSummary instance) =>
    <String, dynamic>{
      'id': instance.id,
      'number': instance.number,
      'title': instance.title,
      'cover_url': instance.coverUrl,
      'thumb_url': instance.thumbUrl,
      'release_date': instance.releaseDate,
      'duration': instance.duration,
      'score': instance.score,
      'ranking': instance.ranking,
      'preview_images': instance.previewImages,
      'can_play': instance.canPlay,
      'play_subtitle': instance.playSubtitle,
      'has_cnsub': instance.hasCnsub,
      'magnets_count': instance.magnetsCount,
      'crack_magnet_model_name': instance.crackMagnetModelName,
    };

MovieDetail _$MovieDetailFromJson(Map<String, dynamic> json) => MovieDetail(
  id: json['id'] as String,
  number: json['number'] as String,
  title: json['title'] as String,
  coverUrl: json['cover_url'] as String,
  thumbUrl: json['thumb_url'] as String?,
  releaseDate: json['release_date'] as String?,
  duration: (json['duration'] as num?)?.toInt(),
  score: (json['score'] as num?)?.toDouble(),
  ranking: (json['ranking'] as num?)?.toInt(),
  previewVideoUrl: json['preview_video_url'] as String?,
  type: (json['type'] as num?)?.toInt() ?? 0,
  numberLetter: json['number_letter'] as String?,
  directorId: json['director_id'] as String?,
  director: json['director'] as String?,
  makerId: json['maker_id'] as String?,
  maker: json['maker'] as String?,
  publisherId: json['publisher_id'] as String?,
  publisher: json['publisher'] as String?,
  seriesId: json['series_id'] as String?,
  series: json['series'] as String?,
  actors:
      (json['actors'] as List<dynamic>?)
          ?.map((e) => ActorSummary.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  screenshots:
      (json['screenshots'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  actorMovies:
      (json['actor_movies'] as List<dynamic>?)
          ?.map((e) => MovieSummary.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  relativeMovies:
      (json['relative_movies'] as List<dynamic>?)
          ?.map((e) => MovieSummary.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  tags:
      (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  tagItems:
      (json['tag_items'] as List<dynamic>?)
          ?.map((e) => Tag.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  topRankings:
      (json['top_rankings'] as List<dynamic>?)
          ?.map((e) => TopRanking.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  review: json['review'] == null
      ? null
      : Review.fromJson(json['review'] as Map<String, dynamic>),
  magnetCount: (json['magnet_count'] as num?)?.toInt() ?? 0,
  wantWatchCount: (json['want_watch_count'] as num?)?.toInt() ?? 0,
  watchedCount: (json['watched_count'] as num?)?.toInt() ?? 0,
  playable: json['playable'] as bool? ?? false,
  hasSubtitle: json['has_subtitle'] as bool? ?? false,
);

Map<String, dynamic> _$MovieDetailToJson(MovieDetail instance) =>
    <String, dynamic>{
      'id': instance.id,
      'number': instance.number,
      'title': instance.title,
      'cover_url': instance.coverUrl,
      'thumb_url': instance.thumbUrl,
      'release_date': instance.releaseDate,
      'duration': instance.duration,
      'score': instance.score,
      'ranking': instance.ranking,
      'type': instance.type,
      'preview_video_url': instance.previewVideoUrl,
      'number_letter': instance.numberLetter,
      'director_id': instance.directorId,
      'director': instance.director,
      'maker_id': instance.makerId,
      'maker': instance.maker,
      'publisher_id': instance.publisherId,
      'publisher': instance.publisher,
      'series_id': instance.seriesId,
      'series': instance.series,
      'actors': instance.actors,
      'screenshots': instance.screenshots,
      'actor_movies': instance.actorMovies,
      'relative_movies': instance.relativeMovies,
      'tags': instance.tags,
      'top_rankings': instance.topRankings,
      'magnet_count': instance.magnetCount,
      'want_watch_count': instance.wantWatchCount,
      'watched_count': instance.watchedCount,
      'playable': instance.playable,
      'has_subtitle': instance.hasSubtitle,
    };

TopRanking _$TopRankingFromJson(Map<String, dynamic> json) => TopRanking(
  ranking: (json['ranking'] as num?)?.toInt(),
  title: json['title'] as String?,
  topType: (json['top_type'] as num?)?.toInt(),
);

Map<String, dynamic> _$TopRankingToJson(TopRanking instance) =>
    <String, dynamic>{
      'ranking': instance.ranking,
      'title': instance.title,
      'top_type': instance.topType,
    };

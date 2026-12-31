import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/models/movie.dart';
import 'package:jade/features/home/services/home_provider.dart';

MovieSummary _movie(String id) =>
    MovieSummary(id: id, number: id, title: id, coverUrl: '');

void main() {
  test('HomeSection phase 覆盖所有组合', () {
    expect(const HomeSection().phase, HomeSectionPhase.empty);
    expect(
      const HomeSection(isLoading: true).phase,
      HomeSectionPhase.initialLoading,
    );
    expect(HomeSection(items: [_movie('a')]).phase, HomeSectionPhase.content);
    expect(
      HomeSection(items: [_movie('a')], isLoading: true).phase,
      HomeSectionPhase.reloading,
    );

    const failedEmpty = HomeSection(error: '失败');
    expect(failedEmpty.phase, HomeSectionPhase.initialError);

    final failedContent = HomeSection(
      items: [_movie('a')],
    ).fail(StateError('boom'));
    expect(failedContent.phase, HomeSectionPhase.failedWithContent);
    expect(failedContent.error, '加载失败，请重试');
  });

  test('startLoading 保留旧数据并清除错误', () {
    const section = HomeSection(items: []);
    final failed = section.fail(StateError('boom'));
    final loading = failed.startLoading();

    expect(loading.items, isEmpty);
    expect(loading.isLoading, isTrue);
    expect(loading.error, isNull);
    expect(loading.phase, HomeSectionPhase.initialLoading);
  });
}

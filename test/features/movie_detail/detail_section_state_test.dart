import 'package:flutter_test/flutter_test.dart';
import 'package:jade/features/movie_detail/models/movie_review_sort.dart';
import 'package:jade/features/movie_detail/services/detail_section_state.dart';

void main() {
  group('DetailSectionState', () {
    test('initiallyLoading 为 false 时初始阶段是 loaded 而非 loading', () {
      final state = DetailSectionState<int>(initiallyLoading: false);
      addTearDown(state.dispose);

      expect(state.phase, DetailSectionPhase.loaded);
      expect(state.loading, isFalse);
    });

    test('loading → loaded → failed → loading 阶段迁移完整', () {
      final state = DetailSectionState<int>();
      addTearDown(state.dispose);

      expect(state.phase, DetailSectionPhase.loading);

      state.loaded([1, 2]);
      expect(state.phase, DetailSectionPhase.loaded);
      expect(state.items, [1, 2]);

      state.failed(StateError('boom'));
      expect(state.phase, DetailSectionPhase.failed);
      expect(state.loading, isFalse);

      state.beginLoad();
      expect(state.phase, DetailSectionPhase.loading);
      expect(state.error, isNull);
    });

    test('reset 恢复 initiallyLoading 并清空错误', () {
      final state = DetailSectionState<int>();
      addTearDown(state.dispose);

      state.failed(StateError('boom'));
      state.reset();
      expect(state.phase, DetailSectionPhase.loading);
      expect(state.error, isNull);
      expect(state.items, isEmpty);
    });
  });

  group('ReviewSectionState', () {
    test('旧代际响应不会覆盖新排序的加载结果', () async {
      final state = ReviewSectionState();
      addTearDown(state.dispose);

      final first = state.beginLoad(MovieReviewSort.hotly);
      final second = state.beginLoad(MovieReviewSort.recently);
      expect(state.phase, ReviewSectionPhase.loading);
      expect(state.sort, MovieReviewSort.recently);

      // 旧请求先完成：必须被丢弃。
      state.loaded([], requestId: first);
      expect(state.loading, isTrue);
      expect(state.items, isEmpty);

      // 新请求完成后写回。
      state.loaded(const [], requestId: second);
      expect(state.phase, ReviewSectionPhase.idle);
      expect(state.loading, isFalse);
    });

    test('新排序成功后列表可被替换', () {
      final state = ReviewSectionState();
      addTearDown(state.dispose);

      final id = state.beginLoad(MovieReviewSort.hotly);
      state.loaded([], requestId: id);
      expect(state.phase, ReviewSectionPhase.idle);

      final next = state.beginLoad(MovieReviewSort.recently);
      state.failedAsEmpty(requestId: next);
      expect(state.phase, ReviewSectionPhase.failedEmpty);
      expect(state.sort, MovieReviewSort.recently);

      final retry = state.beginLoad(MovieReviewSort.recently);
      state.loaded([], requestId: retry);
      expect(state.phase, ReviewSectionPhase.idle);
    });
  });

  group('ReviewStatusState', () {
    test('review 与 mutationLoading 只能通过方法变更并通知', () {
      final state = ReviewStatusState();
      addTearDown(state.dispose);
      var notifications = 0;
      state.addListener(() => notifications++);

      state.setMutationLoading(true);
      expect(state.mutationLoading, isTrue);
      expect(state.review, isNull);

      state.updateReview(null);
      expect(state.mutationLoading, isTrue);
      expect(notifications, 2);
    });
  });

  test('ReviewSectionState 失败后允许同排序重试 beginLoad', () {
    final state = ReviewSectionState();
    addTearDown(state.dispose);

    final first = state.beginLoad(MovieReviewSort.hotly);
    state.failedAsEmpty(requestId: first);
    expect(state.phase, ReviewSectionPhase.failedEmpty);

    final retry = state.beginLoad(MovieReviewSort.hotly);
    expect(retry, greaterThan(first));
    expect(state.phase, ReviewSectionPhase.loading);
  });
}

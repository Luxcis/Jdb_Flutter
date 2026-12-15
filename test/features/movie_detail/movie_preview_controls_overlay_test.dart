import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/features/movie_detail/services/movie_preview_brightness.dart';
import 'package:jade/features/movie_detail/services/movie_preview_playback.dart';
import 'package:jade/features/movie_detail/services/movie_preview_volume.dart';
import 'package:jade/features/movie_detail/widgets/movie_preview_controls_overlay.dart';

void main() {
  testWidgets('双击播放画面切换播放/暂停', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(isInitialized: true),
    );
    await _pumpOverlay(tester, playback);

    await _doubleTapAt(tester, _centerPoint());
    await tester.pump(kDoubleTapTimeout);

    expect(playback.commands, ['play']);
  });

  testWidgets('双击完成态重新播放', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isCompleted: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    await _doubleTapAt(tester, _centerPoint());
    await tester.pump(kDoubleTapTimeout);

    expect(playback.commands, ['seek:0', 'play']);
  });

  testWidgets('单击切换顶部标题栏与底部操作栏同步显隐', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    expect(_headerOpacity(tester), 1.0);
    expect(_bottomOpacity(tester), 1.0);

    await tester.tapAt(_centerPoint());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(_headerOpacity(tester), 0.0);
    expect(_bottomOpacity(tester), 0.0);

    await tester.tapAt(_centerPoint());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(_headerOpacity(tester), 1.0);
    expect(_bottomOpacity(tester), 1.0);
  });

  testWidgets('播放中 3 秒无操作自动隐藏操作层', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(seconds: 3));
    expect(_headerOpacity(tester), 0.0);
    expect(_bottomOpacity(tester), 0.0);
  });

  testWidgets('暂停时操作层保持显示', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(isInitialized: true),
    );
    await _pumpOverlay(tester, playback);

    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0);
    expect(_bottomOpacity(tester), 1.0);
  });

  testWidgets('长按 2 倍速，松开恢复', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    final gesture = await tester.startGesture(_centerPoint());
    await tester.pump(const Duration(milliseconds: 600));
    expect(playback.rates, [2.0]);
    expect(
      find.byKey(MoviePreviewControlsOverlay.indicatorKey),
      findsOneWidget,
    );

    await gesture.up();
    await tester.pump();
    expect(playback.rates, [2.0, 1.0]);
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('屏幕左半区垂直滑动调节亮度并显示指示器', (tester) async {
    final brightness = FakeMoviePreviewBrightnessController(initial: 0.5);
    await _pumpOverlay(
      tester,
      _FakePlayback(
        initialState: const MoviePreviewPlaybackState(
          isInitialized: true,
          isPlaying: true,
        ),
      ),
      brightnessController: brightness,
    );

    await tester.dragFrom(const Offset(80.0, 300.0), const Offset(0.0, -100.0));
    await tester.pump();

    expect(brightness.setValues.last, greaterThan(0.5));
    expect(brightness.setValues.last, lessThanOrEqualTo(1.0));
    expect(
      find.byKey(MoviePreviewControlsOverlay.indicatorKey),
      findsOneWidget,
    );
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('屏幕右半区垂直滑动调节音量并显示指示器', (tester) async {
    final volume = FakeMoviePreviewVolumeController(initial: 0.5);
    await _pumpOverlay(
      tester,
      _FakePlayback(
        initialState: const MoviePreviewPlaybackState(
          isInitialized: true,
          isPlaying: true,
        ),
      ),
      volumeController: volume,
    );

    await tester.dragFrom(const Offset(720.0, 300.0), const Offset(0.0, 100.0));
    await tester.pump();

    expect(volume.setValues.last, lessThan(0.5));
    expect(volume.setValues.last, greaterThanOrEqualTo(0.0));
    expect(
      find.byKey(MoviePreviewControlsOverlay.indicatorKey),
      findsOneWidget,
    );
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('水平滑动快进快退并显示目标位置指示器', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration(seconds: 30),
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    await tester.dragFrom(const Offset(400.0, 300.0), const Offset(100.0, 0.0));
    await tester.pump();

    expect(playback.seekPositions, isNotEmpty);
    expect(
      find.byKey(MoviePreviewControlsOverlay.indicatorKey),
      findsOneWidget,
    );
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('点击进度条 50% 位置按进度条宽度 seek 到一半时长', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration.zero,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    await _tapProgressBar(tester, 0.5);

    expect(playback.seekPositions, hasLength(1));
    expect(
      playback.seekPositions.single.inMilliseconds,
      closeTo(const Duration(minutes: 1).inMilliseconds, 1000),
    );
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('点击进度条最右端 seek 到接近视频结尾', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration.zero,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    await _tapProgressBar(tester, 1.0, insetPixels: 1.0);

    final target = playback.seekPositions.single.inMilliseconds;
    final total = const Duration(minutes: 2).inMilliseconds;
    expect(target, greaterThan((total * 0.95).round()));
    expect(target, lessThanOrEqualTo(total));
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('拖动进度条时填充跟随手指且按进度条宽度 seek', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration.zero,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final box = _progressBarBox(tester);
    final topLeft = box.localToGlobal(Offset.zero);
    final gesture = await tester.startGesture(
      topLeft + Offset(box.size.width * 0.25, box.size.height / 2),
    );
    await tester.pump();
    // 第一次移动越过拖动阈值，让进度条的手势识别器赢得手势竞技场。
    await gesture.moveBy(Offset(box.size.width * 0.1, 0));
    await tester.pump();
    await gesture.moveBy(Offset(box.size.width * 0.4, 0));
    await tester.pump();

    final fill = tester.widget<FractionallySizedBox>(
      find.descendant(
        of: find.byKey(MoviePreviewControlsOverlay.progressBarKey),
        matching: find.byType(FractionallySizedBox),
      ),
    );
    expect(fill.widthFactor, closeTo(0.75, 0.02));

    await gesture.up();
    await tester.pump();
    expect(
      playback.seekPositions.last.inMilliseconds,
      closeTo(const Duration(seconds: 90).inMilliseconds, 1500),
    );
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('初始缓冲结束后恢复播放会重新计时并自动隐藏', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        isBuffering: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0, reason: '缓冲期间不应自动隐藏');

    playback.emit(
      const MoviePreviewPlaybackState(isInitialized: true, isPlaying: true),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(_headerOpacity(tester), 0.0);
    expect(_bottomOpacity(tester), 0.0);
  });

  testWidgets('暂停恢复播放后重新计时并自动隐藏', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    playback.emit(const MoviePreviewPlaybackState(isInitialized: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0, reason: '暂停期间应保持显示');

    playback.emit(
      const MoviePreviewPlaybackState(isInitialized: true, isPlaying: true),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(_headerOpacity(tester), 0.0);
    expect(_bottomOpacity(tester), 0.0);
  });

  testWidgets('手动唤起操作层后按规则再次自动隐藏', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    await tester.pump(const Duration(seconds: 3));
    expect(_headerOpacity(tester), 0.0);

    await tester.tapAt(_centerPoint());
    await tester.pump(const Duration(milliseconds: 500));
    expect(_headerOpacity(tester), 1.0);

    await tester.pump(const Duration(seconds: 3));
    expect(_headerOpacity(tester), 0.0);
  });

  testWidgets('亮度/音量调节失败不中断播放与操作层', (tester) async {
    final brightness = FakeMoviePreviewBrightnessController()
      ..error = Exception('brightness failed');
    final volume = FakeMoviePreviewVolumeController()
      ..error = Exception('volume failed');
    await _pumpOverlay(
      tester,
      _FakePlayback(
        initialState: const MoviePreviewPlaybackState(
          isInitialized: true,
          isPlaying: true,
        ),
      ),
      brightnessController: brightness,
      volumeController: volume,
    );

    await tester.dragFrom(const Offset(80.0, 300.0), const Offset(0.0, -50.0));
    await tester.dragFrom(const Offset(720.0, 300.0), const Offset(0.0, 50.0));
    await tester.pump();

    expect(tester.takeException(), isNull);
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('倍速菜单提供 0.5/1/1.5/2/3 倍并在会话内应用', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    expect(_rateButtonText(tester), '1x');
    await tester.tap(find.byKey(MoviePreviewControlsOverlay.rateButtonKey));
    await tester.pumpAndSettle();

    for (final rate in MoviePreviewControlsOverlay.rateOptions) {
      expect(
        find.byKey(MoviePreviewControlsOverlay.rateOptionKey(rate)),
        findsOneWidget,
      );
    }
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('1.5x'), findsOneWidget);
    expect(find.text('3x'), findsOneWidget);

    await tester.tap(
      find.byKey(MoviePreviewControlsOverlay.rateOptionKey(1.5)),
    );
    await tester.pumpAndSettle();

    expect(playback.rates, [1.5]);
    expect(_rateButtonText(tester), '1.5x');

    await tester.tap(find.byKey(MoviePreviewControlsOverlay.rateButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(MoviePreviewControlsOverlay.rateOptionKey(3.0)),
    );
    await tester.pumpAndSettle();

    expect(playback.rates, [1.5, 3.0]);
    expect(_rateButtonText(tester), '3x');
  });

  testWidgets('选定 1.5 倍后长按临时 2 倍，松开和取消都恢复 1.5 倍', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);
    await _selectRate(tester, 1.5);
    expect(playback.rates, [1.5]);

    final gesture = await tester.startGesture(_centerPoint());
    await tester.pump(const Duration(milliseconds: 600));
    expect(playback.rates, [1.5, 2.0]);
    expect(_rateButtonText(tester), '1.5x');
    expect(find.text('2x 倍速'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(playback.rates, [1.5, 2.0, 1.5]);
    expect(find.text('2x 倍速'), findsNothing);

    final cancelled = await tester.startGesture(_centerPoint());
    await tester.pump(const Duration(milliseconds: 600));
    expect(playback.rates, [1.5, 2.0, 1.5, 2.0]);
    await cancelled.cancel();
    await tester.pump();
    expect(playback.rates, [1.5, 2.0, 1.5, 2.0, 1.5]);
    expect(find.text('2x 倍速'), findsNothing);
  });

  testWidgets('暂停、完成或出错时长按临时倍速恢复为选定倍速', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);
    await _selectRate(tester, 1.5);
    expect(playback.rates, [1.5]);

    const endingStates = [
      MoviePreviewPlaybackState(isInitialized: true),
      MoviePreviewPlaybackState(isInitialized: true, isCompleted: true),
      MoviePreviewPlaybackState(
        isInitialized: true,
        errorDescription: 'media error',
      ),
    ];
    for (final endingState in endingStates) {
      playback.emit(
        const MoviePreviewPlaybackState(isInitialized: true, isPlaying: true),
      );
      await tester.pump();
      final gesture = await tester.startGesture(_centerPoint());
      await tester.pump(const Duration(milliseconds: 600));
      expect(playback.rates.last, 2.0);

      playback.emit(endingState);
      await tester.pump();
      expect(playback.rates.last, 1.5);
      expect(find.text('2x 倍速'), findsNothing);

      await gesture.up();
      await tester.pump();
    }
  });

  testWidgets('暂停状态长按不会进入临时 2 倍速', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(isInitialized: true),
    );
    await _pumpOverlay(tester, playback);

    final gesture = await tester.startGesture(_centerPoint());
    await tester.pump(const Duration(milliseconds: 600));

    expect(playback.rates, isEmpty);
    expect(find.text('2x 倍速'), findsNothing);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('倍速设置失败时回退到上次有效倍速', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    )..failingRates.add(1.5);
    await _pumpOverlay(tester, playback);

    await _selectRate(tester, 1.5);
    await tester.pump();

    expect(playback.rates, [1.5]);
    expect(_rateButtonText(tester), '1x');

    await _selectRate(tester, 2.0);
    expect(playback.rates, [1.5, 2.0]);
    expect(_rateButtonText(tester), '2x');
  });

  testWidgets('快速切换倍速时按顺序写入并保留最终选择', (tester) async {
    final firstGate = Completer<void>();
    final secondGate = Completer<void>();
    final playback =
        _FakePlayback(
            initialState: const MoviePreviewPlaybackState(
              isInitialized: true,
              isPlaying: true,
            ),
          )
          ..rateGates[1.5] = firstGate
          ..rateGates[2.0] = secondGate;
    await _pumpOverlay(tester, playback);

    await _selectRate(tester, 1.5);
    expect(playback.rates, [1.5]);

    await _selectRate(tester, 2.0);
    expect(playback.rates, [1.5], reason: '前一次写入尚未完成时不应并发写入');

    firstGate.complete();
    await tester.pump();
    expect(playback.rates, [1.5, 2.0]);

    secondGate.complete();
    await tester.pump();
    expect(_rateButtonText(tester), '2x');
  });

  testWidgets('拖动进度条期间不 seek，松手仅提交一次并实时预览时间', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration.zero,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final box = _progressBarBox(tester);
    final topLeft = box.localToGlobal(Offset.zero);
    final gesture = await tester.startGesture(
      topLeft + Offset(box.size.width * 0.25, box.size.height / 2),
    );
    await tester.pump();
    await gesture.moveBy(Offset(box.size.width * 0.1, 0));
    await tester.pump();
    expect(playback.seekPositions, isEmpty);

    await gesture.moveBy(Offset(box.size.width * 0.4, 0));
    await tester.pump();

    expect(playback.seekPositions, isEmpty);
    expect(_progressFill(tester), closeTo(0.75, 0.02));
    expect(find.text('01:30 / 02:00'), findsOneWidget);

    await gesture.up();
    await tester.pump();

    expect(playback.seekPositions, hasLength(1));
    expect(
      playback.seekPositions.single.inMilliseconds,
      closeTo(const Duration(seconds: 90).inMilliseconds, 1500),
    );
    expect(find.text('00:00 / 02:00'), findsOneWidget);
  });

  testWidgets('取消拖动进度条不提交 seek 并恢复当前进度填充', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration.zero,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final box = _progressBarBox(tester);
    final topLeft = box.localToGlobal(Offset.zero);
    final gesture = await tester.startGesture(
      topLeft + Offset(box.size.width * 0.25, box.size.height / 2),
    );
    await tester.pump();
    await gesture.moveBy(Offset(box.size.width * 0.5, 0));
    await tester.pump();
    expect(_progressFill(tester), closeTo(0.75, 0.02));

    await gesture.cancel();
    await tester.pump();

    expect(playback.seekPositions, isEmpty);
    expect(_progressFill(tester), 0.0);
    expect(find.text('00:00 / 02:00'), findsOneWidget);
  });

  testWidgets('操作层可见时交互会重置自动隐藏计时', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    await tester.pump(const Duration(milliseconds: 2900));
    expect(_headerOpacity(tester), 1.0);

    await _tapProgressBar(tester, 0.5);
    expect(_headerOpacity(tester), 1.0);

    await tester.pump(const Duration(milliseconds: 2800));
    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_headerOpacity(tester), 0.0);
  });

  testWidgets('长按期间不自动隐藏，松开后重新计时', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);

    final gesture = await tester.startGesture(_centerPoint());
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2900));
    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_headerOpacity(tester), 0.0);
  });

  testWidgets('拖动进度条期间不自动隐藏，松手后重新计时', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final box = _progressBarBox(tester);
    final topLeft = box.localToGlobal(Offset.zero);
    final gesture = await tester.startGesture(
      topLeft + Offset(box.size.width * 0.25, box.size.height / 2),
    );
    await tester.pump();
    await gesture.moveBy(Offset(box.size.width * 0.2, 0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2900));
    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_headerOpacity(tester), 0.0);
  });

  testWidgets('倍速菜单打开期间不自动隐藏，关闭后重新计时', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
      ),
    );
    await _pumpOverlay(tester, playback);
    await tester.pump(const Duration(milliseconds: 2500));

    await tester.tap(find.byKey(MoviePreviewControlsOverlay.rateButtonKey));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(_headerOpacity(tester), 1.0);

    await tester.tap(
      find.byKey(MoviePreviewControlsOverlay.rateOptionKey(1.0)),
    );
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 1));
    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(_headerOpacity(tester), 1.0);
    await tester.pump(const Duration(seconds: 1));
    expect(_headerOpacity(tester), 0.0);
  });

  testWidgets('快退指示器显示负号偏移', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration(seconds: 30),
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final gesture = await tester.startGesture(_centerPoint());
    await gesture.moveBy(const Offset(-100.0, 0.0));
    await tester.pump();

    expect(find.textContaining('-00:11'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('屏幕边缘起拖不触发挥动手势，下一次有效拖动仍可 seek', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration(seconds: 30),
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final edgeGesture = await tester.startGesture(const Offset(8.0, 300.0));
    await edgeGesture.moveBy(const Offset(100.0, 0.0));
    await tester.pump();
    expect(playback.seekPositions, isEmpty);
    expect(find.textContaining('00:18'), findsNothing);
    await edgeGesture.up();
    await tester.pump();

    await tester.dragFrom(_centerPoint(), const Offset(100.0, 0.0));
    await tester.pump();
    expect(playback.seekPositions, hasLength(1));
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('横滑取消不 seek 且清理手势指示器', (tester) async {
    final playback = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        isInitialized: true,
        isPlaying: true,
        position: Duration(seconds: 30),
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, playback);

    final gesture = await tester.startGesture(_centerPoint());
    await gesture.moveBy(const Offset(100.0, 0.0));
    await tester.pump();
    expect(find.textContaining('+00:11'), findsOneWidget);

    await gesture.cancel();
    await tester.pump();
    expect(playback.seekPositions, isEmpty);
    expect(find.textContaining('+00:11'), findsNothing);

    await tester.dragFrom(_centerPoint(), const Offset(100.0, 0.0));
    await tester.pump();
    expect(playback.seekPositions, hasLength(1));
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('未初始化或时长未知时水平滑动不产生 seek', (tester) async {
    final uninitialized = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(
        duration: Duration(minutes: 2),
      ),
    );
    await _pumpOverlay(tester, uninitialized);
    await tester.dragFrom(_centerPoint(), const Offset(100.0, 0.0));
    await tester.pump();
    expect(uninitialized.seekPositions, isEmpty);
    await tester.pump(kDoubleTapTimeout);

    final unknownDuration = _FakePlayback(
      initialState: const MoviePreviewPlaybackState(isInitialized: true),
    );
    await _pumpOverlay(tester, unknownDuration);
    await tester.dragFrom(_centerPoint(), const Offset(100.0, 0.0));
    await tester.pump();
    expect(unknownDuration.seekPositions, isEmpty);
    await tester.pump(kDoubleTapTimeout);
  });
}

Future<void> _pumpOverlay(
  WidgetTester tester,
  _FakePlayback playback, {
  FakeMoviePreviewBrightnessController? brightnessController,
  FakeMoviePreviewVolumeController? volumeController,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            MoviePreviewControlsOverlay(
              title: '测试影片',
              onBack: () {},
              playback: playback,
              brightnessController:
                  brightnessController ??
                  FakeMoviePreviewBrightnessController(),
              volumeController:
                  volumeController ?? FakeMoviePreviewVolumeController(),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

Offset _centerPoint() => const Offset(400.0, 300.0);

RenderBox _progressBarBox(WidgetTester tester) =>
    tester.renderObject<RenderBox>(
      find.byKey(MoviePreviewControlsOverlay.progressBarKey),
    );

Future<void> _tapProgressBar(
  WidgetTester tester,
  double fraction, {
  double insetPixels = 0.0,
}) async {
  final box = _progressBarBox(tester);
  final topLeft = box.localToGlobal(Offset.zero);
  final dx = (box.size.width * fraction - insetPixels).clamp(
    0.0,
    box.size.width - 1.0,
  );
  await tester.tapAt(topLeft + Offset(dx, box.size.height / 2));
  await tester.pump();
}

Future<void> _doubleTapAt(WidgetTester tester, Offset point) async {
  await tester.tapAt(point);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(point);
  await tester.pump();
}

Future<void> _selectRate(WidgetTester tester, double rate) async {
  await tester.tap(find.byKey(MoviePreviewControlsOverlay.rateButtonKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(MoviePreviewControlsOverlay.rateOptionKey(rate)));
  await tester.pumpAndSettle();
}

String _rateButtonText(WidgetTester tester) {
  final text = tester.widget<Text>(
    find.descendant(
      of: find.byKey(MoviePreviewControlsOverlay.rateButtonKey),
      matching: find.byType(Text),
    ),
  );
  return text.data!;
}

double _progressFill(WidgetTester tester) {
  final fill = tester.widget<FractionallySizedBox>(
    find.descendant(
      of: find.byKey(MoviePreviewControlsOverlay.progressBarKey),
      matching: find.byType(FractionallySizedBox),
    ),
  );
  return fill.widthFactor ?? 0.0;
}

double _headerOpacity(WidgetTester tester) {
  final opacity = tester.widget<AnimatedOpacity>(
    find.byKey(MoviePreviewControlsOverlay.headerOpacityKey),
  );
  return opacity.opacity;
}

double _bottomOpacity(WidgetTester tester) {
  final opacity = tester.widget<AnimatedOpacity>(
    find.byKey(MoviePreviewControlsOverlay.bottomOpacityKey),
  );
  return opacity.opacity;
}

class _FakePlayback implements MoviePreviewPlayback {
  _FakePlayback({this.initialState = const MoviePreviewPlaybackState()});

  final MoviePreviewPlaybackState initialState;
  late final _state = ValueNotifier(initialState);
  final commands = <String>[];
  final seekPositions = <Duration>[];
  final rates = <double>[];
  final failingRates = <double>{};
  final rateGates = <double, Completer<void>>{};

  @override
  ValueListenable<MoviePreviewPlaybackState> get state => _state;

  void emit(MoviePreviewPlaybackState value) => _state.value = value;

  @override
  Widget buildView() => const SizedBox.expand();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> play() async {
    commands.add('play');
  }

  @override
  Future<void> pause() async {
    commands.add('pause');
  }

  @override
  Future<void> seekTo(Duration position) async {
    commands.add('seek:${position.inMilliseconds}');
    seekPositions.add(position);
  }

  @override
  Future<void> setRate(double rate) async {
    commands.add('rate:$rate');
    rates.add(rate);
    final gate = rateGates[rate];
    if (gate != null) {
      await gate.future;
    }
    if (failingRates.contains(rate)) {
      throw StateError('setRate $rate failed');
    }
  }

  @override
  Future<void> dispose() async {}
}

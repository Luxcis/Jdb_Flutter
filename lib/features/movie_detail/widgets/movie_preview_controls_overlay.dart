import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:jade/features/movie_detail/services/movie_preview_brightness.dart';
import 'package:jade/features/movie_detail/services/movie_preview_playback.dart';
import 'package:jade/features/movie_detail/services/movie_preview_volume.dart';
import 'package:jade/features/movie_detail/widgets/movie_preview_header.dart';

/// 预告片播放页自管理操作层。
///
/// 负责顶部标题栏与底部操作栏的同步显隐、播放控制手势
///（单击显隐、双击播放/暂停、长按 2 倍速、左半区垂直滑亮度、
/// 右半区垂直滑音量、水平滑快进快退）及实时指示器。
class MoviePreviewControlsOverlay extends StatefulWidget {
  const MoviePreviewControlsOverlay({
    super.key,
    required this.title,
    required this.onBack,
    required this.playback,
    required this.brightnessController,
    required this.volumeController,
    this.hideDelay = const Duration(seconds: 3),
    this.horizontalSeekWindow = const Duration(seconds: 90),
    this.edgeInset = 16.0,
    this.initiallyVisible = true,
  });

  static const headerOpacityKey = Key('movie-preview-controls-header-opacity');
  static const bottomOpacityKey = Key('movie-preview-controls-bottom-opacity');
  static const indicatorKey = Key('movie-preview-controls-indicator');
  static const progressBarKey = Key('movie-preview-controls-progress-bar');
  static const rateButtonKey = Key('movie-preview-controls-rate-button');

  /// 常驻倍速选项。会话内有效，不写入全局设置。
  static const rateOptions = <double>[0.5, 1.0, 1.5, 2.0, 3.0];

  static Key rateOptionKey(double rate) =>
      ValueKey('movie-preview-rate-option-$rate');

  /// 标题文本。
  final String title;

  /// 返回按钮回调。
  final VoidCallback onBack;

  /// 播放适配器，用于 seek、倍速、播放/暂停查询。
  final MoviePreviewPlayback playback;

  /// 屏幕亮度控制器（调节与恢复）。
  final MoviePreviewBrightnessController brightnessController;

  /// 系统媒体音量控制器。
  final MoviePreviewVolumeController volumeController;

  /// 可隐藏状态下自动隐藏的延迟。
  final Duration hideDelay;

  /// 满宽水平拖动映射的 seek 时间窗口。
  final Duration horizontalSeekWindow;

  /// 手势热区与屏幕边缘的安全距离。
  final double edgeInset;

  /// 进入播放态后操作层是否默认可见。
  final bool initiallyVisible;

  @override
  State<MoviePreviewControlsOverlay> createState() =>
      _MoviePreviewControlsOverlayState();
}

class _MoviePreviewControlsOverlayState
    extends State<MoviePreviewControlsOverlay> {
  static const _opacityDuration = Duration(milliseconds: 250);
  static const _indicatorDismissDelay = Duration(milliseconds: 800);

  late final ValueNotifier<bool> _visible;
  late _PlaybackRateController _rateController;
  Timer? _hideTimer;
  Timer? _indicatorTimer;

  MoviePreviewPlaybackState _state = const MoviePreviewPlaybackState();
  double _currentBrightness = 0.5;
  double _currentVolume = 0.5;
  bool _brightnessAdjusted = false;
  bool _volumeAdjusted = false;

  // Gesture state.
  _GestureKind _activeGesture = _GestureKind.none;
  Offset? _gestureStart;
  double _gestureStartValue = 0.0;
  Duration _gestureStartPosition = Duration.zero;
  Size _gestureSize = Size.zero;

  // Indicator state.
  _Indicator _indicator = const _Indicator.none();

  // Progress bar scrubbing state.
  bool _isScrubbing = false;
  double? _scrubPreview;
  Duration? _scrubTarget;

  bool _isRateMenuOpen = false;
  int _pointerToken = 0;
  bool _pointerCancelled = false;

  bool _canAutoHideState(MoviePreviewPlaybackState state) {
    return state.isPlaying &&
        !state.isBuffering &&
        !state.isCompleted &&
        (state.errorDescription?.isEmpty ?? true);
  }

  bool get _canAutoHide => _canAutoHideState(_state);

  bool _canSpeedUpState(MoviePreviewPlaybackState state) {
    return state.isInitialized &&
        state.isPlaying &&
        !state.isCompleted &&
        (state.errorDescription?.isEmpty ?? true);
  }

  bool get _canSpeedUp => _canSpeedUpState(_state);

  bool get _holdsAutoHide {
    return _activeGesture != _GestureKind.none ||
        _isScrubbing ||
        _isRateMenuOpen;
  }

  @override
  void initState() {
    super.initState();
    _visible = ValueNotifier(widget.initiallyVisible);
    _rateController = _PlaybackRateController(
      playback: widget.playback,
      onChanged: _onRateChanged,
    );
    widget.playback.state.addListener(_onStateChanged);
    _state = widget.playback.state.value;
    if (_visible.value) _resetHideTimer();
    unawaited(_readInitialValues());
  }

  Future<void> _readInitialValues() async {
    final brightness = await _withResult(
      () => widget.brightnessController.current,
      'brightness-current',
    );
    final volume = await _withResult(
      () => widget.volumeController.current,
      'volume-current',
    );
    if (mounted) {
      setState(() {
        if (!_brightnessAdjusted && brightness != null) {
          _currentBrightness = brightness.clamp(0.0, 1.0);
        }
        if (!_volumeAdjusted && volume != null) {
          _currentVolume = volume.clamp(0.0, 1.0);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant MoviePreviewControlsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.playback, oldWidget.playback)) {
      oldWidget.playback.state.removeListener(_onStateChanged);
      _rateController.restoreAndDispose();
      _rateController = _PlaybackRateController(
        playback: widget.playback,
        onChanged: _onRateChanged,
      );
      _activeGesture = _GestureKind.none;
      _gestureStart = null;
      _isScrubbing = false;
      _scrubPreview = null;
      _scrubTarget = null;
      _indicatorTimer?.cancel();
      _indicatorTimer = null;
      _indicator = const _Indicator.none();
      _state = widget.playback.state.value;
      widget.playback.state.addListener(_onStateChanged);
      if (mounted) {
        setState(() {});
        _setVisible(_visible.value);
      }
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _indicatorTimer?.cancel();
    _rateController.restoreAndDispose();
    widget.playback.state.removeListener(_onStateChanged);
    _visible.dispose();
    super.dispose();
  }

  void _onRateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onStateChanged() {
    final value = widget.playback.state.value;
    final previous = _state;
    final wasAutoHideable = _canAutoHideState(previous);
    final controlsChanged = !_hasSameControlState(previous, value);
    final shouldStopBoost =
        _rateController.isBoosted && !_canSpeedUpState(value);
    _state = value;

    // 进度 tick 不触发整层重建，进度条与时间文本各自监听播放状态。
    if (!controlsChanged && !shouldStopBoost) return;

    if (mounted) {
      setState(() {
        if (shouldStopBoost) {
          if (_activeGesture == _GestureKind.speedUp) {
            _activeGesture = _GestureKind.none;
          }
          _indicatorTimer?.cancel();
          _indicatorTimer = null;
          _indicator = const _Indicator.none();
        }
      });
    } else if (shouldStopBoost) {
      if (_activeGesture == _GestureKind.speedUp) {
        _activeGesture = _GestureKind.none;
      }
      _indicatorTimer?.cancel();
      _indicatorTimer = null;
      _indicator = const _Indicator.none();
    }

    if (shouldStopBoost) {
      _rateController.endBoost();
    }
    if (!_canAutoHide) {
      _setVisible(true);
    } else if (mounted && !wasAutoHideable) {
      _resetHideTimer();
    }
  }

  void _setVisible(bool visible) {
    if (_visible.value != visible) {
      _visible.value = visible;
    }
    if (visible) {
      _resetHideTimer();
    } else {
      _hideTimer?.cancel();
      _hideTimer = null;
    }
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!_canAutoHide || !_visible.value || _holdsAutoHide) return;
    _hideTimer = Timer(widget.hideDelay, () {
      if (mounted && _canAutoHide && !_holdsAutoHide) {
        _setVisible(false);
      }
    });
  }

  void _keepVisibleOnInteraction() {
    _setVisible(true);
  }

  // ---- Tap / double-tap ---------------------------------------------------

  void _onTap() {
    _setVisible(!_visible.value);
  }

  void _onDoubleTap() {
    _keepVisibleOnInteraction();
    _togglePlayPause();
  }

  Future<void> _togglePlayPause() async {
    _keepVisibleOnInteraction();
    final playback = widget.playback;
    final value = _state;
    try {
      if (value.isCompleted) {
        await playback.seekTo(Duration.zero);
        if (!mounted || !identical(playback, widget.playback)) return;
        await playback.play();
      } else if (value.isPlaying) {
        await playback.pause();
      } else {
        await playback.play();
      }
    } catch (error, stackTrace) {
      _logIgnored('toggle-playback', error, stackTrace);
    }
  }

  // ---- Rate menu ----------------------------------------------------------

  Future<void> _openRateMenu() async {
    if (_isRateMenuOpen) return;
    _isRateMenuOpen = true;
    _resetHideTimer();
    double? selected;
    try {
      selected = await showModalBottomSheet<double>(
        context: context,
        builder: (sheetContext) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 12.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '播放倍速',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12.0),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: [
                      for (final rate
                          in MoviePreviewControlsOverlay.rateOptions)
                        ChoiceChip(
                          key: MoviePreviewControlsOverlay.rateOptionKey(rate),
                          label: Text(_formatRate(rate)),
                          selected: rate == _rateController.selectedRate,
                          onSelected: (_) {
                            Navigator.of(sheetContext).pop(rate);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    } finally {
      _isRateMenuOpen = false;
    }
    if (!mounted) return;
    _keepVisibleOnInteraction();
    if (selected != null) {
      _rateController.select(selected);
    }
  }

  // ---- Long press (speed up) ----------------------------------------------

  void _onLongPressStart(LongPressStartDetails details) {
    if (_activeGesture != _GestureKind.none || !_canSpeedUp) return;
    if (_rateController.isBoosted) return;
    _activeGesture = _GestureKind.speedUp;
    _rateController.startBoost();
    _keepVisibleOnInteraction();
    _showIndicator(const _Indicator.speedUp());
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (_activeGesture != _GestureKind.speedUp) return;
    _finishSpeedBoost();
  }

  void _onLongPressCancel() {
    if (_activeGesture != _GestureKind.speedUp) return;
    _finishSpeedBoost();
  }

  void _finishSpeedBoost() {
    _activeGesture = _GestureKind.none;
    _rateController.endBoost();
    _dismissIndicator();
    _keepVisibleOnInteraction();
  }

  // ---- Vertical drag (brightness / volume) --------------------------------

  void _onVerticalDragStart(DragStartDetails details) {
    if (_activeGesture != _GestureKind.none) return;
    final position = details.localPosition;
    if (_isInEdgeArea(position)) return;

    final kind = position.dx <= _gestureSize.width / 2
        ? _GestureKind.brightness
        : _GestureKind.volume;
    _activeGesture = kind;
    _gestureStart = position;
    _gestureStartValue = kind == _GestureKind.brightness
        ? _currentBrightness
        : _currentVolume;
    _keepVisibleOnInteraction();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_activeGesture != _GestureKind.brightness &&
        _activeGesture != _GestureKind.volume) {
      return;
    }
    final dy = details.localPosition.dy - (_gestureStart?.dy ?? 0.0);
    final ratio = -dy / (_gestureSize.height.nonZero);
    final value = (_gestureStartValue + ratio).clamp(0.0, 1.0);
    final rounded = (value * 100).roundToDouble() / 100;

    if (_activeGesture == _GestureKind.brightness) {
      final changed = rounded != _currentBrightness;
      _currentBrightness = rounded;
      _brightnessAdjusted = true;
      _showIndicator(_Indicator.brightness(rounded));
      if (changed) {
        unawaited(
          _ignoreErrors(
            () async => widget.brightnessController.setBrightness(rounded),
            'set-brightness',
          ),
        );
      }
    } else {
      final changed = rounded != _currentVolume;
      _currentVolume = rounded;
      _volumeAdjusted = true;
      _showIndicator(_Indicator.volume(rounded));
      if (changed) {
        unawaited(
          _ignoreErrors(
            () async => widget.volumeController.setVolume(rounded),
            'set-volume',
          ),
        );
      }
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    _finishVerticalDrag();
  }

  void _onVerticalDragCancel() {
    _finishVerticalDrag();
  }

  void _finishVerticalDrag() {
    if (_activeGesture != _GestureKind.brightness &&
        _activeGesture != _GestureKind.volume) {
      return;
    }
    _activeGesture = _GestureKind.none;
    _keepVisibleOnInteraction();
    _scheduleIndicatorDismiss();
  }

  // ---- Horizontal drag (seek) ---------------------------------------------

  void _onHorizontalDragStart(DragStartDetails details) {
    if (_activeGesture != _GestureKind.none) return;
    final position = details.localPosition;
    if (_isInEdgeArea(position)) return;
    final playbackState = widget.playback.state.value;
    if (!playbackState.isInitialized ||
        playbackState.duration <= Duration.zero) {
      return;
    }

    _activeGesture = _GestureKind.seek;
    _gestureStart = position;
    _gestureStartPosition = playbackState.position;
    _keepVisibleOnInteraction();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_activeGesture != _GestureKind.seek) return;
    final dx = details.localPosition.dx - (_gestureStart?.dx ?? 0.0);
    final ratio = dx / (_gestureSize.width.nonZero);
    final offsetMs = ratio * widget.horizontalSeekWindow.inMilliseconds;
    final target =
        _gestureStartPosition + Duration(milliseconds: offsetMs.round());
    final duration = widget.playback.state.value.duration;
    if (duration <= Duration.zero) return;
    final clamped = _clampDuration(target, Duration.zero, duration);

    _showIndicator(_Indicator.seek(clamped, clamped - _gestureStartPosition));
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_activeGesture != _GestureKind.seek) return;
    _activeGesture = _GestureKind.none;
    final target = _indicator.whenSeekTarget;
    final token = _pointerToken;
    final cancelled = _pointerCancelled;
    _dismissIndicator();
    _keepVisibleOnInteraction();
    if (target == null || cancelled) return;
    // Flutter 的 DragGestureRecognizer 会把已接受手势的指针取消当作
    // onEnd 回调；推迟到微任务并检查原始取消事件，避免取消时误 seek。
    scheduleMicrotask(() {
      if (!mounted || token != _pointerToken || _pointerCancelled) return;
      _seekTo(target, stage: 'seek-to');
    });
  }

  void _onHorizontalDragCancel() {
    if (_activeGesture != _GestureKind.seek) return;
    _activeGesture = _GestureKind.none;
    _dismissIndicator();
    _keepVisibleOnInteraction();
  }

  // ---- Helpers ------------------------------------------------------------

  bool _isInEdgeArea(Offset position) {
    final size = _gestureSize;
    return position.dx <= widget.edgeInset ||
        position.dx >= size.width - widget.edgeInset ||
        position.dy <= widget.edgeInset ||
        position.dy >= size.height - widget.edgeInset;
  }

  void _seekTo(Duration target, {required String stage}) {
    final playback = widget.playback;
    unawaited(_ignoreErrors(() async => playback.seekTo(target), stage));
  }

  void _showIndicator(_Indicator indicator) {
    _indicatorTimer?.cancel();
    _indicatorTimer = null;
    if (mounted) {
      setState(() {
        _indicator = indicator;
      });
    }
  }

  void _dismissIndicator() {
    _indicatorTimer?.cancel();
    _indicatorTimer = null;
    if (mounted) {
      setState(() {
        _indicator = const _Indicator.none();
      });
    }
  }

  void _scheduleIndicatorDismiss() {
    _indicatorTimer?.cancel();
    _indicatorTimer = Timer(_indicatorDismissDelay, _dismissIndicator);
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _pointerToken++;
        _pointerCancelled = false;
      },
      onPointerCancel: (event) {
        _pointerCancelled = true;
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          _gestureSize = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            children: [
              _indicatorOverlay(),
              _gestureLayer(),
              _header(),
              _bottomBar(),
            ],
          );
        },
      ),
    );
  }

  Widget _gestureLayer() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        dragStartBehavior: DragStartBehavior.down,
        onTap: _onTap,
        onDoubleTap: _onDoubleTap,
        onLongPressStart: _onLongPressStart,
        onLongPressEnd: _onLongPressEnd,
        onLongPressCancel: _onLongPressCancel,
        onHorizontalDragStart: _onHorizontalDragStart,
        onHorizontalDragUpdate: _onHorizontalDragUpdate,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        onHorizontalDragCancel: _onHorizontalDragCancel,
        onVerticalDragStart: _onVerticalDragStart,
        onVerticalDragUpdate: _onVerticalDragUpdate,
        onVerticalDragEnd: _onVerticalDragEnd,
        onVerticalDragCancel: _onVerticalDragCancel,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _header() {
    return ValueListenableBuilder<bool>(
      valueListenable: _visible,
      builder: (context, visible, child) {
        return ExcludeSemantics(
          excluding: !visible,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
              key: MoviePreviewControlsOverlay.headerOpacityKey,
              opacity: visible ? 1.0 : 0.0,
              duration: _opacityDuration,
              child: SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: MoviePreviewHeader(
                    title: widget.title,
                    onBack: widget.onBack,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _bottomBar() {
    return ValueListenableBuilder<bool>(
      valueListenable: _visible,
      builder: (context, visible, child) {
        return ExcludeSemantics(
          excluding: !visible,
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
              key: MoviePreviewControlsOverlay.bottomOpacityKey,
              opacity: visible ? 1.0 : 0.0,
              duration: _opacityDuration,
              child: SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    child: Row(
                      children: [
                        _playPauseButton(),
                        Expanded(child: _progressBar()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          child: _timeText(),
                        ),
                        _rateButton(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _timeText() {
    return ValueListenableBuilder<MoviePreviewPlaybackState>(
      valueListenable: widget.playback.state,
      builder: (context, state, child) {
        final position = _scrubTarget ?? state.position;
        return Text(
          '${_formatDuration(position)} / ${_formatDuration(state.duration)}',
          style: const TextStyle(color: Colors.white, fontSize: 12.0),
        );
      },
    );
  }

  Widget _progressBar() {
    return ValueListenableBuilder<MoviePreviewPlaybackState>(
      valueListenable: widget.playback.state,
      builder: (context, state, child) {
        final canSeek = state.isInitialized && state.duration > Duration.zero;
        // 以进度条自身渲染宽度作为 seek 与填充的分母（而非整屏宽度），
        // 否则进度条只占屏宽一部分时无法定位到后段。
        return LayoutBuilder(
          key: MoviePreviewControlsOverlay.progressBarKey,
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: canSeek
                  ? (details) =>
                        _seekToProgress(details.localPosition.dx, barWidth)
                  : null,
              onHorizontalDragStart: canSeek
                  ? (details) => _startScrub(details.localPosition.dx, barWidth)
                  : null,
              onHorizontalDragUpdate: canSeek
                  ? (details) =>
                        _updateScrub(details.localPosition.dx, barWidth)
                  : null,
              onHorizontalDragEnd: canSeek ? (_) => _endScrub() : null,
              onHorizontalDragCancel: canSeek ? _cancelScrub : null,
              child: SizedBox(
                height: 36.0,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final progress = _scrubPreview ?? _sliderValueFor(state);
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 2.4,
                          width: constraints.maxWidth,
                          color: Colors.white38,
                        ),
                        FractionallySizedBox(
                          widthFactor: progress,
                          alignment: Alignment.centerLeft,
                          child: Container(height: 2.4, color: Colors.red),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _seekToProgress(double dx, double width) {
    _keepVisibleOnInteraction();
    final state = widget.playback.state.value;
    final target = _progressTarget(dx, width, state.duration);
    if (target == null) return;
    _seekTo(target, stage: 'seek-progress');
  }

  void _startScrub(double dx, double width) {
    _isScrubbing = true;
    _updateScrub(dx, width);
    _keepVisibleOnInteraction();
  }

  void _updateScrub(double dx, double width) {
    if (!_isScrubbing) return;
    final state = widget.playback.state.value;
    final target = _progressTarget(dx, width, state.duration);
    if (target == null) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    if (mounted) {
      setState(() {
        _scrubPreview = ratio;
        _scrubTarget = target;
      });
    } else {
      _scrubPreview = ratio;
      _scrubTarget = target;
    }
  }

  void _endScrub() {
    if (!_isScrubbing) return;
    final target = _scrubTarget;
    final token = _pointerToken;
    final cancelled = _pointerCancelled;
    _clearScrubState();
    _keepVisibleOnInteraction();
    if (target == null || cancelled) return;
    // 与画面横滑一致：抵消 DragGestureRecognizer 对指针取消误发 onEnd。
    scheduleMicrotask(() {
      if (!mounted || token != _pointerToken || _pointerCancelled) return;
      _seekTo(target, stage: 'seek-progress');
    });
  }

  void _cancelScrub() {
    if (!_isScrubbing) return;
    _clearScrubState();
    _keepVisibleOnInteraction();
  }

  void _clearScrubState() {
    _isScrubbing = false;
    if (mounted) {
      setState(() {
        _scrubPreview = null;
        _scrubTarget = null;
      });
    } else {
      _scrubPreview = null;
      _scrubTarget = null;
    }
  }

  Duration? _progressTarget(double dx, double width, Duration duration) {
    if (duration <= Duration.zero || width <= 0) return null;
    final ratio = (dx / width).clamp(0.0, 1.0);
    return Duration(milliseconds: (ratio * duration.inMilliseconds).round());
  }

  double _sliderValueFor(MoviePreviewPlaybackState state) {
    final duration = state.duration.inMilliseconds;
    if (duration <= 0) return 0.0;
    return (state.position.inMilliseconds / duration).clamp(0.0, 1.0);
  }

  Widget _playPauseButton() {
    final isCompleted = _state.isCompleted;
    final isPlaying = _state.isPlaying && !isCompleted;
    return IconButton(
      onPressed: _togglePlayPause,
      tooltip: isCompleted ? '重新播放' : (isPlaying ? '暂停' : '播放'),
      color: Colors.white,
      icon: Icon(
        isCompleted
            ? Icons.replay
            : (isPlaying ? Icons.pause : Icons.play_arrow),
      ),
    );
  }

  Widget _rateButton() {
    final label = _formatRate(_rateController.selectedRate);
    return Padding(
      padding: const EdgeInsets.only(left: 4.0),
      child: Tooltip(
        message: '播放倍速',
        child: TextButton(
          key: MoviePreviewControlsOverlay.rateButtonKey,
          onPressed: _openRateMenu,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            minimumSize: const Size(44.0, 44.0),
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 13.0, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  Widget _indicatorOverlay() {
    return IgnorePointer(
      child: Center(
        child: AnimatedOpacity(
          key: MoviePreviewControlsOverlay.indicatorKey,
          opacity: _indicator.isVisible ? 1.0 : 0.0,
          duration: _opacityDuration,
          onEnd: () {
            if (!_indicator.isVisible && mounted) {
              setState(() {
                _indicator = const _Indicator.none();
              });
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 12.0,
            ),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(8.0),
            ),
            child: _indicator.buildWidget(),
          ),
        ),
      ),
    );
  }
}

// ---- Playback rate controller ---------------------------------------------

/// 管理会话内选定倍速与长按临时 2 倍速，并串行、合并基础倍速写入。
class _PlaybackRateController {
  _PlaybackRateController({required this.playback, required this.onChanged});

  static const boostRate = 2.0;

  final MoviePreviewPlayback playback;
  final VoidCallback onChanged;

  double _selectedRate = 1.0;
  double _appliedRate = 1.0;
  double _desiredRate = 1.0;
  bool _isBoosted = false;
  bool _isSyncing = false;
  bool _isDisposed = false;

  double get selectedRate => _selectedRate;
  bool get isBoosted => _isBoosted;

  void select(double rate) {
    if (_isDisposed || rate == _selectedRate) return;
    _selectedRate = rate;
    onChanged();
    _schedule();
  }

  void startBoost() {
    if (_isDisposed || _isBoosted) return;
    _isBoosted = true;
    onChanged();
    _schedule();
  }

  void endBoost() {
    if (_isDisposed || !_isBoosted) return;
    _isBoosted = false;
    onChanged();
    _schedule();
  }

  /// 页面退出或切换播放实例时，排队恢复选定倍速再停止 UI 通知。
  void restoreAndDispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _isBoosted = false;
    _schedule();
  }

  void _schedule() {
    _desiredRate = _isBoosted ? boostRate : _selectedRate;
    if (_isSyncing) return;
    _isSyncing = true;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    try {
      while (true) {
        final target = _desiredRate;
        if (target == _appliedRate) break;
        try {
          await playback.setRate(target);
        } catch (error, stackTrace) {
          _logIgnored('set-rate', error, stackTrace);
          if (target != _desiredRate) continue;
          _desiredRate = _appliedRate;
          if (!_isDisposed && !_isBoosted && _selectedRate != _appliedRate) {
            _selectedRate = _appliedRate;
            onChanged();
          }
          break;
        }
        _appliedRate = target;
      }
    } finally {
      _isSyncing = false;
    }
  }
}

// ---- Indicator model ------------------------------------------------------

enum _IndicatorKind { none, speedUp, brightness, volume, seek }

@immutable
class _Indicator {
  const _Indicator.none()
    : kind = _IndicatorKind.none,
      value = 0.0,
      target = null,
      offset = null;

  const _Indicator.speedUp()
    : kind = _IndicatorKind.speedUp,
      value = 0.0,
      target = null,
      offset = null;

  const _Indicator.brightness(this.value)
    : kind = _IndicatorKind.brightness,
      target = null,
      offset = null;

  const _Indicator.volume(this.value)
    : kind = _IndicatorKind.volume,
      target = null,
      offset = null;

  const _Indicator.seek(this.target, this.offset)
    : kind = _IndicatorKind.seek,
      value = 0.0;

  final _IndicatorKind kind;
  final double value;
  final Duration? target;
  final Duration? offset;

  bool get isVisible => kind != _IndicatorKind.none;

  Duration? get whenSeekTarget => target;

  Widget buildWidget() {
    switch (kind) {
      case _IndicatorKind.none:
        return const SizedBox.shrink();
      case _IndicatorKind.speedUp:
        return _indicatorRow(Icons.fast_forward, '2x 倍速');
      case _IndicatorKind.brightness:
        return _indicatorRow(
          Icons.brightness_medium,
          '${(value * 100).round()}%',
        );
      case _IndicatorKind.volume:
        return _indicatorRow(Icons.volume_up, '${(value * 100).round()}%');
      case _IndicatorKind.seek:
        final off = offset ?? Duration.zero;
        final sign = off.isNegative ? '-' : '+';
        return _indicatorRow(
          off.isNegative ? Icons.replay : Icons.forward,
          '${_formatDuration(target ?? Duration.zero)}\n$sign${_formatDuration(off.abs())}',
        );
    }
  }
}

Widget _indicatorRow(IconData icon, String text) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: Colors.white, size: 32.0),
      const SizedBox(height: 8.0),
      Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 14.0),
      ),
    ],
  );
}

// ---- Gesture kind ---------------------------------------------------------

enum _GestureKind { none, speedUp, brightness, volume, seek }

// ---- Utilities ------------------------------------------------------------

bool _hasSameControlState(
  MoviePreviewPlaybackState previous,
  MoviePreviewPlaybackState next,
) {
  return previous.isInitialized == next.isInitialized &&
      previous.isPlaying == next.isPlaying &&
      previous.isBuffering == next.isBuffering &&
      previous.isCompleted == next.isCompleted &&
      previous.duration == next.duration &&
      previous.aspectRatio == next.aspectRatio &&
      previous.errorDescription == next.errorDescription;
}

String _formatRate(double rate) {
  final value = rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toString();
  return '${value}x';
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.abs();
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final formatted =
      '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  return duration.isNegative ? '-$formatted' : formatted;
}

Duration _clampDuration(Duration value, Duration min, Duration max) {
  if (value < min) return min;
  if (value > max) return max;
  return value;
}

Future<void> _ignoreErrors(Future<void> Function() action, String stage) async {
  try {
    await action();
  } catch (error, stackTrace) {
    _logIgnored(stage, error, stackTrace);
  }
}

Future<T?> _withResult<T>(Future<T> Function() action, String stage) async {
  try {
    return await action();
  } catch (error, stackTrace) {
    _logIgnored(stage, error, stackTrace);
    return null;
  }
}

void _logIgnored(String stage, Object error, StackTrace stackTrace) {
  debugPrint('movie_preview_controls $stage failed: $error\n$stackTrace');
}

extension on double {
  double get nonZero => this == 0.0 ? 1.0 : this;
}

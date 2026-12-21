import 'dart:async';

import 'package:flutter/material.dart';

/// 应用内统一 SnackBar 提示入口。
///
/// - 普通页面上下文（无任何面板/弹窗/抽屉覆盖）：委托 [ScaffoldMessenger]
///   展示，保持原生 SnackBar 的样式、位置、队列与底部导航栏避让。
/// - 触发上下文位于底部面板、对话框、菜单等 [PopupRoute] 内，或页面路由
///   上方仍有其它路由覆盖，或所属 [Scaffold] 抽屉已打开：改由根 [Overlay]
///   顶层展示覆层 SnackBar，确保提示绘制在所有面板与遮罩之上且可交互。
///
/// 两类展示路径互斥：展示前隐藏另一路径当前提示，同一时刻最多显示一条。
abstract final class AppSnackBar {
  static const Duration _animationDuration = Duration(milliseconds: 250);

  /// 覆层 SnackBar 根节点的测试与调试标识。
  static const Key overlayKey = Key('app-snackbar-overlay');

  /// 每个根 Overlay 上复用的覆层宿主控制器。
  static final Expando<_OverlaySnackBarController> _controllers =
      Expando<_OverlaySnackBarController>('AppSnackBarController');

  /// 展示提示；[snackBar] 的视觉与动作语义与原 [ScaffoldMessenger] 一致。
  static void show(BuildContext context, SnackBar snackBar) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final useOverlay = rootOverlay != null && _needsOverlay(context);

    if (!useOverlay) {
      // 普通页面路径：先隐藏覆层当前提示，避免两条提示同时出现。
      if (rootOverlay != null) {
        _controllers[rootOverlay]?.hideImmediately();
      }
      if (messenger != null) {
        messenger.showSnackBar(snackBar);
      } else if (rootOverlay != null) {
        // 极少数没有 ScaffoldMessenger 的宿主：退化到覆层，保证提示可见。
        _ensureController(rootOverlay).show(snackBar);
      }
      return;
    }

    // 面板/模态路径：立即移除原生 SnackBar，再于根 Overlay 顶层展示。
    messenger?.removeCurrentSnackBar();
    _ensureController(rootOverlay).show(snackBar);
  }

  /// 隐藏当前提示（普通 SnackBar 与覆层 SnackBar 均收起）。
  static void hideCurrent(BuildContext context) {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    if (rootOverlay != null) {
      _controllers[rootOverlay]?.hideCurrent();
    }
  }

  static _OverlaySnackBarController _ensureController(OverlayState overlay) {
    final existing = _controllers[overlay];
    if (existing != null) return existing;
    final controller = _OverlaySnackBarController(overlay);
    _controllers[overlay] = controller;
    overlay.insert(controller.entry);
    return controller;
  }

  /// 触发上下文是否被弹出路由、上层页面路由或抽屉覆盖。
  static bool _needsOverlay(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route == null) {
      // 无 ModalRoute（如裸 Scaffold 宿主）：仅在抽屉打开时使用覆层。
      return _hasOpenDrawer(context);
    }
    if (route is PopupRoute) return true;
    if (!route.isCurrent) return true;
    if (_hasOpenDrawer(context)) return true;
    return _hasOuterRouteAbove(context, route.navigator);
  }

  static bool _hasOpenDrawer(BuildContext context) {
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold == null) return false;
    return scaffold.isDrawerOpen || scaffold.isEndDrawerOpen;
  }

  /// 嵌套导航器场景：若任一外层 [Navigator] 还有位于当前子树之上的路由，
  /// 当前上下文的页面已被盖住，需要改走根 Overlay。
  static bool _hasOuterRouteAbove(
    BuildContext context,
    NavigatorState? nearestNavigator,
  ) {
    var covered = false;
    context.visitAncestorElements((element) {
      if (element is StatefulElement && element.state is NavigatorState) {
        final navigator = element.state as NavigatorState;
        if (navigator != nearestNavigator &&
            navigator.mounted &&
            navigator.canPop()) {
          covered = true;
          return false;
        }
      }
      return true;
    });
    return covered;
  }
}

class _OverlaySnackBarController {
  _OverlaySnackBarController(this.overlay);

  final OverlayState overlay;
  late final OverlayEntry entry = OverlayEntry(
    builder: (_) => _OverlaySnackBarHost(controller: this),
  );

  _OverlaySnackBarHostState? _host;
  SnackBar? _pending;
  bool _pendingHide = false;

  void _attach(_OverlaySnackBarHostState host) {
    _host = host;
    final pending = _pending;
    final hide = _pendingHide;
    _pending = null;
    _pendingHide = false;
    if (pending != null) {
      host.showSnackBar(pending);
    } else if (hide) {
      host.hideCurrent();
    }
  }

  void _detach(_OverlaySnackBarHostState host) {
    if (identical(_host, host)) _host = null;
  }

  void show(SnackBar snackBar) {
    _pending = snackBar;
    _pendingHide = false;
    _bringToTop();
    final host = _host;
    if (host != null && host.mounted) {
      _pending = null;
      host.showSnackBar(snackBar);
      return;
    }
    entry.markNeedsBuild();
  }

  /// 确保覆层条目位于根 Overlay 最顶层：后打开的面板/对话框可能插入在
  /// 已有条目之上，若不重排会把提示再次盖住。
  void _bringToTop() {
    if (!overlay.mounted) return;
    entry.remove();
    overlay.insert(entry);
  }

  void hideCurrent() {
    final host = _host;
    if (host != null && host.mounted) {
      host.hideCurrent();
      return;
    }
    _pending = null;
    _pendingHide = true;
    entry.markNeedsBuild();
  }

  void hideImmediately() {
    final host = _host;
    if (host != null && host.mounted) {
      host.hideImmediately();
      return;
    }
    _pending = null;
    _pendingHide = true;
    entry.markNeedsBuild();
  }
}

class _OverlaySnackBarHost extends StatefulWidget {
  const _OverlaySnackBarHost({required this.controller});

  final _OverlaySnackBarController controller;

  @override
  State<_OverlaySnackBarHost> createState() => _OverlaySnackBarHostState();
}

class _OverlaySnackBarHostState extends State<_OverlaySnackBarHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: AppSnackBar._animationDuration,
    reverseDuration: AppSnackBar._animationDuration,
  );

  SnackBar? _original;
  SnackBar? _displayed;
  Timer? _timer;
  bool _dismissing = false;
  bool _disposed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _animation.addStatusListener(_onAnimationStatus);
    widget.controller._attach(this);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _animation.removeStatusListener(_onAnimationStatus);
    widget.controller._detach(this);
    _animation.dispose();
    super.dispose();
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (_disposed) return;
    if (status == AnimationStatus.completed) {
      final bar = _original;
      if (bar == null || bar.persist || _dismissing) return;
      _timer?.cancel();
      _timer = Timer(bar.duration, _hide);
    } else if (status == AnimationStatus.dismissed && _dismissing) {
      _timer?.cancel();
      _timer = null;
      _dismissing = false;
      if (!mounted) return;
      setState(() {
        _original = null;
        _displayed = null;
      });
    }
  }

  void showSnackBar(SnackBar snackBar) {
    _timer?.cancel();
    _timer = null;
    _dismissing = false;
    _generation += 1;
    _original = snackBar;
    _displayed = _buildDisplaySnackBar(snackBar);
    _animation.value = 0.0;
    if (mounted) setState(() {});
    if (!_disposed) _animation.forward();
  }

  void hideCurrent() {
    if (_displayed == null || _dismissing) return;
    _timer?.cancel();
    _timer = null;
    if (_animation.isDismissed) {
      hideImmediately();
      return;
    }
    _dismissing = true;
    if (!_disposed) _animation.reverse();
  }

  void hideImmediately() {
    _timer?.cancel();
    _timer = null;
    _dismissing = false;
    if (!_disposed) _animation.value = 0.0;
    if (!mounted) return;
    setState(() {
      _original = null;
      _displayed = null;
    });
  }

  void _hide() {
    hideCurrent();
  }

  void _dismissBySwipe() {
    hideImmediately();
  }

  SnackBar _buildDisplaySnackBar(SnackBar origin) {
    final action = origin.action;
    final wrappedAction = action == null
        ? null
        : SnackBarAction(
            label: action.label,
            textColor: action.textColor,
            disabledTextColor: action.disabledTextColor,
            backgroundColor: action.backgroundColor,
            disabledBackgroundColor: action.disabledBackgroundColor,
            onPressed: () {
              action.onPressed();
              _hide();
            },
          );
    return SnackBar(
      key: origin.key ?? UniqueKey(),
      content: origin.content,
      backgroundColor: origin.backgroundColor,
      elevation: origin.elevation,
      margin: origin.margin,
      padding: origin.padding,
      width: origin.width,
      shape: origin.shape,
      hitTestBehavior: origin.hitTestBehavior,
      behavior: origin.behavior,
      action: wrappedAction,
      actionOverflowThreshold: origin.actionOverflowThreshold,
      showCloseIcon: origin.showCloseIcon,
      closeIconColor: origin.closeIconColor,
      duration: origin.duration,
      persist: origin.persist,
      animation: _animation,
      onVisible: origin.onVisible,
      // 内部 Dismissible 改为无手势，滑动手势由外层按原方向处理。
      dismissDirection: DismissDirection.none,
      clipBehavior: origin.clipBehavior,
    );
  }

  @override
  Widget build(BuildContext context) {
    final origin = _original;
    final displayed = _displayed;
    if (origin == null || displayed == null) return const SizedBox.shrink();

    // 局部 ScaffoldMessenger 仅用于承接 SnackBar 内部动作按钮对
    // ScaffoldMessenger.of(context) 的调用，避免影响应用级 SnackBar。
    Widget content = ScaffoldMessenger(
      child: HeroMode(enabled: false, child: displayed),
    );

    final dismissDirection =
        origin.dismissDirection ??
        SnackBarTheme.of(context).dismissDirection ??
        DismissDirection.down;
    if (dismissDirection != DismissDirection.none) {
      content = Dismissible(
        key: ValueKey<int>(_generation),
        direction: dismissDirection,
        resizeDuration: null,
        onDismissed: (_) => _dismissBySwipe(),
        child: content,
      );
    }

    final behavior =
        origin.behavior ??
        SnackBarTheme.of(context).behavior ??
        SnackBarBehavior.fixed;
    if (behavior == SnackBarBehavior.floating) {
      content = SafeArea(top: false, child: content);
    }

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottomInset,
      child: KeyedSubtree(key: AppSnackBar.overlayKey, child: content),
    );
  }
}

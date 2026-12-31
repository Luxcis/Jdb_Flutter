import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/ai_translation/ai_translation_service.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';
import 'package:jade/core/ai_translation/ai_translation_settings_store.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/selectable_copy_search_text.dart';
import 'package:jade/router/routes.dart';

/// 影片详情页顶部可折叠标题栏。
///
/// 作为详情页 [NestedScrollView] 滚动头部的第一个 sliver：
/// - 页面处于顶部时按标题实际行数展开，多行展示完整标题；
/// - 用户向下滚动后立即收拢为单行并以省略号隐藏超出部分，高度随滚动连续收缩；
/// - 收起后固定在页面顶部（pinned），TabBar 固定在其下方；
/// - 展开态与收起态标题均支持长按选择，菜单与评论正文一致（复制、搜索、全选）；
/// - 展开态标题区域末尾提供「AI 翻译」按钮：点击后按已保存配置把标题翻译为
///   中文，并可在译文与原文间切换；收起态不显示该按钮。
class MovieDetailTitleBar extends StatefulWidget {
  const MovieDetailTitleBar({
    super.key,
    required this.title,
    this.translationService,
    this.settingsLoader,
  });

  final String title;

  /// 翻译服务；未提供时使用默认实现，测试可注入假 `http.Client`。
  final AiTranslationService? translationService;

  /// AI 翻译配置读取；未提供时读取本地配置，测试可注入固定值。
  final Future<AiTranslationSettings> Function()? settingsLoader;

  /// 标题左侧内边距：返回按钮宽 56，加上与原 AppBar 标题间距一致的 16。
  static const double _leadingPadding = 72;
  static const double _trailingPadding = 16;

  /// 标题底部留白，使单行标题在 toolbar 内垂直居中。
  static const double _bottomPadding = 14;

  /// 多行标题相对状态栏的顶部留白。
  static const double _topGap = 8;

  /// 展开态高度占屏幕可用高度的最大比例，避免极端超长标题占满屏幕。
  static const double _maxHeightFactor = 0.4;

  /// 翻译按钮命中区域尺寸；单行标题下仍能容纳在收起态高度内。
  static const double _translateButtonSize = 40;

  /// 翻译按钮与标题之间的间距。
  static const double _translateButtonGap = 4;

  /// 展开态测量标题时为翻译按钮预留的水平空间。
  static const double _translateButtonReserve =
      _translateButtonSize + _translateButtonGap;

  @override
  State<MovieDetailTitleBar> createState() => _MovieDetailTitleBarState();
}

/// 标题翻译按钮的状态机：未翻译 → 请求中 → 已缓存（原文/译文切换）或失败回退。
enum _TitleTranslationPhase { idle, translating, translated }

class _MovieDetailTitleBarState extends State<MovieDetailTitleBar> {
  _TitleTranslationPhase _translationPhase = _TitleTranslationPhase.idle;

  /// 本次页面生命周期内缓存的译文；为 null 表示尚未成功翻译。
  String? _translatedTitle;

  /// 当前标题区展示译文还是原文。
  bool _showTranslation = false;

  bool get _translating =>
      _translationPhase == _TitleTranslationPhase.translating;

  @override
  void didUpdateWidget(covariant MovieDetailTitleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) {
      _translationPhase = _TitleTranslationPhase.idle;
      _translatedTitle = null;
      _showTranslation = false;
    }
  }

  AiTranslationService get _service =>
      widget.translationService ?? const AiTranslationService();

  Future<AiTranslationSettings> _loadSettings() {
    final loader = widget.settingsLoader;
    if (loader != null) return loader();
    return AiTranslationSettingsStore.createDefault().then(
      (store) => store.read(),
    );
  }

  Future<void> _handleTranslatePressed() async {
    if (_translating) return;
    // 已有译文时只切换展示，不重复发起请求。
    if (_translatedTitle != null) {
      setState(() => _showTranslation = !_showTranslation);
      return;
    }
    // 点击后立即进入加载态，覆盖配置读取阶段，避免极快双击重复发起请求。
    setState(() => _translationPhase = _TitleTranslationPhase.translating);
    AiTranslationSettings settings;
    try {
      settings = await _loadSettings();
    } catch (_) {
      if (!mounted) return;
      setState(() => _translationPhase = _TitleTranslationPhase.idle);
      _showNotConfigured();
      return;
    }
    if (!mounted) return;
    if (!settings.isConfigured) {
      setState(() => _translationPhase = _TitleTranslationPhase.idle);
      _showNotConfigured();
      return;
    }
    final result = await _service.translate(
      settings: settings,
      text: widget.title,
    );
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _translationPhase = _TitleTranslationPhase.translated;
        _translatedTitle = result.translation;
        _showTranslation = true;
      } else {
        _translationPhase = _TitleTranslationPhase.idle;
      }
    });
    if (!result.isSuccess) {
      final message = result.message ?? '翻译失败，请重试';
      AppSnackBar.show(context, SnackBar(content: Text(message)));
    }
  }

  /// 未配置（含读取失败）时引导用户前往 AI 翻译设置页，不发起请求。
  void _showNotConfigured() {
    final router = GoRouter.of(context);
    AppSnackBar.show(
      context,
      SnackBar(
        content: const Text('请先在设置中配置 AI 翻译'),
        action: SnackBarAction(
          label: '去配置',
          onPressed: () => router.push(AppRoutes.profileAiTranslation),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.titleLarge ?? const TextStyle(fontSize: 22))
        .copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
        );
    final showingTranslation = _showTranslation && _translatedTitle != null;
    final displayTitle = showingTranslation ? _translatedTitle! : widget.title;
    final hasTranslateButton = widget.title.trim().isNotEmpty;
    final layout = _TitleLayout.measure(
      context: context,
      title: displayTitle,
      style: style,
      hasTranslateButton: hasTranslateButton,
    );
    return SliverAppBar(
      key: const Key('movie-detail-title-bar'),
      pinned: true,
      backgroundColor: theme.colorScheme.surface,
      toolbarHeight: layout.collapsedHeight,
      expandedHeight: layout.expandedHeight,
      flexibleSpace: _CollapsingTitle(
        title: displayTitle,
        style: style,
        expandedMaxLines: layout.expandedMaxLines,
        expandedVisiblePrefix: layout.expandedVisiblePrefix,
        collapsedVisiblePrefix: layout.collapsedVisiblePrefix,
        translateButton: hasTranslateButton
            ? _TranslateButton(
                translating: _translating,
                showingTranslation: showingTranslation,
                onPressed: _handleTranslatePressed,
              )
            : null,
      ),
    );
  }
}

/// 标题在展开/收起两种形态下的布局结果。
class _TitleLayout {
  const _TitleLayout({
    required this.collapsedHeight,
    required this.expandedHeight,
    required this.expandedMaxLines,
    required this.expandedVisiblePrefix,
    required this.collapsedVisiblePrefix,
  });

  /// 收起态高度，不含状态栏内边距；大字号下自动加高，避免单行标题被裁剪。
  final double collapsedHeight;

  /// 展开态高度，不含状态栏内边距。
  final double expandedHeight;

  /// 展开态允许显示的最大行数；常规标题等于实际行数，极端超长标题按高度上限截断。
  final int expandedMaxLines;

  /// 展开态省略号之前的可见文本前缀；未截断时为完整标题。
  final String expandedVisiblePrefix;

  /// 收起态单行省略之前的可见文本前缀；完整显示时为完整标题。
  final String collapsedVisiblePrefix;

  static _TitleLayout measure({
    required BuildContext context,
    required String title,
    required TextStyle style,
    required bool hasTranslateButton,
  }) {
    final mediaQuery = MediaQuery.of(context);
    final textDirection = Directionality.of(context);
    final textScaler = mediaQuery.textScaler;
    final baseMaxWidth = math.max(
      0.0,
      mediaQuery.size.width -
          MovieDetailTitleBar._leadingPadding -
          MovieDetailTitleBar._trailingPadding,
    );
    // 展开态在标题后展示翻译按钮，测量时为按钮预留水平空间，避免文字被遮挡；
    // 收起态不显示按钮，仍使用完整宽度。
    final expandedMaxWidth = math.max(
      0.0,
      baseMaxWidth -
          (hasTranslateButton
              ? MovieDetailTitleBar._translateButtonReserve
              : 0),
    );
    final painter = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: expandedMaxWidth);
    final metrics = painter.computeLineMetrics();
    final lineCount = metrics.length;
    final textHeight = painter.height;
    final lineHeight = lineCount > 0 ? textHeight / lineCount : 0.0;
    painter.dispose();
    // 空标题没有可测量的行高，退化为标准单行标题栏。
    if (lineCount == 0 || textHeight <= 0 || lineHeight <= 0) {
      return _TitleLayout(
        collapsedHeight: kToolbarHeight,
        expandedHeight: kToolbarHeight,
        expandedMaxLines: 1,
        expandedVisiblePrefix: title,
        collapsedVisiblePrefix: title,
      );
    }

    // 收起态按实际单行高度计算，随系统字号放大自动加高，避免标题被垂直裁剪。
    final collapsedHeight = math.max(
      kToolbarHeight,
      lineHeight +
          MovieDetailTitleBar._topGap +
          MovieDetailTitleBar._bottomPadding,
    );

    // 展开态不超过屏幕可用高度的一定比例；同时保证不低于收起态高度。
    final availableHeight =
        (mediaQuery.size.height - mediaQuery.padding.top) *
        MovieDetailTitleBar._maxHeightFactor;
    final preferredHeight =
        textHeight +
        MovieDetailTitleBar._bottomPadding +
        MovieDetailTitleBar._topGap;
    final expandedHeight = math.max(
      collapsedHeight,
      math.min(preferredHeight, math.max(collapsedHeight, availableHeight)),
    );

    // 极端超长标题按可容纳行数截断；常规标题保留全部行数。
    final capacity =
        (expandedHeight -
            MovieDetailTitleBar._bottomPadding -
            MovieDetailTitleBar._topGap) /
        lineHeight;
    final maxLines = math.max(1, capacity.floor());
    final expandedMaxLines = math.min(lineCount, maxLines);
    // 可见前缀只在标题栏构建时计算一次：滚动帧内只重建标题本体，不重复测量文本。
    return _TitleLayout(
      collapsedHeight: collapsedHeight,
      expandedHeight: expandedHeight,
      expandedMaxLines: expandedMaxLines,
      expandedVisiblePrefix: expandedMaxLines >= lineCount
          ? title
          : visiblePrefixOf(
              text: title,
              style: style,
              maxLines: expandedMaxLines,
              maxWidth: expandedMaxWidth,
              textDirection: textDirection,
              textScaler: textScaler,
            ),
      collapsedVisiblePrefix: visiblePrefixOf(
        text: title,
        style: style,
        maxLines: 1,
        maxWidth: baseMaxWidth,
        textDirection: textDirection,
        textScaler: textScaler,
      ),
    );
  }
}

/// 标题本体：折叠进度由滚动距离决定，多行标题与单行省略标题随进度交叉淡入淡出。
///
/// 标题栏高度由 [SliverAppBar] 随滚动连续收缩；标题在两态之间按同一进度做淡入淡出，
/// 使收缩过程看起来是连续的动画，而不是滚动一开始就瞬间切换为单行。翻译按钮位于
/// 展开层内，随展开层一起淡出，收起态不可见。
class _CollapsingTitle extends StatelessWidget {
  const _CollapsingTitle({
    required this.title,
    required this.style,
    required this.expandedMaxLines,
    required this.expandedVisiblePrefix,
    required this.collapsedVisiblePrefix,
    this.translateButton,
  });

  final String title;
  final TextStyle style;
  final int expandedMaxLines;
  final String expandedVisiblePrefix;
  final String collapsedVisiblePrefix;
  final Widget? translateButton;

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final range = settings == null
        ? 0.0
        : settings.maxExtent - settings.minExtent;
    final progress = range <= 0
        ? 0.0
        : ((settings!.maxExtent - settings.currentExtent) / range).clamp(
            0.0,
            1.0,
          );
    final expandedOpacity = 1 - _linearStep(progress, 0.0, 0.45);
    final collapsedOpacity = _linearStep(progress, 0.35, 0.85);
    // 展开态与收起态同时存在时只让较明显的一层参与无障碍朗读。
    final showCollapsedSemantics = progress >= 0.5;
    return Padding(
      padding: EdgeInsets.only(
        left: MovieDetailTitleBar._leadingPadding,
        right: MovieDetailTitleBar._trailingPadding,
        top: MediaQuery.paddingOf(context).top,
        bottom: MovieDetailTitleBar._bottomPadding,
      ),
      child: ClipRect(
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              if (expandedOpacity > 0.001)
                Opacity(
                  key: const Key('movie-detail-title-expanded-opacity'),
                  opacity: expandedOpacity,
                  child: ExcludeSemantics(
                    excluding: showCollapsedSemantics,
                    child: _buildExpandedTitle(),
                  ),
                ),
              if (collapsedOpacity > 0.001)
                Opacity(
                  key: const Key('movie-detail-title-collapsed-opacity'),
                  opacity: collapsedOpacity,
                  child: ExcludeSemantics(
                    excluding: !showCollapsedSemantics,
                    child: SelectableCopySearchText(
                      key: const Key('movie-detail-title-text-collapsed'),
                      text: title,
                      style: style,
                      maxLines: 1,
                      visiblePrefix: collapsedVisiblePrefix,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedTitle() {
    final button = translateButton;
    if (button == null) {
      return SelectableCopySearchText(
        key: const Key('movie-detail-title-text'),
        text: title,
        style: style,
        maxLines: expandedMaxLines,
        visiblePrefix: expandedVisiblePrefix,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: SelectableCopySearchText(
            key: const Key('movie-detail-title-text'),
            text: title,
            style: style,
            maxLines: expandedMaxLines,
            visiblePrefix: expandedVisiblePrefix,
          ),
        ),
        const SizedBox(width: MovieDetailTitleBar._translateButtonGap),
        button,
      ],
    );
  }
}

/// 展开态标题末尾的翻译按钮：请求中显示加载指示，成功后切换为「显示原文」。
class _TranslateButton extends StatelessWidget {
  const _TranslateButton({
    required this.translating,
    required this.showingTranslation,
    required this.onPressed,
  });

  final bool translating;
  final bool showingTranslation;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = translating ? '正在翻译' : (showingTranslation ? '显示原文' : '翻译标题');
    return SizedBox(
      key: const Key('movie-detail-title-translate-button'),
      width: MovieDetailTitleBar._translateButtonSize,
      height: MovieDetailTitleBar._translateButtonSize,
      child: translating
          ? Semantics(
              label: label,
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : IconButton(
              tooltip: label,
              icon: Icon(showingTranslation ? Icons.undo : Icons.translate),
              iconSize: 20,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: MovieDetailTitleBar._translateButtonSize,
                height: MovieDetailTitleBar._translateButtonSize,
              ),
              visualDensity: VisualDensity.compact,
              onPressed: onPressed,
            ),
    );
  }
}

/// 把 [value] 从 [begin, end] 线性映射到 0..1，区间外夹取。
double _linearStep(double value, double begin, double end) {
  if (value <= begin) return 0;
  if (value >= end) return 1;
  return (value - begin) / (end - begin);
}

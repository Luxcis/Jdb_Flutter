import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/cache_service.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/providers/settings_provider.dart';
import 'package:jade/core/providers/theme_provider.dart';
import 'package:jade/core/widgets/app_snack_bar.dart';
import 'package:jade/core/widgets/confirm_dialog.dart';
import 'package:jade/features/profile/services/app_version_service.dart';
import 'package:jade/features/profile/services/update_check_session.dart';
import 'package:jade/core/ai_translation/ai_translation_settings_store.dart';
import 'package:jade/features/profile/services/update_service.dart';
import 'package:jade/features/profile/widgets/profile_pickers.dart';
import 'package:jade/features/profile/widgets/profile_update_dialog.dart';
import 'package:jade/router/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({
    super.key,
    this.cacheService,
    this.appVersionService,
    this.updateCheckSession,
    this.updateHttpClient,
    this.aiTranslationSettingsStore,
  });

  final CacheService? cacheService;
  final AppVersionService? appVersionService;

  /// 检查更新结论的会话级记录；默认共享进程级单例（测试可注入独立实例）。
  final UpdateCheckSession? updateCheckSession;

  /// 检查更新使用的 http.Client；仅测试注入，默认按既有行为创建。
  final http.Client? updateHttpClient;

  /// AI 翻译配置 store；默认按需创建（测试可注入内存实现）。
  final AiTranslationSettingsStore? aiTranslationSettingsStore;

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  static const _versionTapWindow = Duration(seconds: 2);

  late final CacheService _cacheService;
  late final AppVersionService _appVersionService;
  late final UpdateCheckSession _updateCheckSession;
  Timer? _versionTapTimer;
  var _versionTapCount = 0;
  int? _cacheSizeBytes;
  String _appVersion = '…';
  var _checkingUpdate = false;
  GitHubReleaseAsset? _selectedUpdateAsset;
  AiTranslationSettingsStore? _aiTranslationSettingsStore;

  /// null 表示状态加载中。
  bool? _aiTranslationConfigured;

  @override
  void initState() {
    super.initState();
    _cacheService = widget.cacheService ?? JdbImageCacheService();
    _appVersionService =
        widget.appVersionService ?? const PackageAppVersionService();
    _updateCheckSession =
        widget.updateCheckSession ?? UpdateCheckSession.shared;
    unawaited(_loadCacheSize());
    unawaited(_loadAppVersion());
    unawaited(_loadAiTranslationStatus());
  }

  void _onVersionTap() {
    final settings = context.read<SettingsProvider>();
    if (settings.onlinePlaybackSettingVisible) return;
    if (_versionTapCount == 0) {
      _versionTapTimer = Timer(_versionTapWindow, _resetVersionTapCount);
    }
    _versionTapCount++;
    if (_versionTapCount < 5) return;
    _resetVersionTapCount();
    unawaited(settings.revealOnlinePlaybackSetting());
    AppSnackBar.show(context, const SnackBar(content: Text('已显示在线播放设置')));
  }

  void _resetVersionTapCount() {
    _versionTapTimer?.cancel();
    _versionTapTimer = null;
    _versionTapCount = 0;
  }

  @override
  void dispose() {
    _versionTapTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCacheSize() async {
    try {
      final size = await _cacheService.getCacheSizeBytes();
      if (!mounted) return;
      setState(() => _cacheSizeBytes = size);
    } catch (_) {
      // 计算失败时回落为 0 并允许后续操作，避免异常逃逸或停在「计算中…」。
      if (!mounted) return;
      setState(() => _cacheSizeBytes = 0);
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final version = await _appVersionService.loadVersion();
      if (!mounted) return;
      setState(() {
        _appVersion = version;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _appVersion = '未知');
    }
  }

  /// 异步读取 AI 翻译配置状态；读取失败按「未配置」处理。
  Future<void> _loadAiTranslationStatus() async {
    try {
      final store = _aiTranslationSettingsStore ??=
          widget.aiTranslationSettingsStore ??
          await AiTranslationSettingsStore.createDefault();
      final settings = await store.read();
      if (!mounted) return;
      setState(() => _aiTranslationConfigured = settings.isConfigured);
    } catch (_) {
      if (!mounted) return;
      setState(() => _aiTranslationConfigured = false);
    }
  }

  Future<void> _openAiTranslationSettings() async {
    await context.push(AppRoutes.profileAiTranslation);
    if (!mounted) return;
    unawaited(_loadAiTranslationStatus());
  }

  Future<void> _checkForUpdate() async {
    if (_checkingUpdate) return;
    // 版本仍在读取或读取失败时无法可靠判断是否有更新，直接提示重试，
    // 避免拿占位版本比较得出「有新版本」的错误结论。
    if (_appVersion == '…' || _appVersion == '未知') {
      AppSnackBar.show(context, const SnackBar(content: Text('检查更新失败，请重试')));
      return;
    }
    setState(() => _checkingUpdate = true);
    try {
      final proxy = context.read<SettingsProvider>().githubProxy;
      final checker = UpdateChecker(
        currentVersion: _appVersion,
        proxy: proxy,
        client: widget.updateHttpClient,
      );
      final result = await checker.check();
      if (!mounted) return;
      _updateCheckSession.record(result.hasUpdate);
      if (!result.hasUpdate) {
        AppSnackBar.show(context, const SnackBar(content: Text('已是最新版本')));
        return;
      }
      await _showUpdateDialog(result);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(context, const SnackBar(content: Text('检查更新失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _showUpdateDialog(UpdateCheckResult result) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(
        result: result,
        download: _downloadApk,
        install: _verifyAndInstallApk,
      ),
    );
  }

  /// 下载选中 ABI 的 APK 并记录对应资产，供安装时校验哈希；进度通过
  /// onProgress 上报。
  Future<String> _downloadApk(
    UpdateCheckResult result,
    void Function(int received, int total) onProgress,
  ) async {
    final proxy = context.read<SettingsProvider>().githubProxy;
    final deviceInfo = await DeviceInfoPlugin().androidInfo;
    final installer = UpdateInstaller(proxy: proxy);
    final asset = installer.pickAsset(result.release, deviceInfo.supportedAbis);
    _selectedUpdateAsset = asset;
    return installer.download(asset, onProgress: onProgress);
  }

  /// 校验已下载 APK 并在通过后调起系统安装器：下载完成后由弹窗自动触发，
  /// 校验失败后由「安装」按钮手动重试。不一致 → 删除已下载文件并阻止安装；
  /// 无法校验 → fail-closed 阻止安装；一致 → 调起安装器（调起失败保持既有降级语义）。
  Future<ApkInstallOutcome> _verifyAndInstallApk(String apkPath) async {
    final proxy = context.read<SettingsProvider>().githubProxy;
    final asset = _selectedUpdateAsset;
    final installer = UpdateInstaller(proxy: proxy);
    if (asset == null) {
      return ApkInstallOutcome.hashUnavailable;
    }
    final verification = await installer.verifyApk(apkPath, asset);
    switch (verification.status) {
      case UpdateHashStatus.verified:
        break;
      case UpdateHashStatus.mismatch:
        await installer.deleteApk(apkPath);
        return ApkInstallOutcome.hashMismatch;
      case UpdateHashStatus.unavailable:
        return ApkInstallOutcome.hashUnavailable;
    }
    final opened = await OpenFilex.open(apkPath);
    return opened.type == ResultType.done
        ? ApkInstallOutcome.opened
        : ApkInstallOutcome.openFailed;
  }

  Future<void> _confirmAndClearCache() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: '清除图片缓存？',
      content: '将删除已下载的封面与剧照。',
      confirmLabel: '清除',
    );
    if (!confirmed || !mounted) return;
    try {
      await _cacheService.clearAll();
      if (!mounted) return;
      setState(() => _cacheSizeBytes = 0);
      AppSnackBar.show(context, const SnackBar(content: Text('缓存已清除')));
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(context, const SnackBar(content: Text('清除失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final blurMovieImages = context.select<SettingsProvider, bool>(
      (settings) => settings.blurMovieImages,
    );
    final githubProxy = context.select<SettingsProvider, String>(
      (s) => s.githubProxy,
    );
    final dm = context.watch<DomainManager>();
    final themeMode = context.watch<ThemeProvider>().themeMode;
    final onlinePlaybackSettingVisible = context.select<SettingsProvider, bool>(
      (s) => s.onlinePlaybackSettingVisible,
    );
    final onlinePlaybackBaseUrl = context.select<SettingsProvider, String>(
      (s) => s.onlinePlaybackBaseUrl,
    );
    final updateCheckButton = ListenableBuilder(
      listenable: _updateCheckSession,
      builder: (context, _) => _buildUpdateButton(_updateCheckSession.status),
    );
    final cells = <Widget>[
      ListTile(
        leading: const Icon(Icons.brightness_6_outlined),
        title: const Text('外观模式'),
        subtitle: Text(themeModeLabel(themeMode)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openAppearancePicker(context),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.blur_on_outlined),
        title: const Text('影片图片模糊'),
        value: blurMovieImages,
        onChanged: context.read<SettingsProvider>().setBlurMovieImages,
      ),
      ListTile(
        leading: const Icon(Icons.swap_horiz),
        title: const Text('线路选择'),
        subtitle: Text(dm.isAutoMode ? '自动' : hostOf(dm.currentUrl)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openLinePicker(context),
      ),
      ListTile(
        leading: const Icon(Icons.cleaning_services_outlined),
        title: const Text('清除缓存'),
        subtitle: Text(
          _cacheSizeBytes == null ? '计算中' : formatCacheSize(_cacheSizeBytes!),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _confirmAndClearCache,
      ),
      ListTile(
        leading: const Icon(Icons.public),
        title: const Text('GitHub 代理'),
        subtitle: Text(githubProxyLabel(githubProxy)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openGithubProxyPicker(context),
      ),
      ListTile(
        leading: const Icon(Icons.translate),
        title: const Text('AI 翻译'),
        subtitle: Text(
          _aiTranslationConfigured == null
              ? '…'
              : (_aiTranslationConfigured! ? '已配置' : '未配置'),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openAiTranslationSettings,
      ),
      if (onlinePlaybackSettingVisible)
        ListTile(
          key: const Key('online-playback-base-url'),
          leading: const Icon(Icons.smart_display_outlined),
          title: const Text('在线播放地址'),
          subtitle: Text(
            onlinePlaybackBaseUrl.isEmpty ? '未配置' : onlinePlaybackBaseUrl,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _editOnlinePlaybackBaseUrl(),
        ),
      ListTile(
        leading: const Icon(Icons.info_outline),
        title: const Text('版本'),
        subtitle: Text(_appVersion),
        trailing: updateCheckButton,
        onTap: _onVersionTap,
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView.separated(
        itemCount: cells.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, index) => cells[index],
      ),
    );
  }

  /// 检查更新入口按钮：检查中显示加载态；本次运行已确认「已是最新版」
  /// 时显示不可点击的「暂无更新」；其余情况保持「检查更新」可点击。
  Widget _buildUpdateButton(UpdateCheckStatus status) {
    if (_checkingUpdate) {
      return const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (status == UpdateCheckStatus.upToDate) {
      return const TextButton(onPressed: null, child: Text('暂无更新'));
    }
    return TextButton(onPressed: _checkForUpdate, child: const Text('检查更新'));
  }

  /// 弹出外观模式选择弹窗；选中后立即生效并持久化。
  void _openAppearancePicker(BuildContext context) {
    final theme = context.read<ThemeProvider>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('外观模式'),
              ),
            ),
            for (final mode in ThemeMode.values)
              ListTile(
                title: Text(themeModeLabel(mode)),
                trailing: theme.themeMode == mode
                    ? const Icon(Icons.check)
                    : null,
                onTap: () {
                  theme.setThemeMode(mode);
                  Navigator.pop(sheetContext);
                },
              ),
          ],
        ),
      ),
    );
  }

  /// 弹出线路选择弹窗；选中后立即生效并提示。
  void _openLinePicker(BuildContext context) {
    final dm = context.read<DomainManager>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => LinePickerSheet(
        domainManager: dm,
        onSelected: (String? url) {
          if (url == null) return;
          final isAuto = url == 'auto';
          if (isAuto) {
            unawaited(dm.selectAuto());
          } else {
            unawaited(dm.select(url));
          }
          ApiClient.instance.swapBaseUrl(dm.currentUrl);
          Navigator.pop(sheetContext);
          AppSnackBar.show(
            context,
            SnackBar(
              content: Text(isAuto ? '已切换到自动线路' : '已切换到 ${hostOf(url)}'),
            ),
          );
        },
      ),
    );
  }

  /// 弹出 GitHub 代理选择弹窗；选中后立即生效并持久化。
  void _openGithubProxyPicker(BuildContext context) {
    final settingsProvider = context.read<SettingsProvider>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) =>
          GithubProxyPickerSheet(settingsProvider: settingsProvider),
    );
  }

  Future<void> _editOnlinePlaybackBaseUrl() async {
    final settingsProvider = context.read<SettingsProvider>();
    final baseUrl = await showDialog<String>(
      context: context,
      builder: (_) => OnlinePlayBaseUrlDialog(
        initialValue: settingsProvider.onlinePlaybackBaseUrl,
      ),
    );
    if (baseUrl == null || !mounted) return;
    await settingsProvider.setOnlinePlaybackBaseUrl(baseUrl);
    if (!mounted) return;
    AppSnackBar.show(
      context,
      SnackBar(content: Text(baseUrl.trim().isEmpty ? '已清除播放地址' : '播放地址已保存')),
    );
  }
}

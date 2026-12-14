// lib/core/providers/settings_provider.dart
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/utils/github_proxy.dart';
import 'package:jade/core/utils/online_play_url.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider._(this._prefs);
  final SharedPreferences _prefs;
  bool _blurMovieImages = true;
  String _githubProxy = '';
  String _onlinePlaybackTemplate = '';
  bool _onlinePlaybackSettingVisible = false;

  bool get blurMovieImages => _blurMovieImages;
  String get githubProxy => _githubProxy;

  /// 自定义在线播放地址模板；空串表示未配置，详情页沿用内置播放源。
  String get onlinePlaybackTemplate => _onlinePlaybackTemplate;
  bool get onlinePlaybackSettingVisible => _onlinePlaybackSettingVisible;

  static Future<SettingsProvider> create(SharedPreferences prefs) async {
    final p = SettingsProvider._(prefs);
    p._blurMovieImages = prefs.getBool(StorageKeys.blurMovieImages) ?? true;
    p._githubProxy = prefs.getString(StorageKeys.githubProxy) ?? '';
    final storedTemplate = prefs.getString(StorageKeys.onlinePlaybackTemplate);
    p._onlinePlaybackTemplate = isValidOnlinePlayTemplate(storedTemplate ?? '')
        ? normalizeOnlinePlayTemplate(storedTemplate!)
        : '';
    p._onlinePlaybackSettingVisible =
        prefs.getBool(StorageKeys.onlinePlaybackSettingVisible) ?? false;
    return p;
  }

  Future<void> setBlurMovieImages(bool value) async {
    _blurMovieImages = value;
    await _prefs.setBool(StorageKeys.blurMovieImages, value);
    notifyListeners();
  }

  /// 保存在线播放地址模板；空串清除配置，非法模板忽略并保持现状。
  Future<void> setOnlinePlaybackTemplate(String value) async {
    final normalized = normalizeOnlinePlayTemplate(value);
    if (normalized.isNotEmpty && !isValidOnlinePlayTemplate(normalized)) {
      return;
    }
    if (_onlinePlaybackTemplate == normalized) return;
    _onlinePlaybackTemplate = normalized;
    await _prefs.setString(StorageKeys.onlinePlaybackTemplate, normalized);
    notifyListeners();
  }

  Future<void> revealOnlinePlaybackSetting() async {
    if (_onlinePlaybackSettingVisible) return;
    _onlinePlaybackSettingVisible = true;
    await _prefs.setBool(StorageKeys.onlinePlaybackSettingVisible, true);
    notifyListeners();
  }

  /// 保存 GitHub 代理前缀；在数据边界统一规范化，保证
  /// 「非空代理一定以 / 结尾」，使 buildGitHubUrl 可按 proxy + fullUrl 拼接。
  Future<void> setGithubProxy(String value) async {
    final normalized = normalizeGithubProxy(value.trim());
    _githubProxy = normalized;
    await _prefs.setString(StorageKeys.githubProxy, normalized);
    notifyListeners();
  }
}

// lib/core/providers/settings_provider.dart
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/utils/github_proxy.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider._(this._prefs);
  final SharedPreferences _prefs;
  bool _blurMovieImages = true;
  String _githubProxy = '';
  bool _onlinePlaybackEnabled = true;
  bool _onlinePlaybackSettingVisible = false;

  bool get blurMovieImages => _blurMovieImages;
  String get githubProxy => _githubProxy;

  bool get onlinePlaybackEnabled => _onlinePlaybackEnabled;
  bool get onlinePlaybackSettingVisible => _onlinePlaybackSettingVisible;

  static Future<SettingsProvider> create(SharedPreferences prefs) async {
    final p = SettingsProvider._(prefs);
    p._blurMovieImages = prefs.getBool(StorageKeys.blurMovieImages) ?? true;
    p._githubProxy = prefs.getString(StorageKeys.githubProxy) ?? '';
    p._onlinePlaybackEnabled =
        prefs.getBool(StorageKeys.onlinePlaybackEnabled) ?? true;
    p._onlinePlaybackSettingVisible =
        prefs.getBool(StorageKeys.onlinePlaybackSettingVisible) ?? false;
    return p;
  }

  Future<void> setBlurMovieImages(bool value) async {
    _blurMovieImages = value;
    await _prefs.setBool(StorageKeys.blurMovieImages, value);
    notifyListeners();
  }

  Future<void> setOnlinePlaybackEnabled(bool value) async {
    if (_onlinePlaybackEnabled == value) return;
    _onlinePlaybackEnabled = value;
    await _prefs.setBool(StorageKeys.onlinePlaybackEnabled, value);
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

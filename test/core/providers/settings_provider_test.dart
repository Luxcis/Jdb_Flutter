import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/providers/settings_provider.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('影片图片模糊默认开启', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.blurMovieImages, isTrue);
  });

  test('恢复已保存的影片图片模糊设置', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.blurMovieImages: false,
    });
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.blurMovieImages, isFalse);
  });

  test('切换影片图片模糊后持久化并通知监听者', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.setBlurMovieImages(false);

    expect(provider.blurMovieImages, isFalse);
    expect(prefs.getBool(StorageKeys.blurMovieImages), isFalse);
    expect(notifications, 1);
  });

  test('GitHub 代理默认关闭（空串）', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.githubProxy, '');
  });

  test('恢复已保存的 GitHub 代理', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.githubProxy: 'https://hub.luxcis.top/',
    });
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.githubProxy, 'https://hub.luxcis.top/');
  });

  test('切换 GitHub 代理后持久化并通知监听者', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.setGithubProxy('https://gh-proxy.com/');

    expect(provider.githubProxy, 'https://gh-proxy.com/');
    expect(prefs.getString(StorageKeys.githubProxy), 'https://gh-proxy.com/');
    expect(notifications, 1);
  });

  test('切换 GitHub 代理时在数据边界统一规范化（未以 / 结尾则补齐）', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    await provider.setGithubProxy('https://mirror.example.com/proxy');

    expect(provider.githubProxy, 'https://mirror.example.com/proxy/');
    expect(
      prefs.getString(StorageKeys.githubProxy),
      'https://mirror.example.com/proxy/',
    );
  });

  test('GitHub 代理首尾空格会被 trim，空串与纯空格均存为空（不使用代理）', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    await provider.setGithubProxy('  https://hub.luxcis.top/ ');
    expect(provider.githubProxy, 'https://hub.luxcis.top/');

    await provider.setGithubProxy('   ');
    expect(provider.githubProxy, '');
    expect(prefs.getString(StorageKeys.githubProxy), '');
  });

  test('在线播放地址默认未配置且设置项默认隐藏', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.onlinePlaybackTemplate, '');
    expect(provider.onlinePlaybackSettingVisible, isFalse);
  });

  test('恢复已保存的在线播放地址与设置项可见状态', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.onlinePlaybackTemplate: 'https://example.com/v/{number}',
      StorageKeys.onlinePlaybackSettingVisible: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.onlinePlaybackTemplate, 'https://example.com/v/{number}');
    expect(provider.onlinePlaybackSettingVisible, isTrue);
  });

  test('已保存的地址模板不合法时回退为未配置', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.onlinePlaybackTemplate: 'https://example.com/no-placeholder',
    });
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);

    expect(provider.onlinePlaybackTemplate, '');
  });

  test('保存在线播放地址后持久化并通知监听者，非法模板被忽略', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.setOnlinePlaybackTemplate(
      '  https://example.com/v/{number}  ',
    );
    expect(provider.onlinePlaybackTemplate, 'https://example.com/v/{number}');
    expect(
      prefs.getString(StorageKeys.onlinePlaybackTemplate),
      'https://example.com/v/{number}',
    );
    expect(notifications, 1);

    await provider.setOnlinePlaybackTemplate('https://example.com/x');
    expect(provider.onlinePlaybackTemplate, 'https://example.com/v/{number}');
    expect(notifications, 1);
  });

  test('保存空地址清除配置并持久化', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);
    await provider.setOnlinePlaybackTemplate('https://example.com/v/{number}');

    await provider.setOnlinePlaybackTemplate('   ');

    expect(provider.onlinePlaybackTemplate, '');
    expect(prefs.getString(StorageKeys.onlinePlaybackTemplate), '');
  });

  test('揭示在线播放设置后持久化，重复揭示不再通知', () async {
    final prefs = await SharedPreferences.getInstance();
    final provider = await SettingsProvider.create(prefs);
    var notifications = 0;
    provider.addListener(() => notifications++);

    await provider.revealOnlinePlaybackSetting();
    expect(provider.onlinePlaybackSettingVisible, isTrue);
    expect(prefs.getBool(StorageKeys.onlinePlaybackSettingVisible), isTrue);
    expect(notifications, 1);

    await provider.revealOnlinePlaybackSetting();
    expect(notifications, 1);
  });
}

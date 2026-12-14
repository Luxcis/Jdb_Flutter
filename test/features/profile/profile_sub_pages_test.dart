import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/constants/app_constants.dart';
import 'package:jade/core/models/startup.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/cache_service.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/providers/auth_provider.dart';
import 'package:jade/core/providers/settings_provider.dart';
import 'package:jade/core/providers/theme_provider.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/features/profile/screens/profile_sub_screens.dart';
import 'package:jade/features/profile/services/app_version_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';

class _FakeCacheService implements CacheService {
  _FakeCacheService({this.size = 0});

  int size;
  int clearAllCalls = 0;

  @override
  Future<int> getCacheSizeBytes() async => size;

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    size = 0;
  }
}

final class _FixedAppVersionService implements AppVersionService {
  const _FixedAppVersionService(this.version);

  final String version;

  @override
  Future<String> loadVersion() async => version;
}

final class _FailingAppVersionService implements AppVersionService {
  const _FailingAppVersionService();

  @override
  Future<String> loadVersion() => Future.error(StateError('unavailable'));
}

Future<
  ({
    AuthProvider auth,
    SharedPreferences prefs,
    InMemorySecureValueStore secure,
    void Function() dispose,
  })
>
_pumpSettings(
  WidgetTester tester, {
  required AppVersionService appVersionService,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = await SettingsProvider.create(prefs);
  final theme = await ThemeProvider.create();
  final domainManager = await DomainManager.load(prefs);
  final secure = InMemorySecureValueStore();
  final auth = await AuthProvider.create(prefs, secure: secure);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: domainManager),
        ChangeNotifierProvider.value(value: auth),
      ],
      child: MaterialApp(
        home: ProfileSettingsScreen(
          cacheService: _FakeCacheService(),
          appVersionService: appVersionService,
        ),
      ),
    ),
  );

  return (
    auth: auth,
    prefs: prefs,
    secure: secure,
    dispose: () {
      settings.dispose();
      theme.dispose();
      domainManager.dispose();
      auth.dispose();
    },
  );
}

void main() {
  testWidgets('我的收藏页展示六类收藏入口', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ProfileFavoritesScreen()));

    expect(find.text('收藏的演员'), findsOneWidget);
    expect(find.text('收藏的片商'), findsOneWidget);
    expect(find.text('收藏的系列'), findsOneWidget);
    expect(find.text('收藏的导演'), findsOneWidget);
    expect(find.text('收藏的番号'), findsOneWidget);
    expect(find.text('收藏的清单'), findsOneWidget);
  });

  testWidgets('设置页展示原设置项并切换持久化影片图片模糊', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    expect(find.text('外观模式'), findsOneWidget);
    expect(find.text('线路选择'), findsOneWidget);
    expect(find.text('清除缓存'), findsOneWidget);
    expect(find.text('影片图片模糊'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    expect(settings.blurMovieImages, isFalse);
    expect(prefs.getBool(StorageKeys.blurMovieImages), isFalse);
  });

  testWidgets('线路选择：点击弹出弹窗，选中域名后 subtitle 更新并提示', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final auth = await AuthProvider.create(
      prefs,
      secure: InMemorySecureValueStore(),
    );
    await ApiClient.create(
      prefs: prefs,
      tokenProvider: auth,
      onAuthError: () {},
    );
    final dm = ApiClient.instance.domainManager;
    await dm.applyStartup(
      BackupDomains(
        apiDomains: ['https://jdforrepam.com', 'https://backup1.com'],
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    expect(find.text('线路选择'), findsOneWidget);
    expect(find.text('自动'), findsOneWidget); // subtitle

    await tester.tap(find.text('线路选择'));
    await tester.pumpAndSettle();

    expect(find.text('自动（推荐）'), findsOneWidget);
    expect(find.text('backup1.com'), findsOneWidget);

    await tester.tap(find.text('backup1.com'));
    await tester.pumpAndSettle();

    expect(dm.lineMode, LineMode.manual);
    expect(dm.currentUrl, 'https://backup1.com');
    expect(find.text('backup1.com'), findsOneWidget); // subtitle 更新
    expect(find.text('已切换到 backup1.com'), findsOneWidget); // SnackBar
  });

  testWidgets('线路选择：切回自动恢复 subtitle 与主域名', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final auth = await AuthProvider.create(
      prefs,
      secure: InMemorySecureValueStore(),
    );
    await ApiClient.create(
      prefs: prefs,
      tokenProvider: auth,
      onAuthError: () {},
    );
    final dm = ApiClient.instance.domainManager;
    await dm.applyStartup(
      BackupDomains(
        apiDomains: ['https://jdforrepam.com', 'https://backup1.com'],
      ),
    );
    await dm.select('https://backup1.com');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    expect(find.text('backup1.com'), findsOneWidget); // subtitle 为手动域名

    await tester.tap(find.text('线路选择'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('自动（推荐）'));
    await tester.pumpAndSettle();

    expect(dm.isAutoMode, isTrue);
    expect(dm.currentUrl, 'https://jdforrepam.com');
    expect(find.text('自动'), findsOneWidget);
    expect(find.text('已切换到自动线路'), findsOneWidget);
  });

  testWidgets('线路选择：apiDomains 为空时仅显示兜底域名', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final auth = await AuthProvider.create(
      prefs,
      secure: InMemorySecureValueStore(),
    );
    await ApiClient.create(
      prefs: prefs,
      tokenProvider: auth,
      onAuthError: () {},
    );
    final dm = ApiClient.instance.domainManager;
    // 不调用 applyStartup：apiDomains 保持为空，仅兜底域名可用。

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    await tester.tap(find.text('线路选择'));
    await tester.pumpAndSettle();

    // 弹窗仅列出兜底域名一项
    expect(find.text('jdforrepam.com'), findsOneWidget);
    expect(find.text('backup1.com'), findsNothing);

    await tester.tap(find.text('jdforrepam.com'));
    await tester.pumpAndSettle();

    expect(dm.lineMode, LineMode.manual);
    expect(dm.currentUrl, AppConstants.fallbackBaseUrl);
    expect(find.text('jdforrepam.com'), findsOneWidget); // subtitle 更新
    expect(find.text('已切换到 jdforrepam.com'), findsOneWidget);
  });

  testWidgets('外观模式：弹出弹窗选择深色后 themeMode 更新并持久化', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    expect(find.text('外观模式'), findsOneWidget);
    expect(find.text('跟随系统'), findsOneWidget); // subtitle

    await tester.tap(find.text('外观模式'));
    await tester.pumpAndSettle();

    expect(find.text('浅色模式'), findsOneWidget);
    expect(find.text('深色模式'), findsOneWidget);

    await tester.tap(find.text('深色模式'));
    await tester.pumpAndSettle();

    expect(theme.themeMode, ThemeMode.dark);
    expect(prefs.getInt('theme-mode-index'), ThemeMode.dark.index);
    expect(find.text('深色模式'), findsOneWidget); // subtitle 更新
  });

  testWidgets('清除缓存：显示大小，确认后调用 clearAll 并归零提示', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    final cacheService = _FakeCacheService(size: (24 * 1024 + 512) * 1024);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: cacheService),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('清除缓存'), findsOneWidget);
    expect(find.text('24.5 MB'), findsOneWidget);

    await tester.tap(find.text('清除缓存'));
    await tester.pumpAndSettle();

    expect(find.text('清除图片缓存？'), findsOneWidget);

    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();

    expect(cacheService.clearAllCalls, 1);
    expect(find.text('0 B'), findsOneWidget);
    expect(find.text('缓存已清除'), findsOneWidget);
  });

  testWidgets('当前版本是 settings cells 最后一行且不显示构建号', (tester) async {
    final subject = await _pumpSettings(
      tester,
      appVersionService: const _FixedAppVersionService('0.7.1'),
    );
    addTearDown(subject.dispose);
    await tester.pumpAndSettle();

    expect(find.text('当前版本'), findsOneWidget);
    expect(find.text('0.7.1'), findsOneWidget);
    expect(find.textContaining('+701'), findsNothing);
    expect(
      tester.getTopLeft(find.text('当前版本')).dy,
      greaterThan(tester.getTopLeft(find.text('清除缓存')).dy),
    );
  });

  testWidgets('版本读取失败时副标题显示未知', (tester) async {
    final subject = await _pumpSettings(
      tester,
      appVersionService: const _FailingAppVersionService(),
    );
    addTearDown(subject.dispose);
    await tester.pumpAndSettle();

    expect(find.text('当前版本'), findsOneWidget);
    expect(find.text('未知'), findsOneWidget);
  });

  testWidgets('GitHub 代理：默认不使用代理，点击弹出弹窗选择后保存', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    expect(find.text('GitHub 代理'), findsOneWidget);
    expect(find.text('不使用代理'), findsOneWidget);

    await tester.tap(find.text('GitHub 代理'));
    await tester.pumpAndSettle();

    expect(find.text('https://hub.luxcis.top/'), findsOneWidget);
    expect(find.text('https://gh-proxy.com/'), findsOneWidget);
    expect(find.text('自定义…'), findsOneWidget);

    await tester.tap(find.text('https://hub.luxcis.top/'));
    await tester.pumpAndSettle();

    expect(settings.githubProxy, 'https://hub.luxcis.top/');
    expect(prefs.getString(StorageKeys.githubProxy), 'https://hub.luxcis.top/');
    // subtitle 更新为 host
    expect(find.text('hub.luxcis.top'), findsOneWidget);
  });

  testWidgets('GitHub 代理：自定义地址弹窗输入并规范化保存', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    await tester.tap(find.text('GitHub 代理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'https://mirror.example.com/proxy',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    // 自动补齐 / 结尾
    expect(settings.githubProxy, 'https://mirror.example.com/proxy/');
    expect(
      prefs.getString(StorageKeys.githubProxy),
      'https://mirror.example.com/proxy/',
    );
  });

  testWidgets('GitHub 代理：自定义地址为空时提示并保持弹窗', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );

    await tester.tap(find.text('GitHub 代理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();

    // 不输入直接点确定：应提示且保持弹窗
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('请输入代理地址'), findsOneWidget);
    expect(find.text('自定义 GitHub 代理'), findsOneWidget);
    // 未保存
    expect(settings.githubProxy, '');
    expect(prefs.getString(StorageKeys.githubProxy), isNull);
  });

  testWidgets('在线播放地址默认不可见，连点当前版本 5 次后显示并持久化', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    addTearDown(settings.dispose);
    addTearDown(theme.dispose);
    addTearDown(dm.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('online-playback-template')), findsNothing);
    expect(find.text('在线播放地址'), findsNothing);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('当前版本'));
      await tester.pump();
    }
    expect(find.byKey(const Key('online-playback-template')), findsNothing);

    await tester.tap(find.text('当前版本'));
    await tester.pumpAndSettle();

    expect(settings.onlinePlaybackSettingVisible, isTrue);
    expect(prefs.getBool(StorageKeys.onlinePlaybackSettingVisible), isTrue);
    expect(find.text('在线播放地址'), findsOneWidget);
    expect(find.text('未配置'), findsOneWidget);
    expect(find.text('已显示在线播放设置'), findsOneWidget);
  });

  testWidgets('在线播放地址输入并保存后持久化，重启后仍显示', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    addTearDown(first.dispose);
    addTearDown(theme.dispose);
    addTearDown(dm.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: first),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('当前版本'));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('online-playback-template')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('online-playback-template-input')),
      'https://example.com/v/{number}',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(first.onlinePlaybackTemplate, 'https://example.com/v/{number}');
    expect(
      prefs.getString(StorageKeys.onlinePlaybackTemplate),
      'https://example.com/v/{number}',
    );

    // 模拟重启：以同一份 prefs 创建新的 Provider 与页面。
    final restarted = await SettingsProvider.create(prefs);
    addTearDown(restarted.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: restarted),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(restarted.onlinePlaybackSettingVisible, isTrue);
    expect(restarted.onlinePlaybackTemplate, 'https://example.com/v/{number}');
    expect(find.text('在线播放地址'), findsOneWidget);
    expect(find.text('https://example.com/v/{number}'), findsOneWidget);
  });

  testWidgets('在线播放地址缺少占位符时提示错误且不保存', (tester) async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.onlinePlaybackSettingVisible: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsProvider.create(prefs);
    final theme = await ThemeProvider.create();
    final dm = await DomainManager.load(prefs);
    addTearDown(settings.dispose);
    addTearDown(theme.dispose);
    addTearDown(dm.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: dm),
        ],
        child: MaterialApp(
          home: ProfileSettingsScreen(cacheService: _FakeCacheService()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('online-playback-template')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('online-playback-template-input')),
      'https://example.com/no-placeholder',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('请输入含 {number} 的完整地址'), findsOneWidget);
    expect(find.text('在线播放地址'), findsWidgets);
    expect(settings.onlinePlaybackTemplate, '');
    expect(prefs.getString(StorageKeys.onlinePlaybackTemplate), isNull);
  });
}

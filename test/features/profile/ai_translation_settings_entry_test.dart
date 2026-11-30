import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/network/cache_service.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/providers/settings_provider.dart';
import 'package:jade/core/providers/theme_provider.dart';
import 'package:jade/features/profile/models/ai_translation_settings.dart';
import 'package:jade/features/profile/screens/ai_translation_settings_screen.dart';
import 'package:jade/features/profile/screens/profile_settings_screen.dart';
import 'package:jade/features/profile/services/ai_translation_settings_store.dart';
import 'package:jade/features/profile/services/app_version_service.dart';
import 'package:jade/router/routes.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _FakeStore implements AiTranslationSettingsStore {
  AiTranslationSettings settings = const AiTranslationSettings();

  @override
  Future<AiTranslationSettings> read() async => settings;

  @override
  Future<void> save(AiTranslationSettings value) async => settings = value;
}

final class _FakeCacheService implements CacheService {
  @override
  Future<int> getCacheSizeBytes() async => 0;

  @override
  Future<void> clearAll() async {}
}

final class _FixedAppVersionService implements AppVersionService {
  const _FixedAppVersionService(this.version);

  final String version;

  @override
  Future<String> loadVersion() async => version;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('A1/A3 入口位于 GitHub 代理与当前版本之间，进入二级页保存后状态变已配置', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    final settingsProvider = await SettingsProvider.create(prefs);
    final themeProvider = await ThemeProvider.create();
    final domainManager = await DomainManager.load(prefs);
    addTearDown(settingsProvider.dispose);
    addTearDown(themeProvider.dispose);
    addTearDown(domainManager.dispose);

    final store = _FakeStore();
    final router = GoRouter(
      initialLocation: AppRoutes.profileSettings,
      routes: [
        GoRoute(
          path: AppRoutes.profileSettings,
          builder: (_, _) => ProfileSettingsScreen(
            cacheService: _FakeCacheService(),
            appVersionService: const _FixedAppVersionService('0.7.1'),
            aiTranslationSettingsStore: store,
          ),
        ),
        GoRoute(
          path: AppRoutes.profileAiTranslation,
          builder: (_, _) => AiTranslationSettingsScreen(store: store),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settingsProvider),
          ChangeNotifierProvider.value(value: themeProvider),
          ChangeNotifierProvider.value(value: domainManager),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('未配置'), findsOneWidget);
    final githubY = tester.getTopLeft(find.text('GitHub 代理')).dy;
    final aiY = tester.getTopLeft(find.text('AI 翻译')).dy;
    final versionY = tester.getTopLeft(find.text('当前版本')).dy;
    expect(githubY, lessThan(aiY));
    expect(aiY, lessThan(versionY));

    await tester.tap(find.text('AI 翻译'));
    await tester.pumpAndSettle();

    expect(router.state.matchedLocation, AppRoutes.profileAiTranslation);
    expect(find.widgetWithText(AppBar, 'AI 翻译'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('ai-translation-endpoint')),
      'https://api.openai.com/v1',
    );
    await tester.enterText(
      find.byKey(const Key('ai-translation-api-key')),
      'k',
    );
    await tester.enterText(
      find.byKey(const Key('ai-translation-model')),
      'deepseek-chat',
    );
    await tester.tap(find.byKey(const Key('ai-translation-save')));
    await tester.pumpAndSettle();

    expect(router.state.matchedLocation, AppRoutes.profileSettings);
    expect(find.text('已配置'), findsOneWidget);
    expect(store.settings.isConfigured, isTrue);
  });
}

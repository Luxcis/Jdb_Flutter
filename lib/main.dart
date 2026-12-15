import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jade/app.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/backup_domains_decryptor.dart';
import 'package:jade/core/network/signature.dart';
import 'package:jade/core/network/startup_api_client.dart';
import 'package:jade/core/providers/auth_provider.dart';
import 'package:jade/core/providers/settings_provider.dart';
import 'package:jade/core/providers/startup_provider.dart';
import 'package:jade/core/providers/theme_provider.dart';
import 'package:jade/router/app_router.dart';
import 'package:jade/core/storage/login_credential_store.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';
import 'package:jade/core/providers/following_tags_provider.dart';
import 'package:jade/core/services/following_tags_service.dart';
import 'package:jade/core/services/following_tags_store.dart';
import 'package:jade/core/widgets/startup_failure_screen.dart';
import 'package:jade/features/search/index.dart';

export 'package:jade/app.dart' show MyApp;

Future<void> mainForTest({
  StartupApi? startupApi,
  StartupDomainsDecoder? decoder,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    await _buildEntry(
      startupApi: startupApi,
      decoder: decoder,
      authSecureStore: InMemorySecureValueStore(),
    ),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await _bootstrap();
}

/// 启动初始化：成功即运行主应用；失败停留在错误页而非永久白屏，
/// 重试时重新执行同一初始化流程。
Future<void> _bootstrap() async {
  late final Widget entry;
  try {
    entry = await _buildEntry();
  } catch (error, stackTrace) {
    debugPrint('启动初始化失败: $error\n$stackTrace');
    runApp(
      StartupFailureScreen(
        error: error,
        retryable: _isRetryableStartupError(error),
        onRetry: _bootstrap,
      ),
    );
    return;
  }
  runApp(entry);
}

/// 启动初始化错误分类：网络类错误可重试；本地数据/配置类错误重试同一流程
/// 通常不会成功，需要提示用户重启或清理应用数据。
bool _isRetryableStartupError(Object error) {
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => true,
      _ => false,
    };
  }
  return error is SocketException || error is TimeoutException;
}

Future<Widget> _buildEntry({
  StartupApi? startupApi,
  StartupDomainsDecoder? decoder,
  SecureValueStore? authSecureStore,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final themeProvider = await ThemeProvider.create();
  final authProvider = await AuthProvider.create(
    prefs,
    secure:
        authSecureStore ??
        FlutterSecureValueStore(const FlutterSecureStorage()),
  );
  final settingsProvider = await SettingsProvider.create(prefs);
  final followingStore = PrefsFollowingTagsStore(prefs);
  late final FollowingTagsProvider followingProvider;
  final secureStore =
      authSecureStore ?? FlutterSecureValueStore(const FlutterSecureStorage());
  final deviceCredentials = SecureDeviceCredentialRepository(secureStore);
  final apiV2Clock = ApiV2Clock();
  final apiClient = await ApiClient.create(
    prefs: prefs,
    tokenProvider: authProvider,
    credentialRepository: deviceCredentials,
    clock: apiV2Clock,
    onAuthError: () {
      unawaited(authProvider.logout());
      AppRouter.goLoginForAuthError();
      unawaited(followingProvider.clear());
    },
  );
  followingProvider = FollowingTagsProvider(
    store: followingStore,
    dataSource: switch (ApiClient.instanceOrNull) {
      final api? => FollowingTagsService(api),
      null => const UnavailableFollowingTagsDataSource(),
    },
  );
  unawaited(followingProvider.initialize());
  final startupProvider = StartupProvider.create(
    startupApi:
        startupApi ??
        StartupApiClient.create(
          credentialRepository: deviceCredentials,
          clock: apiV2Clock,
        ),
    apiClient: apiClient,
    domainManager: apiClient.domainManager,
    decoder: decoder ?? BackupDomainsDecryptor.decrypt,
  );

  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: themeProvider),
      ChangeNotifierProvider.value(value: authProvider),
      ChangeNotifierProvider.value(value: settingsProvider),
      ChangeNotifierProvider.value(value: startupProvider),
      ChangeNotifierProvider.value(value: apiClient.domainManager),
      ChangeNotifierProvider.value(value: followingProvider),
      ChangeNotifierProvider(create: (_) => SearchHistoryStore(prefs)),
    ],
    child: const MyApp(),
  );
}

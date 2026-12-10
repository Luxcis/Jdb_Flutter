// test/features/auth/login_captcha_test.dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jade/core/device/login_device_info_service.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/core/providers/auth_provider.dart';
import 'package:jade/core/storage/login_credential_store.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';
import 'package:jade/features/auth/models/captcha_challenge.dart';
import 'package:jade/features/auth/screens/login_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1x1 透明 GIF 的 base64，作为验证码接口的图片载荷。
const _captchaImageBase64 =
    'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';

Map<String, dynamic> _captchaResponse(String key) => {
  'success': 1,
  'data': captchaResponseWithKey(key),
};

/// 验证码接口 `data` 部分。
Map<String, dynamic> captchaResponseWithKey(String key) => {
  'captcha_type': 'image',
  'captcha_key': key,
  'image': _captchaImageBase64,
  'expires_in': 300,
};

const _successLoginResponse = <String, dynamic>{
  'success': 1,
  'data': {
    'token': 'jwt-token',
    'user': {'id': 1, 'username': 'test'},
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CaptchaChallenge.fromJson', () {
    test('解析标准响应并解码 base64 图片', () {
      final challenge = CaptchaChallenge.fromJson(captchaResponseWithKey('k'));

      expect(challenge, isNotNull);
      expect(challenge!.key, 'k');
      expect(challenge.type, 'image');
      expect(challenge.expiresIn, 300);
      expect(challenge.imageBytes, isNotEmpty);
      // GIF 文件头。
      expect(challenge.imageBytes.take(3).toList(), [0x47, 0x49, 0x46]);
    });

    test('容忍 data URI 前缀', () {
      final challenge = CaptchaChallenge.fromJson({
        'captcha_key': 'k',
        'image': 'data:image/gif;base64,$_captchaImageBase64',
      });

      expect(challenge, isNotNull);
      expect(challenge!.imageBytes, isNotEmpty);
    });

    test('缺少 key 或 image 时返回 null', () {
      expect(CaptchaChallenge.fromJson({'image': _captchaImageBase64}), isNull);
      expect(CaptchaChallenge.fromJson({'captcha_key': 'k'}), isNull);
      expect(
        CaptchaChallenge.fromJson({
          'captcha_key': 'k',
          'image': 'not-base64!!',
        }),
        isNull,
      );
    });
  });

  testWidgets('进入登录页自动获取验证码并展示图片与输入框', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
    );
    await _pumpUntilCaptchaLoaded(tester);

    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(1),
    );
    expect(find.text('验证码'), findsOneWidget);
    expect(find.byKey(const Key('login-captcha-image')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('login-captcha-image')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
  });

  testWidgets('验证码接口失败时展示可点击重试占位，点击后重新获取', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [
        {'success': 0, 'message': '服务繁忙'},
      ],
    );
    await _pumpUntilCaptchaLoaded(tester);

    expect(find.text('获取失败\n点击重试'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('login-captcha-image')),
        matching: find.byType(Image),
      ),
      findsNothing,
    );

    subject.adapter.enqueue(
      Endpoints.authCaptcha,
      _captchaResponse('key-retry'),
    );
    await tester.tap(find.byKey(const Key('login-captcha-image')));
    await _pumpUntilCaptchaLoaded(tester);

    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(2),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('login-captcha-image')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
  });

  testWidgets('点击验证码图片刷新并使用新的 captcha_key 提交', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1'), _captchaResponse('key-2')],
    );
    await _pumpUntilCaptchaLoaded(tester);

    await tester.tap(find.byKey(const Key('login-captcha-image')));
    await _pumpUntilCaptchaLoaded(tester);
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(2),
    );

    await _fillAndSubmit(tester, captcha: '  zz99  ');
    expect(_captchaFields(subject.adapter), {
      'captcha_key': 'key-2',
      'captcha': 'zz99',
    });
  });

  testWidgets('验证码为空时提示且不发起登录请求', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
    );
    await _pumpUntilCaptchaLoaded(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'user@example.invalid');
    await tester.enterText(fields.at(1), 'password');
    await tester.tap(find.widgetWithText(ElevatedButton, '登录'));
    await tester.pumpAndSettle();

    expect(find.text('请输入验证码'), findsOneWidget);
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.sessions),
      isEmpty,
    );
  });

  testWidgets('验证码未获取成功时提示并阻止提交', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [
        {'success': 0, 'message': '服务繁忙'},
      ],
    );
    await _pumpUntilCaptchaLoaded(tester);

    await _fillAndSubmit(tester, captcha: 'ab12');

    expect(find.text('验证码尚未加载成功，请点击图片重试'), findsOneWidget);
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.sessions),
      isEmpty,
    );
  });

  testWidgets('InvalidCaptcha 时展示服务端提示、清空输入并自动换图', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
      loginResponse: {
        'success': 0,
        'action': 'InvalidCaptcha',
        'message': '验证码错误，请重新输入',
      },
    );
    await _pumpUntilCaptchaLoaded(tester);

    // 错误后的换图请求。
    subject.adapter.enqueue(
      Endpoints.authCaptcha,
      _captchaResponse('key-refreshed'),
    );
    await _fillAndSubmit(tester, captcha: 'wrong');
    await _pumpUntilCaptchaLoaded(tester);

    expect(find.text('验证码错误，请重新输入'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).controller!.text,
      isEmpty,
    );
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(2),
    );
    expect(subject.auth.isLogged, isFalse);

    // 再次提交使用换图后的 key。
    await _fillAndSubmit(tester, captcha: 'right');
    expect(_captchaFields(subject.adapter), {
      'captcha_key': 'key-refreshed',
      'captcha': 'right',
    });
  });

  testWidgets('InvalidCaptcha 缺少服务端 message 时使用缺省文案', (tester) async {
    await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
      loginResponse: {'success': 0, 'action': 'InvalidCaptcha'},
    );
    await _pumpUntilCaptchaLoaded(tester);

    await _fillAndSubmit(tester, captcha: 'wrong');

    expect(find.text('验证码错误，请重新输入'), findsOneWidget);
  });

  testWidgets('非验证码业务错误同样作废验证码并清空输入', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
      loginResponse: {
        'success': 0,
        'action': 'InvalidSignature',
        'message': '無效的簽名',
      },
    );
    await _pumpUntilCaptchaLoaded(tester);
    subject.adapter.enqueue(Endpoints.authCaptcha, _captchaResponse('key-2'));

    await _fillAndSubmit(tester, captcha: 'ab12');

    expect(find.text('無效的簽名'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).controller!.text,
      isEmpty,
    );
    // 业务错误同样作废验证码：会触发一次换图请求。
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(2),
    );
  });

  testWidgets('网络错误保留当前验证码图片，不触发换图', (tester) async {
    final subject = await _pumpLogin(
      tester,
      captchaResponses: [_captchaResponse('key-1')],
    );
    await _pumpUntilCaptchaLoaded(tester);
    subject.adapter.throwFirst(
      Endpoints.sessions,
      DioException.connectionError(
        requestOptions: RequestOptions(path: Endpoints.sessions),
        reason: 'offline',
      ),
    );

    await _fillAndSubmit(tester, captcha: 'ab12');

    expect(find.text('网络连接失败，请检查网络'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).controller!.text,
      'ab12',
    );
    expect(
      subject.adapter.requests.where((r) => r.path == Endpoints.authCaptcha),
      hasLength(1),
    );
  });
}

Future<({AuthProvider auth, FakeAdapter adapter, GoRouter router})> _pumpLogin(
  WidgetTester tester, {
  List<Map<String, dynamic>> captchaResponses = const [],
  Map<String, dynamic> loginResponse = _successLoginResponse,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final auth = await AuthProvider.create(
    prefs,
    secure: InMemorySecureValueStore(),
  );
  final api = await ApiClient.create(
    prefs: prefs,
    tokenProvider: auth,
    onAuthError: () {},
  );
  final adapter = FakeAdapter();
  if (captchaResponses.isNotEmpty) {
    adapter.enqueueSequence(Endpoints.authCaptcha, captchaResponses);
  }
  adapter.enqueue(Endpoints.sessions, loginResponse);
  api.setAdapterForTest(adapter);

  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          deviceParametersProvider: _FakeDeviceParametersProvider(),
          credentialStore: _MemoryCredentialStore(),
        ),
      ),
      GoRoute(path: '/home', builder: (context, state) => const SizedBox()),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();

  return (auth: auth, adapter: adapter, router: router);
}

/// 验证码请求异步完成后再稳定一帧（图片解码不参与挂起判定）。
Future<void> _pumpUntilCaptchaLoaded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  required String captcha,
}) async {
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'user@example.invalid');
  await tester.enterText(fields.at(1), 'password');
  await tester.enterText(fields.at(2), captcha);
  await tester.tap(find.widgetWithText(ElevatedButton, '登录'));
  await tester.pumpAndSettle();
}

Map<String, String> _captchaFields(FakeAdapter adapter) {
  final login = adapter.requests.lastWhere((r) => r.path == Endpoints.sessions);
  final form = login.data as FormData;
  return {
    for (final entry in form.fields)
      if (entry.key == 'captcha_key' || entry.key == 'captcha')
        entry.key: entry.value,
  };
}

final class _FakeDeviceParametersProvider
    implements LoginDeviceParametersProvider {
  @override
  Future<LoginDeviceParameters> load() async => const LoginDeviceParameters(
    deviceUuid: 'device-uuid',
    deviceName: 'Google',
    deviceModel: 'Pixel 9/tokay',
    systemVersion: '15',
  );
}

final class _MemoryCredentialStore implements LoginCredentialStore {
  SavedLoginCredentials credentials = const SavedLoginCredentials();

  @override
  Future<SavedLoginCredentials> read() async => credentials;

  @override
  Future<void> save({
    required String username,
    required String password,
  }) async {
    credentials = SavedLoginCredentials(username: username, password: password);
  }

  @override
  Future<void> clearPassword() async {
    credentials = SavedLoginCredentials(username: credentials.username);
  }
}

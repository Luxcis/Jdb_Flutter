import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';
import 'package:jade/features/profile/screens/ai_translation_settings_screen.dart';
import 'package:jade/core/ai_translation/ai_translation_connection_tester.dart';
import 'package:jade/core/ai_translation/ai_translation_settings_store.dart';

final class _FakeStore implements AiTranslationSettingsStore {
  _FakeStore([this.settings = const AiTranslationSettings()]);

  AiTranslationSettings settings;
  int saveCalls = 0;
  bool failSave = false;

  @override
  Future<AiTranslationSettings> read() async => settings;

  @override
  Future<void> save(AiTranslationSettings value) async {
    saveCalls++;
    if (failSave) throw StateError('save failed');
    // 与真实 store 的落盘约定保持一致：接口规范化，密钥与模型 trim。
    settings = AiTranslationSettings(
      protocol: value.protocol,
      endpoint: normalizeAiTranslationEndpoint(value.endpoint),
      apiKey: value.apiKey.trim(),
      model: value.model.trim(),
      prompt: value.prompt,
      timeoutSeconds: value.timeoutSeconds,
    );
  }
}

typedef _TesterCall = ({
  AiRequestProtocol protocol,
  String endpoint,
  String apiKey,
  String model,
  Duration? timeout,
});

final class _FakeTester implements AiTranslationConnectionTester {
  final calls = <_TesterCall>[];
  AiTranslationTestResult result = const AiTranslationTestResult.success(
    '连接成功',
  );

  @override
  Future<AiTranslationTestResult> test({
    required AiRequestProtocol protocol,
    required String endpoint,
    required String apiKey,
    required String model,
    Duration? timeout,
  }) async {
    calls.add((
      protocol: protocol,
      endpoint: endpoint,
      apiKey: apiKey,
      model: model,
      timeout: timeout,
    ));
    return result;
  }
}

const _endpointKey = Key('ai-translation-endpoint');
const _apiKeyKey = Key('ai-translation-api-key');
const _modelKey = Key('ai-translation-model');
const _timeoutKey = Key('ai-translation-timeout');
const _promptKey = Key('ai-translation-prompt');
const _protocolKey = Key('ai-translation-protocol');
const _testKey = Key('ai-translation-test');
const _saveKey = Key('ai-translation-save');

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _open(
  WidgetTester tester,
  AiTranslationSettingsScreen screen,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => screen)),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}

TextField _field(WidgetTester tester, Key key) =>
    tester.widget<TextField>(find.byKey(key));

Future<void> _fillRequired(WidgetTester tester) async {
  await tester.enterText(find.byKey(_endpointKey), 'https://api.openai.com/v1');
  await tester.enterText(find.byKey(_apiKeyKey), 'k');
  await tester.enterText(find.byKey(_modelKey), 'm');
}

void main() {
  testWidgets('A2 展示六项输入、默认协议/提示词/超时，密钥可显隐', (tester) async {
    _useTallView(tester);
    await _open(tester, AiTranslationSettingsScreen(store: _FakeStore()));

    expect(find.byKey(_protocolKey), findsOneWidget);
    expect(find.text('OpenAI 兼容'), findsOneWidget);
    expect(find.byKey(_endpointKey), findsOneWidget);
    expect(find.byKey(_apiKeyKey), findsOneWidget);
    expect(find.byKey(_modelKey), findsOneWidget);
    expect(find.byKey(_timeoutKey), findsOneWidget);
    expect(find.byKey(_promptKey), findsOneWidget);
    expect(
      _field(tester, _promptKey).controller!.text,
      defaultAiTranslationPrompt,
    );
    expect(_field(tester, _timeoutKey).controller!.text, '30');

    expect(_field(tester, _apiKeyKey).obscureText, isTrue);
    await tester.tap(find.byTooltip('显示密钥'));
    await tester.pump();
    expect(_field(tester, _apiKeyKey).obscureText, isFalse);
    await tester.tap(find.byTooltip('隐藏密钥'));
    await tester.pump();
    expect(_field(tester, _apiKeyKey).obscureText, isTrue);
  });

  testWidgets('A10 协议切换联动接口提示、保存后重进保留协议', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    expect(find.text('测试连接时自动拼接 /chat/completions'), findsOneWidget);

    await tester.tap(find.byKey(_protocolKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anthropic').last);
    await tester.pumpAndSettle();
    expect(find.text('测试连接时自动拼接 /v1/messages'), findsOneWidget);

    await tester.tap(find.byKey(_protocolKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gemini').last);
    await tester.pumpAndSettle();
    expect(
      find.text('测试连接时自动拼接 /v1beta/models/{模型}:generateContent'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(_endpointKey),
      'https://generativelanguage.googleapis.com',
    );
    await tester.enterText(find.byKey(_apiKeyKey), 'k');
    await tester.enterText(find.byKey(_modelKey), 'gemini-1.5-flash');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.settings.protocol, AiRequestProtocol.gemini);

    await _open(tester, AiTranslationSettingsScreen(store: store));
    expect(find.text('Gemini'), findsOneWidget);
  });

  testWidgets('A4 非法接口拒绝保存并提示，合法地址规范化落盘', (tester) async {
    _useTallView(tester);
    final store = _FakeStore(
      const AiTranslationSettings(
        protocol: AiRequestProtocol.anthropic,
        endpoint: 'https://api.anthropic.com',
        apiKey: 'k',
        model: 'm',
        prompt: 'p',
      ),
    );
    await _open(tester, AiTranslationSettingsScreen(store: store));

    await tester.enterText(find.byKey(_endpointKey), 'ftp://x');
    await tester.tap(find.byKey(_saveKey));
    await tester.pump();

    expect(find.text('请输入合法的 http/https 地址'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(store.settings.endpoint, 'https://api.anthropic.com');

    await tester.enterText(
      find.byKey(_endpointKey),
      ' https://api.openai.com/v1/ ',
    );
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.settings.endpoint, 'https://api.openai.com/v1');
  });

  testWidgets('A5 允许留空保存，空提示词不被默认文案覆盖', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    await tester.enterText(find.byKey(_promptKey), '');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.settings.prompt, isEmpty);

    await _open(tester, AiTranslationSettingsScreen(store: store));
    expect(_field(tester, _promptKey).controller!.text, isEmpty);
    expect(find.text(defaultAiTranslationPrompt), findsNothing);
  });

  testWidgets('A6 缺项时测试连接禁用并提示，补全后可用', (tester) async {
    _useTallView(tester);
    await _open(
      tester,
      AiTranslationSettingsScreen(
        store: _FakeStore(),
        connectionTester: _FakeTester(),
      ),
    );

    expect(
      tester.widget<OutlinedButton>(find.byKey(_testKey)).onPressed,
      isNull,
    );
    expect(find.text('需填写接口、密钥与模型'), findsOneWidget);

    await _fillRequired(tester);
    await tester.pump();

    expect(
      tester.widget<OutlinedButton>(find.byKey(_testKey)).onPressed,
      isNotNull,
    );
    expect(find.text('需填写接口、密钥与模型'), findsNothing);
  });

  testWidgets('A7 使用当前输入发起测试并内联展示结果', (tester) async {
    _useTallView(tester);
    final fakeTester = _FakeTester();
    await _open(
      tester,
      AiTranslationSettingsScreen(
        store: _FakeStore(),
        connectionTester: fakeTester,
      ),
    );

    await tester.enterText(
      find.byKey(_endpointKey),
      'https://api.openai.com/v1',
    );
    await tester.enterText(find.byKey(_apiKeyKey), 'k');
    await tester.enterText(find.byKey(_modelKey), 'm');
    await tester.pump();
    await tester.tap(find.byKey(_testKey));
    await tester.pumpAndSettle();

    expect(fakeTester.calls.single, (
      protocol: AiRequestProtocol.openAiCompatible,
      endpoint: 'https://api.openai.com/v1',
      apiKey: 'k',
      model: 'm',
      timeout: const Duration(seconds: 30),
    ));
    expect(find.byKey(const Key('ai-translation-test-result')), findsOneWidget);
    expect(find.text('连接成功'), findsOneWidget);
  });

  testWidgets('A8 失败原因内联展示', (tester) async {
    _useTallView(tester);
    final fakeTester = _FakeTester()
      ..result = const AiTranslationTestResult.failure(
        AiTranslationTestStatus.httpError,
        '接口返回 HTTP 401',
      );
    await _open(
      tester,
      AiTranslationSettingsScreen(
        store: _FakeStore(),
        connectionTester: fakeTester,
      ),
    );

    await _fillRequired(tester);
    await tester.pump();
    await tester.tap(find.byKey(_testKey));
    await tester.pumpAndSettle();

    expect(find.text('接口返回 HTTP 401'), findsOneWidget);
  });

  testWidgets('A9 未保存修改返回确认：取消保留，放弃丢弃且不写盘', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    await tester.enterText(find.byKey(_modelKey), 'changed');
    await tester.pump();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(_modelKey), findsOneWidget);
    expect(_field(tester, _modelKey).controller!.text, 'changed');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();

    expect(find.text('打开'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(store.settings.model, isEmpty);
  });

  testWidgets('A3 保存成功提示「已保存」并返回设置页', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    await _fillRequired(tester);
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(find.text('已保存'), findsOneWidget);
    expect(find.text('打开'), findsOneWidget);
    expect(store.settings.isConfigured, isTrue);
  });

  testWidgets('A3 保存失败停留并提示重试', (tester) async {
    _useTallView(tester);
    final store = _FakeStore()..failSave = true;
    await _open(tester, AiTranslationSettingsScreen(store: store));

    await _fillRequired(tester);
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(find.byKey(_saveKey), findsOneWidget);
    expect(store.settings.isConfigured, isFalse);
  });

  testWidgets('A11 超时默认 30 秒，修改后保存并回显', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    expect(_field(tester, _timeoutKey).controller!.text, '30');

    await tester.enterText(find.byKey(_timeoutKey), '60');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.settings.timeoutSeconds, 60);

    await _open(tester, AiTranslationSettingsScreen(store: store));
    expect(_field(tester, _timeoutKey).controller!.text, '60');
  });

  testWidgets('A12 超时为空或越界拒绝保存并内联提示', (tester) async {
    _useTallView(tester);
    final store = _FakeStore();
    await _open(tester, AiTranslationSettingsScreen(store: store));

    for (final invalid in ['', '0', '301']) {
      await tester.enterText(find.byKey(_timeoutKey), invalid);
      await tester.tap(find.byKey(_saveKey));
      await tester.pump();

      expect(
        find.text('请输入 1-300 的整数秒'),
        findsOneWidget,
        reason: '输入：$invalid',
      );
      expect(store.saveCalls, 0, reason: '输入：$invalid');
    }
  });

  testWidgets('A13 测试连接使用当前输入的超时', (tester) async {
    _useTallView(tester);
    final fakeTester = _FakeTester();
    await _open(
      tester,
      AiTranslationSettingsScreen(
        store: _FakeStore(),
        connectionTester: fakeTester,
      ),
    );

    await _fillRequired(tester);
    await tester.enterText(find.byKey(_timeoutKey), '90');
    await tester.pump();
    await tester.tap(find.byKey(_testKey));
    await tester.pumpAndSettle();

    expect(fakeTester.calls.single.timeout, const Duration(seconds: 90));
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jade/core/ai_translation/ai_translation_service.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';
import 'package:jade/features/movie_detail/widgets/movie_detail_title_bar.dart';
import 'package:jade/router/routes.dart';

const _title = 'SSIS-123 原始日文标题';
const _translated = 'SSIS-123 中文标题';
const _buttonKey = Key('movie-detail-title-translate-button');
const _titleBarKey = Key('movie-detail-title-bar');

http.Response _jsonResponse(Object body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );
}

Future<AiTranslationSettings> _configuredSettings() async {
  return const AiTranslationSettings(
    endpoint: 'https://api.openai.com/v1',
    apiKey: 'k',
    model: 'm',
    prompt: 'P',
  );
}

Future<AiTranslationSettings> _unconfiguredSettings() async {
  return const AiTranslationSettings();
}

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _buildHarness({
  String title = _title,
  AiTranslationService? service,
  Future<AiTranslationSettings> Function()? settingsLoader,
}) {
  return MaterialApp(
    home: Scaffold(
      body: CustomScrollView(
        slivers: [
          MovieDetailTitleBar(
            title: title,
            translationService: service,
            settingsLoader: settingsLoader,
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 2000)),
        ],
      ),
    ),
  );
}

GoRouter _buildRouter({
  required AiTranslationService service,
  required Future<AiTranslationSettings> Function() settingsLoader,
}) {
  Widget detail() => Scaffold(
    body: CustomScrollView(
      slivers: [
        MovieDetailTitleBar(
          title: _title,
          translationService: service,
          settingsLoader: settingsLoader,
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    ),
  );
  return GoRouter(
    initialLocation: '/movie/m1',
    routes: [
      GoRoute(path: '/movie/m1', builder: (_, _) => detail()),
      GoRoute(
        path: AppRoutes.profileAiTranslation,
        builder: (_, _) => const Scaffold(body: Text('AI 翻译设置页')),
      ),
    ],
  );
}

ScrollableState _scrollable(WidgetTester tester) {
  return tester.state<ScrollableState>(find.byType(Scrollable).first);
}

void main() {
  testWidgets('A1 展开态显示翻译按钮，收起后隐藏', (tester) async {
    _usePhoneSize(tester);
    await tester.pumpWidget(_buildHarness(settingsLoader: _configuredSettings));

    expect(find.byKey(_titleBarKey), findsOneWidget);
    expect(find.byKey(_buttonKey), findsOneWidget);

    final position = _scrollable(tester).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();

    expect(find.byKey(_buttonKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A1 标题为空时不显示翻译按钮', (tester) async {
    _usePhoneSize(tester);
    await tester.pumpWidget(
      _buildHarness(title: '', settingsLoader: _configuredSettings),
    );

    expect(find.byKey(_buttonKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A3 成功后替换标题，切换原文/译文不重复请求', (tester) async {
    _usePhoneSize(tester);
    var calls = 0;
    String? sentBody;
    final response = Completer<http.Response>();
    final service = AiTranslationService(
      client: MockClient((request) {
        calls++;
        sentBody = request.body;
        return response.future;
      }),
    );
    await tester.pumpWidget(
      _buildHarness(service: service, settingsLoader: _configuredSettings),
    );

    await tester.tap(find.byKey(_buttonKey));
    await tester.pump();
    await tester.pump();

    // 请求中：加载态可见，标题保持原文。
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(_title), findsOneWidget);

    response.complete(
      _jsonResponse({
        'choices': [
          {
            'message': {'content': _translated},
          },
        ],
      }),
    );
    await tester.pump();
    await tester.pump();

    expect(calls, 1);
    expect((jsonDecode(sentBody!) as Map<String, dynamic>)['messages'], [
      {
        'role': 'user',
        'content': 'P\n\n<translate_input>$_title</translate_input>',
      },
    ]);
    expect(find.text(_translated), findsOneWidget);
    expect(find.text(_title), findsNothing);
    expect(find.byTooltip('显示原文'), findsOneWidget);

    await tester.tap(find.byKey(_buttonKey));
    await tester.pump();
    expect(find.text(_title), findsOneWidget);
    expect(find.text(_translated), findsNothing);
    expect(find.byTooltip('翻译标题'), findsOneWidget);

    await tester.tap(find.byKey(_buttonKey));
    await tester.pump();
    expect(find.text(_translated), findsOneWidget);
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A3 配置读取期间重复点击不会发起两次请求', (tester) async {
    _usePhoneSize(tester);
    final settingsReady = Completer<AiTranslationSettings>();
    var loaderCalls = 0;
    var requestCalls = 0;
    final service = AiTranslationService(
      client: MockClient((_) async {
        requestCalls++;
        return _jsonResponse({
          'choices': [
            {
              'message': {'content': _translated},
            },
          ],
        });
      }),
    );
    await tester.pumpWidget(
      _buildHarness(
        service: service,
        settingsLoader: () {
          loaderCalls++;
          return settingsReady.future;
        },
      ),
    );

    await tester.tap(find.byKey(_buttonKey));
    await tester.pump();
    // 配置读取阶段按钮已进入加载态，第二次点击不会触发新流程。
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(_buttonKey));
    await tester.pump();

    settingsReady.complete(
      const AiTranslationSettings(
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'k',
        model: 'm',
        prompt: 'P',
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(loaderCalls, 1);
    expect(requestCalls, 1);
    expect(find.text(_translated), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A4 未配置时提示并可跳转 AI 翻译设置页且不发起请求', (tester) async {
    _usePhoneSize(tester);
    var calls = 0;
    final service = AiTranslationService(
      client: MockClient((_) async {
        calls++;
        return _jsonResponse({});
      }),
    );
    final router = _buildRouter(
      service: service,
      settingsLoader: _unconfiguredSettings,
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_buttonKey));
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(find.text('请先在设置中配置 AI 翻译'), findsOneWidget);
    expect(find.text('去配置'), findsOneWidget);

    await tester.tap(find.text('去配置'));
    await tester.pumpAndSettle();

    expect(find.text('AI 翻译设置页'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A5 失败时提示原因，标题保持原文', (tester) async {
    _usePhoneSize(tester);
    final service = AiTranslationService(
      client: MockClient(
        (_) async => _jsonResponse({
          'error': {'message': 'bad key'},
        }, 401),
      ),
    );
    await tester.pumpWidget(
      _buildHarness(
        service: service,
        settingsLoader: () async => const AiTranslationSettings(
          endpoint: 'https://api.openai.com/v1',
          apiKey: 'sk-secret',
          model: 'm',
        ),
      ),
    );

    await tester.tap(find.byKey(_buttonKey));
    await tester.pumpAndSettle();

    expect(find.text('接口返回 HTTP 401：bad key'), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    // 失败后按钮恢复为「翻译标题」，可再次点击。
    expect(find.byTooltip('翻译标题'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jade/features/profile/models/ai_translation_settings.dart';
import 'package:jade/features/profile/services/ai_translation_connection_tester.dart';

/// 以 UTF-8 字节构造 JSON 响应（不携带 charset，覆盖服务端常见行为）。
http.Response _jsonResponse(Object body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );
}

AiTranslationConnectionTester _tester(
  Future<http.Response> Function(http.Request request) respond, {
  Duration timeout = const Duration(seconds: 15),
}) {
  return AiTranslationConnectionTester(
    client: MockClient(respond),
    timeout: timeout,
  );
}

void main() {
  group('OpenAI 兼容', () {
    test('请求地址、鉴权头与请求体符合规范，成功展示回复摘要', () async {
      http.Request? captured;
      final tester = _tester((request) async {
        captured = request;
        return _jsonResponse({
          'choices': [
            {
              'message': {'content': '你好   世界'},
            },
          ],
        });
      });

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'gpt-4o-mini',
      );

      expect(result.isSuccess, isTrue);
      expect(result.message, '连接成功：你好 世界');
      expect(
        captured!.url.toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(captured!.method, 'POST');
      expect(captured!.headers['Authorization'], 'Bearer sk-test');
      expect(captured!.headers['Content-Type'], 'application/json');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['model'], 'gpt-4o-mini');
      expect((body['messages'] as List).single, {
        'role': 'user',
        'content': 'ping',
      });
    });

    test('空回复文本展示「连接成功」，长摘要截断至 50 字符', () async {
      final emptyTester = _tester(
        (_) async => _jsonResponse({
          'choices': [
            {
              'message': {'content': '   '},
            },
          ],
        }),
      );
      final empty = await emptyTester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'm',
      );
      expect(empty.message, '连接成功');

      final longText = 'a' * 80;
      final longTester = _tester(
        (_) async => _jsonResponse({
          'choices': [
            {
              'message': {'content': longText},
            },
          ],
        }),
      );
      final long = await longTester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'm',
      );
      expect(long.message, startsWith('连接成功：${'a' * 50}…'));
    });
  });

  group('Anthropic', () {
    test('请求地址、x-api-key/版本头与请求体符合规范', () async {
      http.Request? captured;
      final tester = _tester((request) async {
        captured = request;
        return _jsonResponse({
          'content': [
            {'text': 'hi there'},
          ],
        });
      });

      final result = await tester.test(
        protocol: AiRequestProtocol.anthropic,
        endpoint: 'https://api.anthropic.com',
        apiKey: 'sk-ant',
        model: 'claude-3-5-sonnet',
      );

      expect(result.isSuccess, isTrue);
      expect(result.message, '连接成功：hi there');
      expect(captured!.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(captured!.headers['x-api-key'], 'sk-ant');
      expect(captured!.headers['anthropic-version'], '2023-06-01');
      expect(captured!.headers['Content-Type'], 'application/json');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['model'], 'claude-3-5-sonnet');
      expect(body['max_tokens'], 16);
      expect((body['messages'] as List).single, {
        'role': 'user',
        'content': 'ping',
      });
    });
  });

  group('Gemini', () {
    test('请求地址含模型段、密钥走请求头且请求体为 contents', () async {
      http.Request? captured;
      final tester = _tester((request) async {
        captured = request;
        return _jsonResponse({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'ok'},
                ],
              },
            },
          ],
        });
      });

      final result = await tester.test(
        protocol: AiRequestProtocol.gemini,
        endpoint: 'https://generativelanguage.googleapis.com',
        apiKey: 'sk-google',
        model: 'gemini-1.5-flash',
      );

      expect(result.isSuccess, isTrue);
      expect(result.message, '连接成功：ok');
      expect(
        captured!.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-1.5-flash:generateContent',
      );
      expect(captured!.url.query, isEmpty);
      expect(captured!.headers['x-goog-api-key'], 'sk-google');
      expect(captured!.headers['Content-Type'], 'application/json');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      final contents = body['contents'] as List;
      final parts = (contents.single as Map<String, dynamic>)['parts'] as List;
      expect((parts.single as Map<String, dynamic>)['text'], 'ping');
    });
  });

  group('失败分类与脱敏', () {
    test('HTTP 非 2xx 展示状态码并附加 error.message', () async {
      final tester = _tester(
        (_) async => _jsonResponse({
          'error': {'message': 'invalid api key'},
        }, 401),
      );

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'm',
      );

      expect(result.status, AiTranslationTestStatus.httpError);
      expect(result.message, '接口返回 HTTP 401：invalid api key');
    });

    test('error.message 截断至 100 字符', () async {
      final tester = _tester(
        (_) async => _jsonResponse({
          'error': {'message': 'x' * 150},
        }, 500),
      );

      final result = await tester.test(
        protocol: AiRequestProtocol.anthropic,
        endpoint: 'https://api.anthropic.com',
        apiKey: 'sk-test',
        model: 'm',
      );

      expect(result.message, '接口返回 HTTP 500：${'x' * 100}…');
    });

    test('网络不可达展示统一文案', () async {
      final tester = _tester(
        (_) async => throw http.ClientException('connection refused'),
      );

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'm',
      );

      expect(result.status, AiTranslationTestStatus.networkError);
      expect(result.message, '无法连接接口，请检查地址与网络');
    });

    test('15 秒默认超时展示「测试超时（15 秒）」', () async {
      final tester = _tester((_) async => throw TimeoutException('timeout'));

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'm',
      );

      expect(result.status, AiTranslationTestStatus.timeout);
      expect(result.message, '测试超时（15 秒）');
    });

    test('响应格式不符展示协议中立文案', () async {
      final cases = <AiRequestProtocol, Object>{
        AiRequestProtocol.openAiCompatible: {'choices': <Object>[]},
        AiRequestProtocol.anthropic: {'content': <Object>[]},
        AiRequestProtocol.gemini: {'candidates': <Object>[]},
      };
      for (final entry in cases.entries) {
        final tester = _tester((_) async => _jsonResponse(entry.value));
        final result = await tester.test(
          protocol: entry.key,
          endpoint: 'https://example.com',
          apiKey: 'sk-test',
          model: 'm',
        );
        expect(result.status, AiTranslationTestStatus.invalidResponse);
        expect(result.message, '响应格式与所选协议不匹配');
      }

      final notJson = await _tester((_) async => http.Response('not json', 200))
          .test(
            protocol: AiRequestProtocol.openAiCompatible,
            endpoint: 'https://example.com',
            apiKey: 'sk-test',
            model: 'm',
          );
      expect(notJson.status, AiTranslationTestStatus.invalidResponse);
    });

    test('服务端回显密钥时替换为 [REDACTED]，展示文案不含密钥', () async {
      const secret = 'sk-secret';
      final tester = _tester(
        (_) async => _jsonResponse({
          'error': {'message': 'invalid key $secret'},
        }, 401),
      );

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: secret,
        model: 'm',
      );

      expect(result.message, contains('[REDACTED]'));
      expect(result.message, isNot(contains(secret)));
    });

    test('成功摘要回显密钥同样脱敏', () async {
      const secret = 'sk-secret';
      final tester = _tester(
        (_) async => _jsonResponse({
          'choices': [
            {
              'message': {'content': 'echo $secret'},
            },
          ],
        }),
      );

      final result = await tester.test(
        protocol: AiRequestProtocol.openAiCompatible,
        endpoint: 'https://api.openai.com/v1',
        apiKey: secret,
        model: 'm',
      );

      expect(result.isSuccess, isTrue);
      expect(result.message, isNot(contains(secret)));
      expect(result.message, contains('[REDACTED]'));
    });
  });
}

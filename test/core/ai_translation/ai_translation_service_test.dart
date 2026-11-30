import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jade/core/ai_translation/ai_translation_service.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';

/// 以 UTF-8 字节构造 JSON 响应（不携带 charset，覆盖服务端常见行为）。
http.Response _jsonResponse(Object body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );
}

AiTranslationSettings _settings({
  AiRequestProtocol protocol = AiRequestProtocol.openAiCompatible,
  String endpoint = 'https://api.example.com/v1',
  String apiKey = 'k',
  String model = 'm',
  String prompt = 'P',
  int timeoutSeconds = 30,
}) {
  return AiTranslationSettings(
    protocol: protocol,
    endpoint: endpoint,
    apiKey: apiKey,
    model: model,
    prompt: prompt,
    timeoutSeconds: timeoutSeconds,
  );
}

AiTranslationService _service(
  Future<http.Response> Function(http.Request request) respond, {
  Duration timeout = const Duration(seconds: 15),
}) {
  return AiTranslationService(client: MockClient(respond), timeout: timeout);
}

void main() {
  group('buildAiTranslationMessage', () {
    test('提示词后追加空行与标签包裹的标题', () {
      expect(
        buildAiTranslationMessage(prompt: 'P', text: 'T'),
        'P\n\n<translate_input>T</translate_input>',
      );
    });

    test('提示词末尾空白被去除后再追加空行', () {
      expect(
        buildAiTranslationMessage(prompt: 'P  \n ', text: 'T'),
        'P\n\n<translate_input>T</translate_input>',
      );
    });

    test('空提示词只发送标签包裹的标题', () {
      for (final prompt in ['', '   ', '\n\t']) {
        expect(
          buildAiTranslationMessage(prompt: prompt, text: 'T'),
          '<translate_input>T</translate_input>',
        );
      }
    });

    test('标题原样放入标签', () {
      expect(
        buildAiTranslationMessage(prompt: '', text: '  A & B  '),
        '<translate_input>  A & B  </translate_input>',
      );
    });
  });

  group('未配置', () {
    test('接口、密钥、模型任一为空时不发起请求', () async {
      var calls = 0;
      final service = _service((_) async {
        calls++;
        return _jsonResponse({});
      });

      for (final settings in [
        _settings(endpoint: ''),
        _settings(apiKey: '  '),
        _settings(model: ' '),
      ]) {
        final result = await service.translate(settings: settings, text: 'T');
        expect(result.isSuccess, isFalse);
        expect(result.status, AiTranslationStatus.notConfigured);
        expect(result.message, '请先在设置中配置 AI 翻译');
      }
      expect(calls, 0);
    });
  });

  group('OpenAI 兼容', () {
    test('请求地址、鉴权头、请求体与消息构造符合规范', () async {
      http.Request? captured;
      final service = _service((request) async {
        captured = request;
        return _jsonResponse({
          'choices': [
            {
              'message': {'content': ' 中文标题 '},
            },
          ],
        });
      });

      final result = await service.translate(
        settings: _settings(
          endpoint: 'https://api.openai.com/v1',
          apiKey: 'sk-test',
          model: 'gpt-4o-mini',
          prompt: 'P',
        ),
        text: '原题',
      );

      expect(result.isSuccess, isTrue);
      expect(result.translation, '中文标题');
      expect(
        captured!.url.toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(captured!.method, 'POST');
      expect(captured!.headers['Authorization'], 'Bearer sk-test');
      expect(captured!.headers['Content-Type'], 'application/json');
      expect(captured!.headers['Accept'], 'application/json');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['model'], 'gpt-4o-mini');
      expect(body.containsKey('max_tokens'), isFalse);
      expect((body['messages'] as List).single, {
        'role': 'user',
        'content': 'P\n\n<translate_input>原题</translate_input>',
      });
    });
  });

  group('Anthropic', () {
    test('请求路径、鉴权头、max_tokens 与成功解析', () async {
      http.Request? captured;
      final service = _service((request) async {
        captured = request;
        return _jsonResponse({
          'content': [
            {'type': 'text', 'text': '中文标题'},
          ],
        });
      });

      final result = await service.translate(
        settings: _settings(
          protocol: AiRequestProtocol.anthropic,
          endpoint: 'https://api.anthropic.com',
          apiKey: 'sk-ant',
          model: 'claude-3-5-sonnet',
        ),
        text: 'T',
      );

      expect(result.translation, '中文标题');
      expect(captured!.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(captured!.headers['x-api-key'], 'sk-ant');
      expect(captured!.headers['anthropic-version'], '2023-06-01');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['max_tokens'], 1024);
      expect(
        (body['messages'] as List).single['content'],
        'P\n\n<translate_input>T</translate_input>',
      );
    });
  });

  group('Gemini', () {
    test('请求路径、密钥请求头与成功解析', () async {
      http.Request? captured;
      final service = _service((request) async {
        captured = request;
        return _jsonResponse({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '中文标题'},
                ],
              },
            },
          ],
        });
      });

      final result = await service.translate(
        settings: _settings(
          protocol: AiRequestProtocol.gemini,
          endpoint: 'https://generativelanguage.googleapis.com',
          apiKey: 'g-key',
          model: 'gemini-1.5-flash',
        ),
        text: 'T',
      );

      expect(result.translation, '中文标题');
      expect(
        captured!.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-1.5-flash:generateContent',
      );
      expect(captured!.url.query, isEmpty);
      expect(captured!.headers['x-goog-api-key'], 'g-key');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      final contents = body['contents'] as List;
      final parts = (contents.single as Map)['parts'] as List;
      expect(
        (parts.single as Map)['text'],
        'P\n\n<translate_input>T</translate_input>',
      );
    });
  });

  group('失败分类', () {
    test('HTTP 非 2xx 附带 error.message 并脱敏密钥', () async {
      final service = _service(
        (_) async => _jsonResponse({
          'error': {'message': 'invalid key sk-secret'},
        }, 401),
      );

      final result = await service.translate(
        settings: _settings(apiKey: 'sk-secret'),
        text: 'T',
      );

      expect(result.status, AiTranslationStatus.httpError);
      expect(result.message, contains('接口返回 HTTP 401'));
      expect(result.message, contains('[REDACTED]'));
      expect(result.message, isNot(contains('sk-secret')));
    });

    test('网络不可达', () async {
      final service = _service((_) async => throw Exception('offline'));

      final result = await service.translate(settings: _settings(), text: 'T');

      expect(result.status, AiTranslationStatus.networkError);
      expect(result.message, '无法连接接口，请检查地址与网络');
    });

    test('超时', () async {
      final service = _service((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return _jsonResponse({});
      }, timeout: const Duration(milliseconds: 10));

      final result = await service.translate(settings: _settings(), text: 'T');

      expect(result.status, AiTranslationStatus.timeout);
      expect(result.message, contains('翻译超时'));
    });

    test('未注入超时时使用配置中的超时秒数', () async {
      final service = AiTranslationService(
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
          return _jsonResponse({});
        }),
      );

      final result = await service.translate(
        settings: _settings(timeoutSeconds: 1),
        text: 'T',
      );

      expect(result.status, AiTranslationStatus.timeout);
      expect(result.message, '翻译超时（1 秒）');
    });

    test('响应结构不符合所选协议', () async {
      final service = _service((_) async => _jsonResponse({'foo': 'bar'}));

      final result = await service.translate(settings: _settings(), text: 'T');

      expect(result.status, AiTranslationStatus.invalidResponse);
      expect(result.message, '响应格式与所选协议不匹配');
    });

    test('译文为空', () async {
      final service = _service(
        (_) async => _jsonResponse({
          'choices': [
            {
              'message': {'content': '   '},
            },
          ],
        }),
      );

      final result = await service.translate(settings: _settings(), text: 'T');

      expect(result.status, AiTranslationStatus.emptyTranslation);
      expect(result.message, '接口返回空译文');
      expect(result.translation, isNull);
    });
  });
}

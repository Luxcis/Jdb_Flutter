import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jade/features/profile/models/ai_translation_settings.dart';

/// 测试连接的结果分类。
enum AiTranslationTestStatus {
  success,
  httpError,
  networkError,
  timeout,
  invalidResponse,
}

/// 测试连接结果：成功摘要或分类失败原因。
///
/// 所有文案在构造时已完成密钥脱敏，可直接展示。
final class AiTranslationTestResult {
  const AiTranslationTestResult._(this.status, this.message);

  const AiTranslationTestResult.success(String message)
    : this._(AiTranslationTestStatus.success, message);

  const AiTranslationTestResult.failure(
    AiTranslationTestStatus status,
    String message,
  ) : this._(status, message);

  final AiTranslationTestStatus status;
  final String message;

  bool get isSuccess => status == AiTranslationTestStatus.success;
}

/// 按所选协议发起一次 OpenAI/Anthropic/Gemini 兼容的连通性请求。
///
/// 不经过 `ApiClient` 与日志拦截器，避免密钥进入请求日志；`http.Client`
/// 与超时时长可注入，便于测试。
class AiTranslationConnectionTester {
  AiTranslationConnectionTester({
    http.Client? client,
    Duration timeout = const Duration(seconds: 15),
  }) : _client = client,
       _timeout = timeout;

  final http.Client? _client;
  final Duration _timeout;

  Future<AiTranslationTestResult> test({
    required AiRequestProtocol protocol,
    required String endpoint,
    required String apiKey,
    required String model,
  }) async {
    final key = apiKey.trim();
    final client = _client ?? http.Client();
    try {
      final request = _buildRequest(
        protocol: protocol,
        endpoint: endpoint,
        apiKey: key,
        model: model,
      );
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
      return _describe(protocol, response, key);
    } on TimeoutException {
      return AiTranslationTestResult.failure(
        AiTranslationTestStatus.timeout,
        '测试超时（${_timeout.inSeconds} 秒）',
      );
    } catch (_) {
      return const AiTranslationTestResult.failure(
        AiTranslationTestStatus.networkError,
        '无法连接接口，请检查地址与网络',
      );
    } finally {
      if (_client == null) client.close();
    }
  }

  http.Request _buildRequest({
    required AiRequestProtocol protocol,
    required String endpoint,
    required String apiKey,
    required String model,
  }) {
    final request = http.Request(
      'POST',
      Uri.parse(
        buildAiTranslationRequestUrl(
          protocol: protocol,
          endpoint: endpoint,
          model: model,
        ),
      ),
    );
    request.headers.addAll(_headers(protocol, apiKey));
    request.body = jsonEncode(_body(protocol, model.trim()));
    return request;
  }

  Map<String, String> _headers(AiRequestProtocol protocol, String apiKey) {
    switch (protocol) {
      case AiRequestProtocol.openAiCompatible:
        return {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        };
      case AiRequestProtocol.anthropic:
        return {
          'x-api-key': apiKey,
          'anthropic-version': '2023-06-01',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        };
      case AiRequestProtocol.gemini:
        // 密钥走请求头，不进 URL 查询参数。
        return {
          'x-goog-api-key': apiKey,
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        };
    }
  }

  Map<String, Object?> _body(AiRequestProtocol protocol, String model) {
    switch (protocol) {
      case AiRequestProtocol.openAiCompatible:
        return {
          'model': model,
          'messages': [
            {'role': 'user', 'content': 'ping'},
          ],
        };
      case AiRequestProtocol.anthropic:
        return {
          'model': model,
          'max_tokens': 16,
          'messages': [
            {'role': 'user', 'content': 'ping'},
          ],
        };
      case AiRequestProtocol.gemini:
        return {
          'contents': [
            {
              'parts': [
                {'text': 'ping'},
              ],
            },
          ],
        };
    }
  }

  AiTranslationTestResult _describe(
    AiRequestProtocol protocol,
    http.Response response,
    String apiKey,
  ) {
    // 统一按 UTF-8 解码：服务端常见 `application/json` 不带 charset，
    // http 默认会退化为 latin1，导致中文回复乱码。
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = _errorMessage(body);
      final suffix = detail == null ? '' : '：$detail';
      return AiTranslationTestResult.failure(
        AiTranslationTestStatus.httpError,
        _redact('接口返回 HTTP ${response.statusCode}$suffix', apiKey),
      );
    }
    final text = _successText(protocol, body);
    if (text == null) {
      return const AiTranslationTestResult.failure(
        AiTranslationTestStatus.invalidResponse,
        '响应格式与所选协议不匹配',
      );
    }
    final summary = _summarize(text);
    return AiTranslationTestResult.success(
      _redact(summary == null ? '连接成功' : '连接成功：$summary', apiKey),
    );
  }

  /// 按协议提取成功响应中的回复文本；结构不符时返回 null。
  String? _successText(AiRequestProtocol protocol, String body) {
    final decoded = _decodeJsonObject(body);
    if (decoded == null) return null;
    switch (protocol) {
      case AiRequestProtocol.openAiCompatible:
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) return null;
        final message = _asMap(choices.first)?['message'];
        final content = _asMap(message)?['content'];
        return content is String ? content : null;
      case AiRequestProtocol.anthropic:
        final content = decoded['content'];
        if (content is! List || content.isEmpty) return null;
        final text = _asMap(content.first)?['text'];
        return text is String ? text : null;
      case AiRequestProtocol.gemini:
        final candidates = decoded['candidates'];
        if (candidates is! List || candidates.isEmpty) return null;
        final content = _asMap(candidates.first)?['content'];
        final parts = _asMap(content)?['parts'];
        if (parts is! List || parts.isEmpty) return null;
        final text = _asMap(parts.first)?['text'];
        return text is String ? text : null;
    }
  }

  /// 提取 `error.message`，截断至 100 字符。
  String? _errorMessage(String body) {
    final error = _decodeJsonObject(body)?['error'];
    final message = _asMap(error)?['message'];
    if (message is! String || message.isEmpty) return null;
    return message.length > 100 ? '${message.substring(0, 100)}…' : message;
  }

  /// 去除多余空白，最多 50 个字符；空文本返回 null。
  String? _summarize(String text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return null;
    if (collapsed.length <= 50) return collapsed;
    return '${collapsed.substring(0, 50)}…';
  }

  String _redact(String text, String apiKey) {
    if (apiKey.isEmpty) return text;
    return text.replaceAll(apiKey, '[REDACTED]');
  }

  Map<String, dynamic>? _decodeJsonObject(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _asMap(Object? value) =>
      value is Map<String, dynamic> ? value : null;
}

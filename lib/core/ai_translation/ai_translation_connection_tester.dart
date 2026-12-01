import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jade/core/ai_translation/ai_protocol_request.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';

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
/// 不经过 `ApiClient` 与日志拦截器，避免密钥进入请求日志；协议构造与响应
/// 解析复用 [AiProtocolRequest]，`http.Client` 与超时时长可注入，便于测试。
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
    Duration? timeout,
  }) async {
    final key = apiKey.trim();
    final effectiveTimeout = timeout ?? _timeout;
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
          .timeout(effectiveTimeout);
      return _describe(protocol, response, key);
    } on TimeoutException {
      return AiTranslationTestResult.failure(
        AiTranslationTestStatus.timeout,
        '测试超时（${effectiveTimeout.inSeconds} 秒）',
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
      AiProtocolRequest.uri(
        protocol: protocol,
        endpoint: endpoint,
        model: model,
      ),
    );
    request.headers.addAll(AiProtocolRequest.headers(protocol, apiKey));
    request.body = jsonEncode(
      AiProtocolRequest.body(
        protocol: protocol,
        model: model.trim(),
        message: 'ping',
      ),
    );
    return request;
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
      final detail = AiProtocolRequest.errorMessage(body);
      final suffix = detail == null ? '' : '：$detail';
      return AiTranslationTestResult.failure(
        AiTranslationTestStatus.httpError,
        AiProtocolRequest.redact(
          '接口返回 HTTP ${response.statusCode}$suffix',
          apiKey,
        ),
      );
    }
    final text = AiProtocolRequest.replyText(protocol, body);
    if (text == null) {
      return const AiTranslationTestResult.failure(
        AiTranslationTestStatus.invalidResponse,
        '响应格式与所选协议不匹配',
      );
    }
    final summary = _summarize(text);
    return AiTranslationTestResult.success(
      AiProtocolRequest.redact(
        summary == null ? '连接成功' : '连接成功：$summary',
        apiKey,
      ),
    );
  }

  /// 去除多余空白，最多 50 个字符；空文本返回 null。
  String? _summarize(String text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return null;
    if (collapsed.length <= 50) return collapsed;
    return '${collapsed.substring(0, 50)}…';
  }
}

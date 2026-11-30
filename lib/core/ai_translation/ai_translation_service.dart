import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jade/core/ai_translation/ai_protocol_request.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';

/// 翻译请求的结果分类。
enum AiTranslationStatus {
  success,
  notConfigured,
  httpError,
  networkError,
  timeout,
  invalidResponse,
  emptyTranslation,
}

/// 翻译结果：成功译文或分类失败原因。
///
/// 失败文案在构造时已完成密钥脱敏，可直接展示。
final class AiTranslationResult {
  const AiTranslationResult._(this.status, {this.translation, this.message});

  const AiTranslationResult.success(String translation)
    : this._(AiTranslationStatus.success, translation: translation);

  const AiTranslationResult.failure(AiTranslationStatus status, String message)
    : this._(status, message: message);

  final AiTranslationStatus status;

  /// 成功时的译文（已去除首尾空白）。
  final String? translation;

  /// 失败原因，可直接展示。
  final String? message;

  bool get isSuccess => status == AiTranslationStatus.success;
}

/// 构造翻译消息：提示词去除末尾空白后，追加空行与 `<translate_input>` 包裹的标题。
///
/// 提示词为空（trim 后）时只发送标签包裹的标题，避免消息以空行开头。
String buildAiTranslationMessage({
  required String prompt,
  required String text,
}) {
  final trimmedPrompt = prompt.trimRight();
  final wrapped = '<translate_input>$text</translate_input>';
  return trimmedPrompt.isEmpty ? wrapped : '$trimmedPrompt\n\n$wrapped';
}

/// 使用已保存的 AI 翻译配置发起一次影片标题翻译请求。
///
/// 不经过 `ApiClient` 与日志拦截器，避免密钥进入请求日志；协议构造与响应
/// 解析复用 [AiProtocolRequest]。超时默认取配置中的
/// [AiTranslationSettings.timeout]；`http.Client` 与超时可注入，便于测试。
class AiTranslationService {
  const AiTranslationService({http.Client? client, Duration? timeout})
    : _client = client,
      _timeoutOverride = timeout;

  final http.Client? _client;

  /// 仅测试注入用；为 null 时使用配置中的超时。
  final Duration? _timeoutOverride;

  Future<AiTranslationResult> translate({
    required AiTranslationSettings settings,
    required String text,
  }) async {
    if (!settings.isConfigured) {
      return const AiTranslationResult.failure(
        AiTranslationStatus.notConfigured,
        '请先在设置中配置 AI 翻译',
      );
    }
    final apiKey = settings.apiKey.trim();
    final timeout = _timeoutOverride ?? settings.timeout;
    final client = _client ?? http.Client();
    try {
      final request = http.Request(
        'POST',
        AiProtocolRequest.uri(
          protocol: settings.protocol,
          endpoint: settings.endpoint,
          model: settings.model,
        ),
      );
      request.headers.addAll(
        AiProtocolRequest.headers(settings.protocol, apiKey),
      );
      request.body = jsonEncode(
        AiProtocolRequest.body(
          protocol: settings.protocol,
          model: settings.model.trim(),
          message: buildAiTranslationMessage(
            prompt: settings.prompt,
            text: text,
          ),
          // 标题译文可能较长，Anthropic 的 max_tokens 需要留足空间。
          maxTokens: 1024,
        ),
      );
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
      return _describe(settings.protocol, response, apiKey);
    } on TimeoutException {
      return AiTranslationResult.failure(
        AiTranslationStatus.timeout,
        '翻译超时（${timeout.inSeconds} 秒）',
      );
    } catch (_) {
      return const AiTranslationResult.failure(
        AiTranslationStatus.networkError,
        '无法连接接口，请检查地址与网络',
      );
    } finally {
      if (_client == null) client.close();
    }
  }

  AiTranslationResult _describe(
    AiRequestProtocol protocol,
    http.Response response,
    String apiKey,
  ) {
    // 统一按 UTF-8 解码：服务端常见 `application/json` 不带 charset，
    // http 默认会退化为 latin1，导致中文译文乱码。
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = AiProtocolRequest.errorMessage(body);
      final suffix = detail == null ? '' : '：$detail';
      return AiTranslationResult.failure(
        AiTranslationStatus.httpError,
        AiProtocolRequest.redact(
          '接口返回 HTTP ${response.statusCode}$suffix',
          apiKey,
        ),
      );
    }
    final reply = AiProtocolRequest.replyText(protocol, body);
    if (reply == null) {
      return const AiTranslationResult.failure(
        AiTranslationStatus.invalidResponse,
        '响应格式与所选协议不匹配',
      );
    }
    final translation = reply.trim();
    if (translation.isEmpty) {
      return const AiTranslationResult.failure(
        AiTranslationStatus.emptyTranslation,
        '接口返回空译文',
      );
    }
    return AiTranslationResult.success(translation);
  }
}

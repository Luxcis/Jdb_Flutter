import 'dart:convert';

import 'package:jade/core/ai_translation/ai_translation_settings.dart';

/// 一次 AI 对话请求的协议相关构造与解析。
///
/// 「测试连接」与「影片标题翻译」共用：按协议拼接请求地址、生成鉴权头与
/// 请求体，并从响应中提取文本、错误消息与脱敏文案。本类不发起请求，
/// 也不依赖 Flutter，便于直接单元测试。
final class AiProtocolRequest {
  const AiProtocolRequest._();

  /// 按协议拼接请求地址；密钥不进入 URL。
  static Uri uri({
    required AiRequestProtocol protocol,
    required String endpoint,
    required String model,
  }) {
    return Uri.parse(
      buildAiTranslationRequestUrl(
        protocol: protocol,
        endpoint: endpoint,
        model: model,
      ),
    );
  }

  /// 按协议生成鉴权与内容相关请求头。
  static Map<String, String> headers(
    AiRequestProtocol protocol,
    String apiKey,
  ) {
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

  /// 按协议构造单轮用户消息的请求体。
  ///
  /// [maxTokens] 仅对 Anthropic 生效（该协议要求必填）；未提供时取 16。
  static Map<String, Object?> body({
    required AiRequestProtocol protocol,
    required String model,
    required String message,
    int? maxTokens,
  }) {
    final messages = [
      {'role': 'user', 'content': message},
    ];
    switch (protocol) {
      case AiRequestProtocol.openAiCompatible:
        return {'model': model, 'messages': messages};
      case AiRequestProtocol.anthropic:
        return {
          'model': model,
          'max_tokens': maxTokens ?? 16,
          'messages': messages,
        };
      case AiRequestProtocol.gemini:
        return {
          'contents': [
            {
              'parts': [
                {'text': message},
              ],
            },
          ],
        };
    }
  }

  /// 按协议提取成功响应中的回复文本；结构不符时返回 null。
  static String? replyText(AiRequestProtocol protocol, String body) {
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
  static String? errorMessage(String body) {
    final error = _decodeJsonObject(body)?['error'];
    final message = _asMap(error)?['message'];
    if (message is! String || message.isEmpty) return null;
    return message.length > 100 ? '${message.substring(0, 100)}…' : message;
  }

  /// 将文本中出现的密钥替换为 `[REDACTED]`。
  static String redact(String text, String apiKey) {
    if (apiKey.isEmpty) return text;
    return text.replaceAll(apiKey, '[REDACTED]');
  }

  static Map<String, dynamic>? _decodeJsonObject(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _asMap(Object? value) =>
      value is Map<String, dynamic> ? value : null;
}

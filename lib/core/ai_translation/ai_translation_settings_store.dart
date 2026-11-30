import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jade/core/storage/login_credential_store.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 密钥在安全存储中的 key；其余项走 SharedPreferences。
const String _apiKeyStorageKey = 'ai_translation_api_key';

/// AI 翻译配置读写。
///
/// 协议、接口、模型、提示词、超时写入 SharedPreferences；密钥只写入
/// flutter_secure_storage（复用 [SecureValueStore] 便于测试注入）。
class AiTranslationSettingsStore {
  AiTranslationSettingsStore(this._prefs, this._secureStore);

  /// 应用默认实现：SharedPreferences + 系统安全存储。
  static Future<AiTranslationSettingsStore> createDefault() async {
    final prefs = await SharedPreferences.getInstance();
    return AiTranslationSettingsStore(
      prefs,
      FlutterSecureValueStore(const FlutterSecureStorage()),
    );
  }

  final SharedPreferences _prefs;
  final SecureValueStore _secureStore;

  /// 读取配置；缺失时回退默认值。
  ///
  /// 提示词 key 缺失时使用内置默认文案，key 存在但值为空串时按空串返回
  /// （保存过空提示词后不再被默认文案覆盖）。
  Future<AiTranslationSettings> read() async {
    final apiKey = await _secureStore.read(_apiKeyStorageKey) ?? '';
    return AiTranslationSettings(
      protocol: AiRequestProtocol.fromStorage(
        _prefs.getString(StorageKeys.aiTranslationProtocol),
      ),
      endpoint: _prefs.getString(StorageKeys.aiTranslationEndpoint) ?? '',
      apiKey: apiKey,
      model: _prefs.getString(StorageKeys.aiTranslationModel) ?? '',
      prompt: _prefs.containsKey(StorageKeys.aiTranslationPrompt)
          ? _prefs.getString(StorageKeys.aiTranslationPrompt) ?? ''
          : defaultAiTranslationPrompt,
      timeoutSeconds:
          _prefs.getInt(StorageKeys.aiTranslationTimeout) ??
          defaultAiTranslationTimeoutSeconds,
    );
  }

  /// 保存配置：先写密钥（空则删除），成功后再写其余各项。
  ///
  /// 任一步失败抛出异常，由调用方统一提示保存失败。
  Future<void> save(AiTranslationSettings settings) async {
    final apiKey = settings.apiKey.trim();
    if (apiKey.isEmpty) {
      await _secureStore.delete(_apiKeyStorageKey);
    } else {
      await _secureStore.write(_apiKeyStorageKey, apiKey);
    }
    await _write(
      StorageKeys.aiTranslationProtocol,
      settings.protocol.storageValue,
    );
    await _write(
      StorageKeys.aiTranslationEndpoint,
      normalizeAiTranslationEndpoint(settings.endpoint),
    );
    await _write(StorageKeys.aiTranslationModel, settings.model.trim());
    await _write(StorageKeys.aiTranslationPrompt, settings.prompt);
    await _writeInt(StorageKeys.aiTranslationTimeout, settings.timeoutSeconds);
  }

  Future<void> _write(String key, String value) async {
    final saved = await _prefs.setString(key, value);
    if (!saved) {
      throw StateError('保存 AI 翻译配置失败：$key');
    }
  }

  Future<void> _writeInt(String key, int value) async {
    final saved = await _prefs.setInt(key, value);
    if (!saved) {
      throw StateError('保存 AI 翻译配置失败：$key');
    }
  }
}

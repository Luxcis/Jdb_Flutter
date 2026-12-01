import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jade/core/widgets/confirm_dialog.dart';
import 'package:jade/core/ai_translation/ai_translation_settings.dart';
import 'package:jade/core/ai_translation/ai_translation_connection_tester.dart';
import 'package:jade/core/ai_translation/ai_translation_settings_store.dart';

/// AI 翻译二级设置页：协议选择 + 接口/密钥/模型/超时/提示词 + 测试连接与保存。
class AiTranslationSettingsScreen extends StatefulWidget {
  const AiTranslationSettingsScreen({
    super.key,
    this.store,
    this.connectionTester,
  });

  /// 配置读写；默认按需创建（测试可注入内存实现）。
  final AiTranslationSettingsStore? store;

  /// 测试连接器；默认使用 15 秒超时的真实实现（测试可注入 fake）。
  final AiTranslationConnectionTester? connectionTester;

  @override
  State<AiTranslationSettingsScreen> createState() =>
      _AiTranslationSettingsScreenState();
}

class _AiTranslationSettingsScreenState
    extends State<AiTranslationSettingsScreen> {
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelController = TextEditingController();
  final _timeoutController = TextEditingController();
  final _promptController = TextEditingController();

  AiTranslationSettingsStore? _store;
  late final AiTranslationConnectionTester _tester;
  AiTranslationSettings? _initial;
  var _protocol = AiRequestProtocol.openAiCompatible;
  var _loading = true;
  var _saving = false;
  var _testing = false;
  var _obscureApiKey = true;
  var _dirty = false;
  var _allowPop = false;
  String? _endpointError;
  String? _timeoutError;
  AiTranslationTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    _tester = widget.connectionTester ?? AiTranslationConnectionTester();
    for (final controller in [
      _endpointController,
      _apiKeyController,
      _modelController,
      _timeoutController,
      _promptController,
    ]) {
      controller.addListener(_onFieldChanged);
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in [
      _endpointController,
      _apiKeyController,
      _modelController,
      _timeoutController,
      _promptController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// 当前输入的超时秒数；为空或非法时按 0 处理，仅用于未保存修改判定。
  int get _timeoutSecondsInput =>
      int.tryParse(_timeoutController.text.trim()) ?? 0;

  AiTranslationSettings get _currentSettings => AiTranslationSettings(
    protocol: _protocol,
    endpoint: _endpointController.text,
    apiKey: _apiKeyController.text,
    model: _modelController.text,
    prompt: _promptController.text,
    timeoutSeconds: _timeoutSecondsInput,
  );

  bool get _canTest =>
      _endpointController.text.trim().isNotEmpty &&
      _apiKeyController.text.trim().isNotEmpty &&
      _modelController.text.trim().isNotEmpty;

  Future<void> _load() async {
    AiTranslationSettings settings;
    try {
      final store =
          _store ??
          widget.store ??
          await AiTranslationSettingsStore.createDefault();
      _store = store;
      settings = await store.read();
    } catch (_) {
      // 安全存储不可用等异常按未配置处理，页面仍可编辑并重新保存。
      settings = const AiTranslationSettings();
    }
    if (!mounted) return;
    _initial = settings;
    _protocol = settings.protocol;
    _endpointController.text = settings.endpoint;
    _apiKeyController.text = settings.apiKey;
    _modelController.text = settings.model;
    _timeoutController.text = settings.timeoutSeconds.toString();
    _promptController.text = settings.prompt;
    setState(() {
      _loading = false;
      _dirty = false;
      _endpointError = null;
      _timeoutError = null;
    });
  }

  void _onFieldChanged() {
    if (_loading || _initial == null) return;
    final dirty = _currentSettings != _initial;
    setState(() {
      if (_endpointError != null) _endpointError = null;
      if (_timeoutError != null) _timeoutError = null;
      _dirty = dirty;
    });
  }

  void _onProtocolChanged(AiRequestProtocol? value) {
    if (value == null || value == _protocol) return;
    setState(() {
      _protocol = value;
      _dirty = _initial != null && _currentSettings != _initial;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final endpointError = aiTranslationEndpointError(_endpointController.text);
    final timeoutError = aiTranslationTimeoutError(_timeoutController.text);
    if (endpointError != null || timeoutError != null) {
      setState(() {
        _endpointError = endpointError;
        _timeoutError = timeoutError;
      });
      return;
    }
    setState(() {
      _endpointError = null;
      _timeoutError = null;
      _saving = true;
    });
    try {
      final store =
          _store ??
          widget.store ??
          await AiTranslationSettingsStore.createDefault();
      _store = store;
      await store.save(_currentSettings);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已保存')));
      _popAfterWrite();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
    }
  }

  Future<void> _test() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final result = await _tester.test(
      protocol: _protocol,
      endpoint: _endpointController.text,
      apiKey: _apiKeyController.text,
      model: _modelController.text,
      timeout: _requestTimeout,
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = result;
    });
  }

  /// 测试连接使用的超时：输入合法时取输入值，否则回退默认值。
  Duration get _requestTimeout {
    final seconds = int.tryParse(_timeoutController.text.trim());
    if (seconds == null ||
        seconds < minAiTranslationTimeoutSeconds ||
        seconds > maxAiTranslationTimeoutSeconds) {
      return const Duration(seconds: defaultAiTranslationTimeoutSeconds);
    }
    return Duration(seconds: seconds);
  }

  /// 保存成功或确认放弃修改后退出：先解除未保存拦截，再在下一帧 pop，
  /// 避免 PopScope 的 canPop 仍为旧值。
  void _popAfterWrite() {
    setState(() {
      _dirty = false;
      _allowPop = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).maybePop();
    });
  }

  Future<void> _confirmDiscard() async {
    final discard = await ConfirmDialog.show(
      context,
      title: '放弃未保存的修改？',
      content: '返回后本次修改将不会保存。',
      confirmLabel: '放弃',
    );
    if (!discard || !mounted) return;
    _popAfterWrite();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: _allowPop || !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_confirmDiscard());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('AI 翻译')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<AiRequestProtocol>(
                      key: const Key('ai-translation-protocol'),
                      initialValue: _protocol,
                      decoration: const InputDecoration(
                        labelText: '协议',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final protocol in AiRequestProtocol.values)
                          DropdownMenuItem(
                            value: protocol,
                            child: Text(protocol.label),
                          ),
                      ],
                      onChanged: _onProtocolChanged,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('ai-translation-endpoint'),
                      controller: _endpointController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'AI 接口',
                        hintText: _protocol.endpointHint,
                        helperText: '测试连接时自动拼接 ${_protocol.requestPath}',
                        errorText: _endpointError,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('ai-translation-api-key'),
                      controller: _apiKeyController,
                      obscureText: _obscureApiKey,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: '密钥',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscureApiKey ? '显示密钥' : '隐藏密钥',
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureApiKey = !_obscureApiKey),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('ai-translation-model'),
                      controller: _modelController,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: '模型',
                        hintText:
                            '如 deepseek-chat、claude-3-5-sonnet、gemini-1.5-flash',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('ai-translation-timeout'),
                      controller: _timeoutController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: '超时（秒）',
                        hintText: '$defaultAiTranslationTimeoutSeconds',
                        helperText:
                            '翻译请求最长等待时长，'
                            '范围 $minAiTranslationTimeoutSeconds-'
                            '$maxAiTranslationTimeoutSeconds 秒',
                        errorText: _timeoutError,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('ai-translation-prompt'),
                      controller: _promptController,
                      minLines: 4,
                      maxLines: 6,
                      keyboardType: TextInputType.multiline,
                      decoration: const InputDecoration(
                        labelText: '提示词',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildTestSection(theme),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('ai-translation-save'),
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('保存'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildTestSection(ThemeData theme) {
    final result = _testResult;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const Key('ai-translation-test'),
          onPressed: _canTest && !_testing ? _test : null,
          icon: _testing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.network_check),
          label: Text(_testing ? '测试中…' : '测试连接'),
        ),
        if (!_canTest) ...[
          const SizedBox(height: 8),
          Text('需填写接口、密钥与模型', style: theme.textTheme.bodySmall),
        ],
        if (result != null) ...[
          const SizedBox(height: 12),
          Row(
            key: const Key('ai-translation-test-result'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                result.isSuccess
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                size: 18,
                color: result.isSuccess
                    ? Colors.green
                    : theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(result.message, style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/models/startup.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/device_registration_service.dart';
import 'package:jade/core/network/domain_manager.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/signature_interceptor.dart';
import 'package:jade/core/network/signature.dart';
import 'package:jade/core/network/startup_api_client.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/core/providers/startup_provider.dart';
import 'package:jade/core/storage/storage_keys.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryCredentials implements DeviceCredentialRepository {
  _MemoryCredentials([this.credentials]);

  DeviceCredentials? credentials;
  int clearCalls = 0;
  int saveCalls = 0;

  @override
  DeviceCredentials? get cachedCredentials => credentials;

  @override
  Future<void> clear() async {
    clearCalls++;
    credentials = null;
  }

  @override
  Future<DeviceCredentials?> read() async => credentials;

  @override
  Future<void> save(DeviceCredentials value) async {
    saveCalls++;
    credentials = value;
  }
}

DeviceRegistrationService _registrationService(
  Dio dio,
  DeviceCredentialRepository repo,
  ApiV2Clock clock,
) => DeviceRegistrationService(
  dio: dio,
  credentialRepository: repo,
  clock: clock,
);

Map<String, dynamic> _registrationSuccess({
  String deviceId = 'zgderkluz0.abcdefghijklmnopqrstuvwx',
  String secret =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
  int serverTime = 1760000100,
}) => {
  'success': 1,
  'data': {
    'device_id': deviceId,
    'device_secret': secret,
    'server_time': serverTime,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('设备注册请求使用紧凑 JSON、X-JD-Key 与 apiSignV2 且无业务头/V1头', () async {
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.devices, _registrationSuccess());
    final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'))
      ..httpClientAdapter = adapter;
    final repo = _MemoryCredentials();
    final clock = ApiV2Clock(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    dio.interceptors.add(
      SignatureInterceptor(
        credentialRepository: repo,
        clock: clock,
        registrationService: _registrationService(dio, repo, clock),
        dio: dio,
      ),
    );

    final service = _registrationService(dio, repo, clock);
    final credentials = await service.ensureRegistered();

    expect(credentials.deviceId, 'zgderkluz0.abcdefghijklmnopqrstuvwx');
    expect(
      credentials.deviceSecret,
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    );
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, Endpoints.devices);
    expect(
      request.data,
      '{"platform":"android","app_version":"official",'
      '"app_version_number":"1.9.44"}',
    );
    expect(request.headers['X-JD-Key'], 'zgderkluz0');
    expect(request.headers['X-JD-Ts'], '1760000000');
    expect(
      RegExp(
        r'^[A-Za-z0-9]{24}$',
      ).hasMatch(request.headers['X-JD-Nonce'] as String),
      isTrue,
    );
    expect(
      RegExp(
        r'^[0-9a-f]{64}$',
      ).hasMatch(request.headers['X-JD-Sign'] as String),
      isTrue,
    );
    expect(request.headers['X-JD-Device'], isNull);
    expect(request.headers['jdsignature'], isNull);
    expect(request.contentType, Headers.jsonContentType);
    // 保存的是成对凭据
    expect(repo.credentials, credentials);

    // 注册响应中的 server_time 同步到时钟
    expect(clock.offsetSeconds, 100);
  });

  test('注册签名使用文档测试向量（确定性 nonce/时间）', () {
    const body =
        '{"platform":"android","app_version":"official",'
        '"app_version_number":"1.9.44"}';
    final headers = JdSignature.buildRegistrationHeaders(
      method: 'POST',
      path: Endpoints.devices,
      query: '',
      bodyHash: JdSignature.bodyHash(body),
      timestamp: 1760000000,
      nonce: 'AbCdEfGhIjKlMnOpQrStUvWx',
    );
    expect(headers['X-JD-Key'], 'zgderkluz0');
    expect(
      headers['X-JD-Sign'],
      'deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7',
    );
  });

  test('已有完整凭据时不发起注册请求', () async {
    final adapter = FakeAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'))
      ..httpClientAdapter = adapter;
    final repo = _MemoryCredentials(
      const DeviceCredentials(deviceId: 'id', deviceSecret: 'secret'),
    );
    final clock = ApiV2Clock();
    dio.interceptors.add(
      SignatureInterceptor(credentialRepository: repo, clock: clock, dio: dio),
    );
    final service = DeviceRegistrationService(
      dio: dio,
      credentialRepository: repo,
      clock: clock,
    );

    final credentials = await service.ensureRegistered();

    expect(credentials.deviceId, 'id');
    expect(adapter.requests, isEmpty);
  });

  test('并发 ensureRegistered 只发起一次注册请求', () async {
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.devices, _registrationSuccess())
      ..responseDelay = const Duration(milliseconds: 20);
    final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'))
      ..httpClientAdapter = adapter;
    final repo = _MemoryCredentials();
    final clock = ApiV2Clock();
    dio.interceptors.add(
      SignatureInterceptor(
        credentialRepository: repo,
        clock: clock,
        registrationService: _registrationService(dio, repo, clock),
        dio: dio,
      ),
    );
    final service = _registrationService(dio, repo, clock);

    final results = await Future.wait([
      service.ensureRegistered(),
      service.ensureRegistered(),
      service.ensureRegistered(),
    ]);

    expect(adapter.requests, hasLength(1));
    expect(results.map((e) => e.deviceId).toSet(), hasLength(1));
  });

  test('启动先注册设备并持久化，再请求 startup', () async {
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.devices, _registrationSuccess())
      ..enqueue(Endpoints.startup, {
        'success': 1,
        'data': {'backup_domains_data': 'ciphertext'},
      });
    final store = InMemorySecureValueStore();
    final repo = SecureDeviceCredentialRepository(store);
    final clock = ApiV2Clock(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    final client = StartupApiClient.create(
      credentialRepository: repo,
      clock: clock,
    )..setAdapterForTest(adapter);

    final result = await client.fetchStartup();
    // fetchStartup 本身不发注册；ensureDeviceRegistered 才触发
    expect(result.backupDomainsData, 'ciphertext');
    expect(adapter.requests.map((r) => r.path), [Endpoints.startup]);

    await client.ensureDeviceRegistered();
    expect(repo.read(), completion(isNotNull));

    // 换成仅注册 stub 的客户端验证完整顺序
    final adapter2 = FakeAdapter()
      ..enqueue(Endpoints.devices, _registrationSuccess())
      ..enqueue(Endpoints.startup, {
        'success': 1,
        'data': {'backup_domains_data': 'ciphertext'},
      });
    final repo2 = SecureDeviceCredentialRepository(InMemorySecureValueStore());
    final startupApi = StartupApiClient.create(
      credentialRepository: repo2,
      clock: ApiV2Clock(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      ),
    )..setAdapterForTest(adapter2);
    final prefs = await SharedPreferences.getInstance();
    final domainManager = await DomainManager.load(prefs);
    final apiClient = ApiClient.forTest(
      dio: Dio(BaseOptions(baseUrl: domainManager.currentUrl)),
      domainManager: domainManager,
    );
    final provider = StartupProvider.create(
      startupApi: startupApi,
      apiClient: apiClient,
      domainManager: domainManager,
      decoder: (_) => const BackupDomains(apiDomains: ['https://new.example']),
    );

    expect(await provider.load(), isTrue);
    expect(adapter2.requests.map((r) => r.path).toList(), [
      Endpoints.devices,
      Endpoints.startup,
    ]);
    expect(adapter2.requests.first.headers['X-JD-Key'], 'zgderkluz0');
    expect(adapter2.requests.first.headers['X-JD-Device'], isNull);
    final saved = await repo2.read();
    expect(saved?.deviceId, 'zgderkluz0.abcdefghijklmnopqrstuvwx');
    final startupHeaders = adapter2.requests.last.headers;
    expect(startupHeaders['X-JD-Device'], saved?.deviceId);
    expect(startupHeaders['X-JD-Key'], isNull);
    expect(startupHeaders['jdsignature'], isNull);
  });

  test('已有凭据时启动跳过注册直接请求 startup', () async {
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.startup, {
        'success': 1,
        'data': {'backup_domains_data': 'ciphertext'},
      });
    final repo = _MemoryCredentials(
      const DeviceCredentials(deviceId: 'id-1', deviceSecret: 'secret-1'),
    );
    final client = StartupApiClient.create(
      credentialRepository: repo,
      clock: ApiV2Clock(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      ),
    )..setAdapterForTest(adapter);

    await client.ensureDeviceRegistered();
    await client.fetchStartup();

    expect(adapter.requests.map((r) => r.path), [Endpoints.startup]);
  });

  test('注册失败时不继续请求 startup', () async {
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.devices, {
        'success': 0,
        'action': 'InvalidAppKey',
        'message': '无效的 AppKey',
      });
    final repo = _MemoryCredentials();
    final client = StartupApiClient.create(
      credentialRepository: repo,
      clock: ApiV2Clock(),
    )..setAdapterForTest(adapter);
    final prefs = await SharedPreferences.getInstance();
    final domainManager = await DomainManager.load(prefs);
    final apiClient = ApiClient.forTest(
      dio: Dio(BaseOptions(baseUrl: domainManager.currentUrl)),
      domainManager: domainManager,
    );
    final provider = StartupProvider.create(
      startupApi: client,
      apiClient: apiClient,
      domainManager: domainManager,
      decoder: (_) => const BackupDomains(apiDomains: ['https://new.example']),
    );

    final ok = await provider.load();

    expect(ok, isFalse);
    expect(provider.status, StartupStatus.failure);
    expect(provider.lastErrorRetryable, isFalse);
    expect(adapter.requests.map((r) => r.path), [Endpoints.devices]);
  });

  test('注册连接错误时可轮换候选域名重试', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.baseUrl: 'https://a.example',
      StorageKeys.apiDomains: ['https://a.example', 'https://b.example'],
    });
    final repo = _MemoryCredentials();
    // 用自定义适配器按 host 制造连接失败
    final gated = _HostGatedRegistrationAdapter();
    final client = StartupApiClient.create(
      credentialRepository: repo,
      clock: ApiV2Clock(),
    )..setAdapterForTest(gated);
    final prefs = await SharedPreferences.getInstance();
    final domainManager = await DomainManager.load(prefs);
    final apiClient = ApiClient.forTest(
      dio: Dio(BaseOptions(baseUrl: domainManager.currentUrl)),
      domainManager: domainManager,
    );
    final provider = StartupProvider.create(
      startupApi: client,
      apiClient: apiClient,
      domainManager: domainManager,
      decoder: (_) => const BackupDomains(apiDomains: ['https://new.example']),
    );

    final ok = await provider.load();

    expect(ok, isTrue);
    expect(
      gated.requests.map((u) => '${u.host}${u.path}').toList(),
      containsAllInOrder([
        'a.example/api/v2/devices',
        'b.example/api/v2/devices',
        'b.example/api/v1/startup',
      ]),
    );
    expect(repo.credentials?.deviceId, 'zgderkluz0.abcdefghijklmnopqrstuvwx');
  });
}

/// 在 a.example 上设备注册连接失败，其余成功。
class _HostGatedRegistrationAdapter implements HttpClientAdapter {
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final uri = options.uri;
    requests.add(uri);
    if (options.path == Endpoints.devices && uri.host == 'a.example') {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection reset by peer',
      );
    }
    final Map<String, dynamic> payload;
    if (options.path == Endpoints.devices) {
      payload = _registrationSuccess();
    } else {
      payload = {
        'success': 1,
        'data': {'backup_domains_data': 'ciphertext'},
      };
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {
    requests.clear();
  }
}

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/interceptors/signature_interceptor.dart';
import 'package:jade/core/network/interceptors/auth_interceptor.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/signature.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
import 'package:jade/core/storage/testing/in_memory_secure_store.dart';

class _FakeAuth implements TokenProvider {
  @override
  String? token;
  _FakeAuth([this.token]);
}

class _MemoryCredentials implements DeviceCredentialRepository {
  _MemoryCredentials([this.credentials]);

  DeviceCredentials? credentials;

  @override
  DeviceCredentials? get cachedCredentials => credentials;

  @override
  Future<void> clear() async {
    credentials = null;
  }

  @override
  Future<DeviceCredentials?> read() async => credentials;

  @override
  Future<void> save(DeviceCredentials value) async {
    credentials = value;
  }
}

void main() {
  test('SignatureInterceptor 注入 V2 业务签名头与语言头', () async {
    final repo = _MemoryCredentials(
      const DeviceCredentials(
        deviceId: 'zgderkluz0.test',
        deviceSecret:
            'ssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssss',
      ),
    );
    final ic = SignatureInterceptor(
      credentialRepository: repo,
      clock: ApiV2Clock(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      ),
      dio: Dio(BaseOptions(baseUrl: 'https://jdforrepam.com')),
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'))
      ..httpClientAdapter = FakeAdapter();
    dio.interceptors.add(ic);
    final adapter = dio.httpClientAdapter as FakeAdapter;
    adapter.enqueue('/api/v1/x', {'success': 1, 'data': {}});
    await dio.get('/api/v1/x');
    final requestOptions = adapter.requests.single;
    expect(requestOptions.headers['X-JD-Device'], 'zgderkluz0.test');
    expect(requestOptions.headers['X-JD-Ts'], '1760000000');
    expect(
      RegExp(
        r'^[A-Za-z0-9]{24}$',
      ).hasMatch(requestOptions.headers['X-JD-Nonce'] as String),
      isTrue,
    );
    expect(
      RegExp(
        r'^[0-9a-f]{64}$',
      ).hasMatch(requestOptions.headers['X-JD-Sign'] as String),
      isTrue,
    );
    expect(requestOptions.headers['jdsignature'], isNull);
    expect(requestOptions.headers['X-JD-Key'], isNull);
    expect(requestOptions.headers['accept-language'], 'zh-CN');
    expect(requestOptions.headers['connection'], 'keep-alive');
  });

  test('AuthInterceptor 无 token 时不注入 Authorization', () {
    final ic = AuthInterceptor(_FakeAuth(null));
    final opts = RequestOptions(path: '/api/v1/x');
    ic.onRequest(opts, RequestInterceptorHandler());
    expect(opts.headers['authorization'], isNull);
  });

  test('AuthInterceptor 有 token 时注入 Bearer', () {
    final ic = AuthInterceptor(_FakeAuth('abc.def.ghi'));
    final opts = RequestOptions(path: '/api/v1/x');
    ic.onRequest(opts, RequestInterceptorHandler());
    expect(opts.headers['authorization'], 'Bearer abc.def.ghi');
  });

  test('SecureDeviceCredentialRepository 成对读写并支持缺失降级', () async {
    final store = InMemorySecureValueStore();
    final repo = SecureDeviceCredentialRepository(store);
    expect(await repo.read(), isNull);
    await repo.save(
      const DeviceCredentials(deviceId: 'id-1', deviceSecret: 'secret-1'),
    );
    final fresh = SecureDeviceCredentialRepository(store);
    final loaded = await fresh.read();
    expect(loaded?.deviceId, 'id-1');
    expect(loaded?.deviceSecret, 'secret-1');
    await fresh.clear();
    expect(await fresh.read(), isNull);
  });
}

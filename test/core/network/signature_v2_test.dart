import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/api_client.dart';
import 'package:jade/core/network/api_exception.dart';
import 'package:jade/core/network/api_v2_request_context.dart';
import 'package:jade/core/network/device_credentials.dart';
import 'package:jade/core/network/device_registration_service.dart';
import 'package:jade/core/network/endpoints.dart';
import 'package:jade/core/network/interceptors/response_interceptor.dart';
import 'package:jade/core/network/interceptors/signature_interceptor.dart';
import 'package:jade/core/network/signature.dart';
import 'package:jade/core/network/testing/fake_adapter.dart';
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

const _deviceId = 'zgderkluz0.exampleDeviceId0123456789';
const _deviceSecret =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

({Dio dio, FakeAdapter adapter, _MemoryCredentials repo, ApiV2Clock clock})
_buildDio({
  DeviceCredentials? credentials = const DeviceCredentials(
    deviceId: _deviceId,
    deviceSecret: _deviceSecret,
  ),
  DateTime Function()? now,
  List<Interceptor> interceptors = const [],
}) {
  final adapter = FakeAdapter();
  final dio = Dio(BaseOptions(baseUrl: 'https://jdforrepam.com'))
    ..httpClientAdapter = adapter;
  final repo = _MemoryCredentials(credentials);
  final clock = ApiV2Clock(now: now);
  final registration = DeviceRegistrationService(
    dio: dio,
    credentialRepository: repo,
    clock: clock,
  );
  dio.interceptors.add(
    SignatureInterceptor(
      credentialRepository: repo,
      clock: clock,
      registrationService: registration,
      dio: dio,
    ),
  );
  dio.interceptors.addAll(interceptors);
  dio.interceptors.add(ResponseInterceptor(onAuthError: () {}));
  return (dio: dio, adapter: adapter, repo: repo, clock: clock);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('业务 GET 请求头符合文档向量（确定性时间）', () async {
    final subject = _buildDio(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    subject.adapter.enqueue(Endpoints.startup, {'success': 1, 'data': {}});

    await subject.dio.get(
      Endpoints.startup,
      queryParameters: const {
        'last_ad_id': '',
        'platform': 'android',
        'app_channel': 'official',
        'app_version': 'official',
        'app_version_number': '1.9.44',
      },
    );

    final request = subject.adapter.requests.single;
    expect(request.headers['X-JD-Device'], _deviceId);
    expect(request.headers['X-JD-Ts'], '1760000000');
    expect(request.headers['X-JD-Key'], isNull);
    expect(request.headers['jdsignature'], isNull);
    final uri = request.uri;
    expect(uri.path, '/api/v1/startup');
    expect(
      uri.query,
      'last_ad_id=&platform=android&app_channel=official'
      '&app_version=official&app_version_number=1.9.44',
    );
    final nonce = request.headers['X-JD-Nonce'] as String;
    final expected = JdSignature.hmacSign(
      _deviceSecret,
      JdSignature.canonical(
        method: 'GET',
        path: uri.path,
        query: uri.query,
        bodyHash: JdSignature.emptyBodyHash,
        timestamp: 1760000000,
        nonce: nonce,
        deviceOrKey: _deviceId,
      ),
    );
    expect(request.headers['X-JD-Sign'], expected);
  });

  test('业务 POST JSON 请求按实际发送字节签名', () async {
    final subject = _buildDio(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    subject.adapter.enqueue('/api/v1/movies/m1/reviews', {
      'success': 1,
      'data': {},
    });

    await subject.dio.post(
      '/api/v1/movies/m1/reviews',
      data: {'status': 'watched', 'score': 5, 'content': '看完了'},
    );

    final request = subject.adapter.requests.single;
    final nonce = request.headers['X-JD-Nonce'] as String;
    final bodyHash = JdSignature.bodyHash(request.data);
    expect(
      bodyHash,
      JdSignature.bodyHash({'status': 'watched', 'score': 5, 'content': '看完了'}),
    );
    final expected = JdSignature.hmacSign(
      _deviceSecret,
      JdSignature.canonical(
        method: 'POST',
        path: request.uri.path,
        query: '',
        bodyHash: bodyHash,
        timestamp: 1760000000,
        nonce: nonce,
        deviceOrKey: _deviceId,
      ),
    );
    expect(request.headers['X-JD-Sign'], expected);
  });

  test('FormData 请求 BODY_HASH 为 UNSIGNED 且签名正确', () async {
    final subject = _buildDio(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    subject.adapter.enqueue(Endpoints.sessions, {
      'success': 1,
      'data': {'token': 't'},
    });

    await subject.dio.post(
      Endpoints.sessions,
      data: FormData.fromMap({'username': 'u', 'password': 'p'}),
    );

    final request = subject.adapter.requests.single;
    final nonce = request.headers['X-JD-Nonce'] as String;
    final expected = JdSignature.hmacSign(
      _deviceSecret,
      JdSignature.canonical(
        method: 'POST',
        path: request.uri.path,
        query: '',
        bodyHash: 'UNSIGNED',
        timestamp: 1760000000,
        nonce: nonce,
        deviceOrKey: _deviceId,
      ),
    );
    expect(request.headers['X-JD-Sign'], expected);
  });

  test('query 编码（中文/空格）与真实 URI 一致', () async {
    final subject = _buildDio(
      now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
    );
    subject.adapter.enqueue('/api/v2/search', {'success': 1, 'data': {}});

    await subject.dio.get(
      '/api/v2/search',
      queryParameters: {'q': '中文 测试', 'type': 'movie'},
    );

    final request = subject.adapter.requests.single;
    final nonce = request.headers['X-JD-Nonce'] as String;
    final expected = JdSignature.hmacSign(
      _deviceSecret,
      JdSignature.canonical(
        method: 'GET',
        path: request.uri.path,
        query: request.uri.query,
        bodyHash: JdSignature.emptyBodyHash,
        timestamp: 1760000000,
        nonce: nonce,
        deviceOrKey: _deviceId,
      ),
    );
    expect(request.headers['X-JD-Sign'], expected);
  });

  test('无设备凭据的业务请求不注入 V2 头也不回退 V1', () async {
    final subject = _buildDio(credentials: null);
    subject.adapter.enqueue('/api/v1/movies/recommend', {
      'success': 1,
      'data': {},
    });

    await subject.dio.get('/api/v1/movies/recommend');

    final request = subject.adapter.requests.single;
    expect(request.headers['jdsignature'], isNull);
    expect(request.headers['X-JD-Device'], isNull);
    expect(request.headers['X-JD-Sign'], isNull);
  });

  group('签名错误重试', () {
    test('ClockSkew 更新时钟偏移并重试一次', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence('/api/v1/x', [
        {
          'success': 0,
          'action': 'ClockSkew',
          'data': {'server_time': 1760000250},
        },
        {
          'success': 1,
          'data': {'ok': true},
        },
      ]);

      final response = await subject.dio.get('/api/v1/x');

      expect(response.data, {'ok': true});
      expect(subject.adapter.requests, hasLength(2));
      final first = subject.adapter.requests[0];
      final second = subject.adapter.requests[1];
      expect(first.headers['X-JD-Ts'], '1760000000');
      expect(second.headers['X-JD-Ts'], '1760000250');
      expect(subject.clock.offsetSeconds, 250);
      expect(
        second.headers['X-JD-Nonce'] != first.headers['X-JD-Nonce'],
        isTrue,
      );
      expect(second.extra[ApiV2RequestContext.retryMarkerKey], isTrue);
    });

    test('DeviceExpired 清除凭据、重新注册并重试一次', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence('/api/v1/x', [
        {'success': 0, 'action': 'DeviceExpired'},
        {
          'success': 1,
          'data': {'ok': true},
        },
      ]);
      subject.adapter.enqueue(Endpoints.devices, {
        'success': 1,
        'data': {
          'device_id': 'zgderkluz0.newdevice0123456789abc',
          'device_secret':
              'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210',
          'server_time': 1760000000,
        },
      });

      final response = await subject.dio.get('/api/v1/x');

      expect(response.data, {'ok': true});
      final paths = subject.adapter.requests.map((r) => r.path).toList();
      expect(paths, ['/api/v1/x', Endpoints.devices, '/api/v1/x']);
      expect(subject.repo.clearCalls, 1);
      expect(
        subject.repo.credentials?.deviceId,
        'zgderkluz0.newdevice0123456789abc',
      );
      final retried = subject.adapter.requests.last;
      expect(
        retried.headers['X-JD-Device'],
        'zgderkluz0.newdevice0123456789abc',
      );
      expect(retried.headers['X-JD-Sign'], isNot(contains('old')));
    });

    test('InvalidSignature 在已有凭据时同样刷新设备并重试一次', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence('/api/v1/x', [
        {'success': 0, 'action': 'InvalidSignature'},
        {
          'success': 1,
          'data': {'ok': true},
        },
      ]);
      subject.adapter.enqueue(Endpoints.devices, {
        'success': 1,
        'data': {
          'device_id': 'zgderkluz0.refreshed0123456789abc',
          'device_secret':
              '1111111111111111111111111111111111111111111111111111111111111111',
          'server_time': 1760000000,
        },
      });

      final response = await subject.dio.get('/api/v1/x');

      expect(response.data, {'ok': true});
      expect(subject.repo.clearCalls, 1);
      expect(
        subject.repo.credentials?.deviceId,
        'zgderkluz0.refreshed0123456789abc',
      );
    });

    test('重试后仍为签名错误时只重试一次并抛出', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence('/api/v1/x', [
        {
          'success': 0,
          'action': 'ClockSkew',
          'data': {'server_time': 1760000001},
        },
        {
          'success': 0,
          'action': 'ClockSkew',
          'data': {'server_time': 1760000002},
        },
      ]);

      await expectLater(
        subject.dio.get('/api/v1/x'),
        throwsA(isA<DioException>()),
      );

      expect(subject.adapter.requests, hasLength(2));
    });

    test('InvalidAppKey 不触发设备清除与重注册', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueue('/api/v1/x', {
        'success': 0,
        'action': 'InvalidAppKey',
        'message': '无效 AppKey',
      });

      await expectLater(
        subject.dio.get('/api/v1/x'),
        throwsA(isA<DioException>()),
      );

      expect(subject.adapter.requests, hasLength(1));
      expect(subject.repo.clearCalls, 0);
      expect(subject.repo.credentials?.deviceId, _deviceId);
    });

    test('FormData 业务请求重试时可克隆已 finalize 的请求体', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence(Endpoints.sessions, [
        {
          'success': 0,
          'action': 'ClockSkew',
          'data': {'server_time': 1760000005},
        },
        {
          'success': 1,
          'data': {'token': 't'},
        },
      ]);

      final response = await subject.dio.post(
        Endpoints.sessions,
        data: FormData.fromMap({'username': 'u', 'password': 'p'}),
      );

      expect(response.data, {'token': 't'});
      expect(subject.adapter.requests, hasLength(2));
    });

    test('Responses 经 ResponseInterceptor 后重试成功', () async {
      final subject = _buildDio(
        now: () => DateTime.fromMillisecondsSinceEpoch(1760000000 * 1000),
      );
      subject.adapter.enqueueSequence('/api/v1/x', [
        {
          'success': 0,
          'action': 'ClockSkew',
          'data': {'server_time': 1760000003},
        },
        {
          'success': 1,
          'data': {'ok': true},
        },
      ]);

      final response = await subject.dio.get('/api/v1/x');

      expect(response.data, {'ok': true});
      expect(subject.adapter.requests, hasLength(2));
    });
  });

  test('ApiClient.create 装配 V2 签名拦截器并移除 V1', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = await ApiClient.create(
      prefs: prefs,
      tokenProvider: _NullTokenProvider(),
      onAuthError: () {},
    );
    final adapter = FakeAdapter()
      ..enqueue(Endpoints.moviesRecommend, {'success': 1, 'data': {}});
    api.setAdapterForTest(adapter);
    await api.get(Endpoints.moviesRecommend);
    expect(adapter.requests.single.headers['jdsignature'], isNull);
  });

  test('签名错误 action 常量完整', () {
    expect(ApiErrorActions.clockSkew, 'ClockSkew');
    expect(ApiErrorActions.deviceExpired, 'DeviceExpired');
    expect(ApiErrorActions.invalidAppKey, 'InvalidAppKey');
  });
}

class _NullTokenProvider implements TokenProvider {
  @override
  String? get token => null;
}

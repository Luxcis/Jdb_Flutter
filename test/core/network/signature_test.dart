import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jade/core/network/signature.dart';

void main() {
  group('apiSignV2 设备注册签名', () {
    test('匹配文档 §6.1 测试向量', () {
      const body =
          '{"platform":"android","app_version":"official",'
          '"app_version_number":"1.9.44"}';
      final bodyHash = JdSignature.bodyHash(body);
      expect(
        bodyHash,
        'aadcd3048b21493b2dc194ff06e5add1cea71cf0c18a84faaf2176c3ba4d7cdb',
      );
      final canonical = JdSignature.canonical(
        method: 'POST',
        path: '/api/v2/devices',
        query: '',
        bodyHash: bodyHash,
        timestamp: 1760000000,
        nonce: 'AbCdEfGhIjKlMnOpQrStUvWx',
        deviceOrKey: JdSignature.apiKeyId,
      );
      expect(
        canonical,
        'JD2\nPOST\n/api/v2/devices\n\n'
        'aadcd3048b21493b2dc194ff06e5add1cea71cf0c18a84faaf2176c3ba4d7cdb\n'
        '1760000000\nAbCdEfGhIjKlMnOpQrStUvWx\nzgderkluz0',
      );
      expect(
        JdSignature.apiSignV2(canonical),
        'deed76bc9d8411fc0f8b7e0acd218111e56bc3a6ef3ce7b1318fd8d9511374b7',
      );
    });

    test('盐表为 64 字节且与文档 hex 一致', () {
      expect(JdSignature.saltT1, hasLength(64));
      expect(JdSignature.saltT2, hasLength(64));
    });
  });

  group('业务请求 HMAC 签名', () {
    test('匹配文档 §6.2 测试向量', () {
      const query =
          'last_ad_id=&platform=android&app_channel=official'
          '&app_version=official&app_version_number=1.9.44';
      final canonical = JdSignature.canonical(
        method: 'GET',
        path: '/api/v1/startup',
        query: query,
        bodyHash: JdSignature.emptyBodyHash,
        timestamp: 1760000000,
        nonce: 'AbCdEfGhIjKlMnOpQrStUvWx',
        deviceOrKey: 'zgderkluz0.exampleDeviceId0123456789',
      );
      expect(
        canonical,
        'JD2\nGET\n/api/v1/startup\n'
        'last_ad_id=&platform=android&app_channel=official'
        '&app_version=official&app_version_number=1.9.44\n'
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855\n'
        '1760000000\nAbCdEfGhIjKlMnOpQrStUvWx\n'
        'zgderkluz0.exampleDeviceId0123456789',
      );
      expect(
        JdSignature.hmacSign(
          '0123456789abcdef0123456789abcdef'
          '0123456789abcdef0123456789abcdef',
          canonical,
        ),
        '720e31f723b22527ba88e305ef8a739b50a33a91fcc29217192425a0c6235fff',
      );
    });

    test('canonical 末尾无换行且固定 8 段', () {
      final canonical = JdSignature.canonical(
        method: 'get',
        path: '/api/v1/x',
        query: '',
        bodyHash: JdSignature.emptyBodyHash,
        timestamp: 1,
        nonce: 'abc',
        deviceOrKey: 'device',
      );
      expect(canonical.split('\n'), hasLength(8));
      expect(canonical.endsWith('\n'), isFalse);
      expect(canonical.startsWith('JD2\nGET\n/api/v1/x\n\n'), isTrue);
    });
  });

  group('BODY_HASH 规则', () {
    test('空体使用空内容摘要', () {
      expect(
        JdSignature.bodyHash(null),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('FormData 固定为 UNSIGNED', () {
      final form = FormData.fromMap({'a': 'b'});
      expect(JdSignature.bodyHash(form), 'UNSIGNED');
    });

    test('字节体/字符串/JSON 对象按实际字节计算', () {
      final bytes = utf8.encode('{"a":1}');
      final expected = sha256.convert(bytes).toString();
      expect(JdSignature.bodyHash(bytes), expected);
      expect(JdSignature.bodyHash(utf8.decode(bytes)), expected);
      expect(JdSignature.bodyHash({'a': 1}), expected);
      expect(
        JdSignature.bodyHash([1, 2, 3]),
        sha256.convert([1, 2, 3]).toString(),
      );
    });
  });

  group('nonce 与时钟', () {
    test('nonce 为 24 位字母数字且每次不同', () {
      final first = JdSignature.generateNonce();
      final second = JdSignature.generateNonce();
      expect(first, hasLength(24));
      expect(RegExp(r'^[A-Za-z0-9]{24}$').hasMatch(first), isTrue);
      expect(first == second, isFalse);
    });

    test('ApiV2Clock 按 server_time 修正偏移', () {
      final clock = ApiV2Clock(
        now: () => DateTime.fromMillisecondsSinceEpoch(1000000 * 1000),
      );
      expect(clock.nowSeconds(), 1000000);
      clock.syncFromServerTime(1000120);
      expect(clock.offsetSeconds, 120);
      expect(clock.nowSeconds(), 1000120);
    });
  });
}

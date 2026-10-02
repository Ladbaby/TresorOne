import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/config_service.dart';

void main() {
  test(
    'proxy key patch snapshots its draft and exposes immutable keys',
    () async {
      final draft = ['first-key'];
      final patch = RuntimeConfigPatch(proxyApiKeys: draft);
      draft
        ..clear()
        ..add('later-key');
      expect(
        () => patch.proxyApiKeys!.add('injected-key'),
        throwsUnsupportedError,
      );
      var writes = 0;
      final service = ConfigService(
        ApiClient(
          baseUrl: 'http://localhost:9000',
          client: MockClient((request) async {
            writes++;
            expect(request.method, 'PUT');
            expect(request.url.path, '/api/config');
            expect(jsonDecode(request.body), {
              'proxy_api_keys': ['first-key'],
            });
            return http.Response(
              '{"proxy_mode":"auto","proxy_api_keys":["***"]}',
              200,
            );
          }),
        ),
      );
      await service.patch(patch);
      expect(writes, 1);
      expect(patch.proxyApiKeys, ['first-key']);
    },
  );

  test('empty and invalid config patches never issue HTTP', () async {
    var writes = 0;
    final service = ConfigService(
      ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((request) async {
          writes++;
          return http.Response('{}', 200);
        }),
      ),
    );
    for (final patch in [
      RuntimeConfigPatch(),
      RuntimeConfigPatch(bindAddr: 'https://host:9000'),
      RuntimeConfigPatch(proxyMode: 'invalid', capturePayloads: false),
      RuntimeConfigPatch(logLevel: 'invalid', retryOnEmpty: false),
      RuntimeConfigPatch(defaultTab: 'invalid', proxyApiKeys: []),
    ]) {
      await expectLater(service.patch(patch), throwsArgumentError);
      expect(writes, 0);
    }
  });

  test(
    'listening host and port validation accepts IPv4 IPv6 and wildcards',
    () {
      for (final address in [
        '127.0.0.1:11510',
        'localhost:80',
        '[::1]:443',
        '[2001:db8::1]:65535',
        '0.0.0.0:9000',
        '[::]:9000',
        ':9000',
      ]) {
        expect(validateBindAddress(address), isNull, reason: address);
      }
      for (final address in [
        '',
        'https://host:9000',
        '::1:9000',
        '[host]:9000',
        'host:0',
        'host:65536',
        'host:abc',
        'host name:9000',
        'host:9000/path',
      ]) {
        expect(validateBindAddress(address), isNotNull, reason: address);
      }
      expect(RuntimeConfigPatch(bindAddr: '').toJson(), {'bind_addr': ''});
    },
  );

  test(
    'bind write is scoped, read back and does not change client URL',
    () async {
      final client = ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((request) async {
          expect(jsonDecode(request.body), {'bind_addr': '[::1]:11510'});
          return http.Response(
            '{"proxy_mode":"auto","bind_addr":"[::1]:11510"}',
            200,
          );
        }),
      );
      final config = await ConfigService(
        client,
      ).patch(RuntimeConfigPatch(bindAddr: '[::1]:11510'));
      expect(config.bindAddr, '[::1]:11510');
      expect(config.copyWith(capturePayloads: true).bindAddr, '[::1]:11510');
      expect(config.toJson()['bind_addr'], '[::1]:11510');
      expect(client.baseUrl, 'http://localhost:9000');
    },
  );

  test('invalid enum values fail client validation', () {
    for (final patch in [
      RuntimeConfigPatch(proxyMode: 'invalid'),
      RuntimeConfigPatch(logLevel: 'invalid'),
      RuntimeConfigPatch(defaultTab: 'invalid'),
    ]) {
      expect(patch.toJson, throwsArgumentError);
    }
  });

  test('patch sends only requested field, including explicit false', () async {
    final service = ConfigService(
      ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((request) async {
          expect(request.method, 'PUT');
          expect(request.url.path, '/api/config');
          expect(jsonDecode(request.body), {'capture_payloads': false});
          return http.Response(
            '{"proxy_mode":"auto","retry_on_empty":true}',
            200,
          );
        }),
      ),
    );
    final result = await service.patch(
      RuntimeConfigPatch(capturePayloads: false),
    );
    expect(result.retryOnEmpty, isTrue);
  });

  test(
    'absence, empty lists/password/tab and empty no-op strings are distinct',
    () {
      expect(RuntimeConfigPatch().toJson(), isEmpty);
      expect(
        RuntimeConfigPatch(
          proxyApiKeys: [],
          adminPassword: '',
          defaultTab: '',
          proxyMode: '',
          logLevel: '',
          retryOnEmpty: false,
        ).toJson(),
        {
          'proxy_api_keys': [],
          'admin_password': '',
          'default_tab': '',
          'proxy_mode': '',
          'log_level': '',
          'retry_on_empty': false,
        },
      );
    },
  );

  test('patch snapshots mutable key list before queuing', () {
    final keys = ['first'];
    final patch = RuntimeConfigPatch(proxyApiKeys: keys);
    keys.add('later');
    expect(patch.toJson(), {
      'proxy_api_keys': ['first'],
    });
  });

  test('empty patch is rejected without a request', () async {
    final service = ConfigService(
      ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((_) async {
          fail('empty patch should not send HTTP');
        }),
      ),
    );
    await expectLater(service.patch(RuntimeConfigPatch()), throwsArgumentError);
  });

  test('password changes and clear use only admin_password', () async {
    for (final password in ['changed', '']) {
      final service = ConfigService(
        ApiClient(
          baseUrl: 'http://localhost:9000',
          client: MockClient((request) async {
            expect(jsonDecode(request.body), {'admin_password': password});
            return http.Response('{"proxy_mode":"auto"}', 200);
          }),
        ),
      );
      await service.changeAdminPassword(password);
    }
  });

  test('server validation errors propagate', () async {
    final service = ConfigService(
      ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient(
          (_) async =>
              http.Response('{"error":"log_level must be a string"}', 400),
        ),
      ),
    );
    await expectLater(
      service.patch(RuntimeConfigPatch(logLevel: 'info')),
      throwsA(isA<Exception>()),
    );
  });
}

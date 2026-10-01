import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/config_service.dart';

void main() {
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

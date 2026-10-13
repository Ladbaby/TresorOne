import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/plugin_package_service.dart';

void main() {
  const inventory =
      '[{"id":"test","version":"1.0.0","description":"Test","active":true,"compatible":true,"executable":true}]';
  test('inventory booleans and optional diagnostic', () async {
    final service = PluginPackageService(
      ApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/plugin-packages');
          expect(request.headers['Authorization'], 'Bearer password');
          return http.Response(inventory, 200);
        }),
        baseUrl: 'http://daemon',
        token: 'password',
      ),
    );
    final packages = await service.list();
    expect(packages.single.executable, true);
    expect(packages.single.diagnostic, isNull);
  });
  test(
    'raw local JSON duplicate keys and whitespace are not normalized',
    () async {
      const raw =
          ' {"files":{"manifest.json":"first","manifest.json":"second"}} ';
      final service = PluginPackageService(
        ApiClient(
          client: MockClient((request) async {
            expect(request.url.path, '/api/plugin-packages/install');
            expect(request.body, raw);
            return http.Response(
              '{"id":"test","version":"1.0.0","api_version":2}',
              201,
            );
          }),
          baseUrl: 'http://daemon',
        ),
      );
      await service.install(raw);
    },
  );
  test('exact remote, enable and delete requests', () async {
    final bodies = <Map<String, dynamic>>[];
    final paths = <String>[];
    final service = PluginPackageService(
      ApiClient(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          paths.add(request.url.path);
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            request.url.path.endsWith('install-remote')
                ? '{"id":"test","version":"1.0.0"}'
                : '{"ok":true}',
            request.url.path.endsWith('install-remote') ? 201 : 200,
          );
        }),
        baseUrl: 'http://daemon',
      ),
    );
    await service.installRemote(url: 'https://example.com/bundle?token=secret');
    await service.setEnabled('test', '1.0.0', false);
    await service.delete('test', '1.0.0');
    expect(paths, [
      '/api/plugin-packages/install-remote',
      '/api/plugin-packages/enabled',
      '/api/plugin-packages/delete',
    ]);
    expect(bodies, [
      {'url': 'https://example.com/bundle?token=secret'},
      {'id': 'test', 'version': '1.0.0', 'enabled': false},
      {'id': 'test', 'version': '1.0.0'},
    ]);
  });
  for (final status in [400, 401, 404, 413, 415, 503]) {
    test('status $status retained; remote secrets redacted', () async {
      final service = PluginPackageService(
        ApiClient(
          client: MockClient(
            (_) async => http.Response(
              '{"error":"failed https://example.com/bundle?token=secret"}',
              status,
            ),
          ),
          baseUrl: 'http://daemon',
        ),
      );
      try {
        await service.installRemote(
          url: 'https://example.com/bundle?token=secret',
        );
        fail('Expected error');
      } on PluginPackageException catch (error) {
        expect(error.statusCode, status);
        expect(error.toString(), isNot(contains('secret')));
      }
    });
  }
  test('install timeout remains distinguishable', () async {
    final service = PluginPackageService(
      ApiClient(
        client: MockClient((_) => Completer<http.Response>().future),
        baseUrl: 'http://daemon',
      ),
      installTimeout: const Duration(milliseconds: 5),
    );
    await expectLater(
      service.install('{"files":{"manifest.json":"{}"}}'),
      throwsA(isA<TimeoutException>()),
    );
  });
  test('bundle and remote validation', () {
    for (final bundle in [
      '',
      '{}',
      '{"files":[]}',
      '{"files":{"x":2}}',
      '{"files":{},"extra":true}',
    ]) {
      expect(
        () => PluginPackageService.validateBundle(bundle),
        throwsFormatException,
      );
    }
    expect(
      () => PluginPackageService.validateBundle(
        '{"files":{"x":"${'x' * (8 * 1024 * 1024)}"}}',
      ),
      throwsFormatException,
    );
    for (final url in [
      'http://example.com/x',
      'https://user:pass@example.com/x',
      'https://example.com/x#frag',
      'https://',
    ]) {
      expect(
        () => PluginPackageService.validateRemote(url: url),
        throwsFormatException,
      );
    }
    expect(
      () => PluginPackageService.validateRemote(
        url: 'https://example.com',
        sha256: 'ABC',
      ),
      throwsFormatException,
    );
    expect(
      () => PluginPackageService.validateRemote(
        url: 'https://example.com',
        signature: base64Encode(List.filled(64, 1)),
      ),
      throwsFormatException,
    );
    expect(
      () => PluginPackageService.validateRemote(
        url: 'https://example.com',
        signature: base64Encode(List.filled(64, 1)),
        publicKey: base64Encode(List.filled(32, 2)),
      ),
      returnsNormally,
    );
  });
  test('raw and map request bodies mutually exclusive', () async {
    final api = ApiClient(
      client: MockClient((_) async => http.Response('{}', 200)),
      baseUrl: 'http://daemon',
    );
    await expectLater(
      api.post('/x', body: {}, rawJsonBody: '{}'),
      throwsArgumentError,
    );
  });
}

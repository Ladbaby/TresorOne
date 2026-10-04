import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/config_service.dart';

void main() {
  test(
    'real daemon config empty values and wrong types',
    () async {
      final binary = Platform.environment['TRESOR_TEST_BINARY']!;
      final directory = await Directory.systemTemp.createTemp(
        'config-contract-',
      );
      Process? process;
      final transport = http.Client();
      try {
        final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = socket.port;
        await socket.close();
        final address = '127.0.0.1:$port';
        // Authenticate every request with an unpredictable test-only password:
        // a port race must never let this test mutate an unrelated listener.
        final password = List.generate(
          32,
          (_) => Random.secure().nextInt(256),
        ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
        final headers = {
          'Authorization': 'Bearer $password',
          'Content-Type': 'application/json',
        };
        final config = File('${directory.path}/config.yaml');
        await config.writeAsString(
          'bind_addr: $address\nproxy_mode: none\nadmin_password: $password\n'
          'log_level: warn\ndefault_tab: aliases\n'
          'db_path: ${jsonEncode('${directory.path}/test.db')}\n',
        );
        process = await Process.start(binary, [
          'run',
          '--config',
          config.path,
        ], workingDirectory: directory.path);
        final output = <String>[];
        process.stdout.transform(utf8.decoder).listen(output.add);
        process.stderr.transform(utf8.decoder).listen(output.add);
        final uri = Uri.parse('http://$address/api/config');
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (true) {
          try {
            final response = await transport
                .get(uri)
                .timeout(const Duration(seconds: 1));
            if (response.statusCode == 401) {
              final authenticated = await transport
                  .get(uri, headers: headers)
                  .timeout(const Duration(seconds: 1));
              if (authenticated.statusCode == 200) break;
            }
          } catch (_) {}
          if (DateTime.now().isAfter(deadline)) {
            fail('Daemon startup failed: $output');
          }
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final service = ConfigService(
          ApiClient(
            client: transport,
            baseUrl: 'http://$address',
            token: password,
          ),
        );
        final baseline = await service.get();
        expect(baseline.defaultTab, 'aliases');
        final result = await service.patch(
          RuntimeConfigPatch(
            defaultTab: '',
            proxyMode: '',
            logLevel: '',
            bindAddr: '',
          ),
        );
        // Go omitempty omits the reset tab; the client decodes absence as null.
        expect(result.defaultTab, isNull);
        expect(result.proxyMode, baseline.proxyMode);
        expect(result.logLevel, baseline.logLevel);
        expect(result.bindAddr, baseline.bindAddr);
        for (final field in [
          'default_tab',
          'proxy_mode',
          'log_level',
          'bind_addr',
        ]) {
          final response = await transport.put(
            uri,
            headers: headers,
            body: jsonEncode({field: 42}),
          );
          expect(response.statusCode, 400, reason: field);
          expect(
            jsonDecode(response.body)['error'],
            contains('$field must be a string'),
          );
        }
        final confirmed = await service.get();
        expect(confirmed.defaultTab, isNull);
        expect(confirmed.proxyMode, baseline.proxyMode);
        expect(confirmed.logLevel, baseline.logLevel);
        expect(confirmed.bindAddr, baseline.bindAddr);
      } finally {
        transport.close();
        if (process != null) {
          process.kill();
          await process.exitCode.timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              process!.kill(ProcessSignal.sigkill);
              return -1;
            },
          );
        }
        await directory.delete(recursive: true);
      }
    },
    skip: Platform.environment['TRESOR_TEST_BINARY'] == null
        ? 'Set TRESOR_TEST_BINARY to run isolated real-daemon contract checks.'
        : false,
  );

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

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/local_mode_service.dart';
import 'package:tresor_one/services/alias_service.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/services/downstream_service.dart';
import 'package:tresor_one/services/daemon_version_service.dart';

// Explicit opt-in: no downloads, accounts, production config or token migration.
void main() {
  final binary = Platform.environment['TRESOR_TEST_BINARY'];
  final legacy = Platform.environment['TRESOR_LEGACY_TEST_BINARY'];
  test(
    'legacy SQLite and YAML migrate, write back and survive restart',
    () async {
      final temp = await Directory.systemTemp.createTemp('tresor-migration-');
      final reservation = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final port = reservation.port;
      await reservation.close();
      final config = File('${temp.path}/tresor_local.yaml');
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256),
      ).join();
      final client = http.Client();
      Process? process;
      final output = StringBuffer();
      Future<void> waitForWrite(String text) async {
        for (var i = 0; i < 100; i++) {
          if ((await config.readAsString()).contains(text)) return;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        fail('Daemon config write-back did not contain $text');
      }

      Future<void> stop() async {
        final running = process;
        process = null;
        if (running != null) {
          final exited = running.exitCode;
          if (Platform.isWindows) {
            final result = await Process.run('powershell.exe', [
              '-NoProfile',
              '-Command',
              'Stop-Process -Id ${running.pid} -Force -ErrorAction Stop',
            ]);
            expect(
              result.exitCode,
              0,
              reason: '${result.stdout} ${result.stderr}',
            );
          } else {
            running.kill(ProcessSignal.sigkill);
          }
          await exited.timeout(const Duration(seconds: 60));
        }
      }

      Future<void> start(String executable) async {
        process = await Process.start(executable, [
          'run',
          '--config',
          config.path,
        ], workingDirectory: temp.path);
        process!.stdout.transform(utf8.decoder).listen(output.write);
        process!.stderr.transform(utf8.decoder).listen(output.write);
        for (var i = 0; i < 100; i++) {
          try {
            final response = await client
                .get(
                  Uri.parse('http://127.0.0.1:$port/api/downstreams'),
                  headers: {'Authorization': 'Bearer $password'},
                )
                .timeout(const Duration(seconds: 1));
            if (response.statusCode == 200) return;
          } on Exception {
            /* Wait for listener. */
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        fail('Daemon not ready: $output');
      }

      final api = ApiClient(
        client: client,
        baseUrl: 'http://127.0.0.1:$port',
        token: password,
      );
      try {
        await config.writeAsString('''
bind_addr: 127.0.0.1:$port
admin_password: "$password"
db_path: ${jsonEncode('${temp.path}/tresor_local.db')}
downstreams:
  - id: legacy
    name: Original
    base_url: https://example.invalid
    api_key: legacy-test-key
    api_formats: [openai]
    output_model_ids: [legacy-model]
''');
        await start(legacy!);
        final version = await api.get('/api/version');
        expect(jsonDecode(version.body)['version'], 'v0.10.4');
        expect(
          (await api.put(
            '/api/downstreams/legacy',
            body: {'name': 'Persisted'},
          )).statusCode,
          200,
        );
        await waitForWrite('Persisted');
        await stop();
        final backup = await LocalModeService.backupManagedData(temp.path);
        expect(backup, isNotNull);
        final originalYaml = await File(
          '${backup!.path}/tresor_local.yaml',
        ).readAsBytes();
        final originalDb = await File(
          '${backup.path}/tresor_local.db',
        ).readAsBytes();
        expect(originalDb, isNotEmpty);
        await start(binary!);
        var response = await api.get(
          '/api/downstreams/legacy',
          queryParameters: {'reveal': '1'},
        );
        var data = jsonDecode(response.body) as Map<String, dynamic>;
        expect(data['name'], 'Persisted');
        expect(data['auth'], {'type': 'api_key', 'api_key': 'legacy-test-key'});
        expect(data['output_model_ids'], ['legacy-model']);
        expect(
          (await api.put(
            '/api/downstreams/legacy',
            body: {
              'is_enabled': false,
              'format_paths': {'openai': '/custom'},
            },
          )).statusCode,
          200,
        );
        // Changing a field forces daemon-owned SQLite -> YAML write-back.
        await waitForWrite('/custom');
        final yaml = await config.readAsString();
        expect(yaml, contains('auth:'));
        expect(yaml, contains('/custom'));
        await stop();
        await start(binary);
        response = await api.get(
          '/api/downstreams/legacy',
          queryParameters: {'reveal': '1'},
        );
        data = jsonDecode(response.body) as Map<String, dynamic>;
        expect(data['is_enabled'], false);
        expect(data['format_paths'], {'openai': '/custom'});
        expect(data['auth']['api_key'], 'legacy-test-key');
        expect(
          await File('${backup.path}/tresor_local.yaml').readAsBytes(),
          originalYaml,
        );
        expect(
          await File('${backup.path}/tresor_local.db').readAsBytes(),
          originalDb,
        );
      } finally {
        await stop();
        client.close();
        await temp.delete(recursive: true);
      }
    },
    skip: binary == null || legacy == null
        ? 'Set TRESOR_TEST_BINARY and TRESOR_LEGACY_TEST_BINARY (v0.10.4).'
        : false,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'real daemon package lifecycle persists deterministic API V2 packages',
    () async {
      final temp = await Directory.systemTemp.createTemp('tresor-packages-');
      final reservation = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final port = reservation.port;
      await reservation.close();
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final client = http.Client();
      Process? daemon;
      final output = StringBuffer();
      final base = 'http://127.0.0.1:$port';
      final headers = {
        'Authorization': 'Bearer $password',
        'Content-Type': 'application/json',
      };

      Future<void> stop() async {
        final running = daemon;
        daemon = null;
        if (running == null) return;
        if (Platform.isWindows) {
          final result = await Process.run('powershell.exe', [
            '-NoProfile',
            '-Command',
            'Stop-Process -Id ${running.pid} -Force -ErrorAction Stop',
          ]);
          expect(
            result.exitCode,
            0,
            reason: '${result.stdout} ${result.stderr}',
          );
        } else {
          running.kill(ProcessSignal.sigkill);
        }
        await running.exitCode.timeout(const Duration(seconds: 30));
      }

      Future<void> start() async {
        daemon = await Process.start(binary!, [
          'run',
          '--config',
          '${temp.path}/config.yaml',
        ], workingDirectory: temp.path);
        daemon!.stdout.transform(utf8.decoder).listen(output.write);
        daemon!.stderr.transform(utf8.decoder).listen(output.write);
        var ready = false;
        for (var attempt = 0; attempt < 100; attempt++) {
          try {
            final unauth = await client
                .get(Uri.parse('$base/api/health'))
                .timeout(const Duration(seconds: 1));
            final auth = await client
                .get(Uri.parse('$base/api/plugin-packages'), headers: headers)
                .timeout(const Duration(seconds: 1));
            if (unauth.statusCode == 200 && auth.statusCode == 200) {
              ready = true;
              break;
            }
          } on Exception {
            // Wait for the daemon listener.
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(ready, isTrue, reason: output.toString());
      }

      Future<http.Response> request(
        String method,
        String path, [
        Object? body,
      ]) {
        final uri = Uri.parse('$base$path');
        return switch (method) {
          'GET' => client.get(uri, headers: headers),
          'POST' => client.post(uri, headers: headers, body: jsonEncode(body)),
          _ => throw ArgumentError.value(method, 'method'),
        };
      }

      Map<String, dynamic> packageFiles(String version) => {
        'manifest.json': jsonEncode({
          'id': 'test/lifecycle',
          'version': version,
          'description': 'deterministic package lifecycle test',
          'api_version': 2,
          'entry': 'plugin.js',
          'requires': <String>[],
          'permissions': <String>[],
          'config_schema': {
            'type': 'object',
            'properties': <String, dynamic>{},
          },
        }),
        'plugin.js': 'module.exports = { request() {} };',
      };

      List<dynamic> inventory(http.Response response) =>
          jsonDecode(response.body) as List<dynamic>;

      try {
        await File('${temp.path}/config.yaml').writeAsString('''
bind_addr: 127.0.0.1:$port
admin_password: "$password"
db_path: ${jsonEncode('${temp.path}/isolated.db')}
plugin_cache_dir: ${jsonEncode('${temp.path}/plugin-cache')}
icon_cache_dir: ${jsonEncode('${temp.path}/icon-cache')}
''');
        await start();
        // Exercise the client credential path against the real modern daemon.
        final api = ApiClient(
          client: http.Client(),
          baseUrl: base,
          token: password,
        );
        try {
          expect((await DaemonVersionService(api).fetch()).version, isNotEmpty);
          final downstreams = DownstreamService(api);
          final created = await downstreams.create(
            Downstream(
              id: 'credential-regression',
              name: 'Credential regression',
              baseUrl: 'https://example.invalid/v1',
              auth: DownstreamAuth.apiKey('test-only-initial'),
              apiFormats: const ['openai'],
              createdAt: DateTime.now(),
            ),
          );
          expect(created.auth!.type, 'api_key');
          await downstreams.saveApiKey(created.id, 'test-only-replacement');
          final saved = await downstreams.get(created.id);
          expect(saved.auth!.type, 'api_key');
          expect(saved.toJson().containsKey('api_key'), isFalse);
          await downstreams.update(saved.copyWith(name: 'Renamed'));
          expect((await downstreams.get(created.id)).apiKey, saved.apiKey);
          await downstreams.saveApiKey(created.id, '');
          expect((await downstreams.get(created.id)).apiKey ?? '', isEmpty);
          await downstreams.delete(created.id);
        } finally {
          api.dispose();
        }
        final first = await request('POST', '/api/plugin-packages/install', {
          'files': packageFiles('1.0.0'),
        });
        expect(first.statusCode, 201, reason: first.body);
        expect(jsonDecode(first.body)['version'], '1.0.0');
        var packages = inventory(await request('GET', '/api/plugin-packages'));
        expect(packages, hasLength(1));
        expect(packages.single['active'], isTrue);
        expect(packages.single['compatible'], isTrue);
        expect(packages.single['executable'], isTrue);
        expect(packages.single['id'], 'test/lifecycle');
        expect(
          (jsonDecode((await request('GET', '/api/plugins')).body) as List),
          isNotEmpty,
        );

        final second = await request('POST', '/api/plugin-packages/install', {
          'files': packageFiles('2.0.0'),
        });
        expect(second.statusCode, 201, reason: second.body);
        packages = inventory(await request('GET', '/api/plugin-packages'));
        expect(packages, hasLength(2));
        expect(packages.where((p) => p['active'] == true), hasLength(1));
        expect(
          packages.singleWhere((p) => p['version'] == '2.0.0')['active'],
          true,
        );

        Future<void> setEnabled(String version, bool enabled) async {
          final response = await request(
            'POST',
            '/api/plugin-packages/enabled',
            {'id': 'test/lifecycle', 'version': version, 'enabled': enabled},
          );
          expect(response.statusCode, 200, reason: response.body);
        }

        await setEnabled('2.0.0', false);
        packages = inventory(await request('GET', '/api/plugin-packages'));
        expect(
          packages.singleWhere((p) => p['version'] == '2.0.0')['active'],
          false,
        );
        await setEnabled('2.0.0', true);
        packages = inventory(await request('GET', '/api/plugin-packages'));
        expect(
          packages.singleWhere((p) => p['version'] == '2.0.0')['active'],
          true,
        );

        await stop();
        await start();
        packages = inventory(await request('GET', '/api/plugin-packages'));
        expect(
          packages.map((p) => p['version']),
          containsAll(['1.0.0', '2.0.0']),
        );
        expect(
          packages.singleWhere((p) => p['version'] == '2.0.0')['active'],
          true,
        );

        for (final version in ['1.0.0', '2.0.0']) {
          final deleted = await request('POST', '/api/plugin-packages/delete', {
            'id': 'test/lifecycle',
            'version': version,
          });
          expect(deleted.statusCode, 200, reason: deleted.body);
        }
        expect(
          inventory(await request('GET', '/api/plugin-packages')),
          isEmpty,
        );
        expect(
          jsonDecode((await request('GET', '/api/plugins')).body),
          isEmpty,
        );
      } finally {
        await stop();
        client.close();
        // Keep the isolated fixture on disk for failure diagnosis; never touch user state.
      }
    },
    skip: binary == null
        ? 'Set TRESOR_TEST_BINARY to a compatible final package-lifecycle daemon binary.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'real daemon streaming decode metrics persist and honor capture settings',
    () async {
      final executable = binary;
      if (executable == null) return;
      final temp = await Directory.systemTemp.createTemp('tresor-decode-');
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final reservation = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final port = reservation.port;
      await reservation.close();
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final client = http.Client();
      final base = 'http://127.0.0.1:$port';
      final headers = {
        'Authorization': 'Bearer $password',
        'Content-Type': 'application/json',
      };
      Process? daemon;
      final output = StringBuffer();

      Future<http.Response> request(
        String method,
        String path, [
        Object? body,
      ]) {
        final uri = Uri.parse('$base$path');
        return switch (method) {
          'GET' => client.get(uri, headers: headers),
          'PUT' => client.put(uri, headers: headers, body: jsonEncode(body)),
          'POST' => client.post(uri, headers: headers, body: jsonEncode(body)),
          _ => throw ArgumentError.value(method, 'method'),
        };
      }

      Future<Map<String, dynamic>> stats() async =>
          jsonDecode((await request('GET', '/api/stats?range=today')).body)
              as Map<String, dynamic>;

      Future<void> stop() async {
        final running = daemon;
        daemon = null;
        if (running == null) return;
        if (Platform.isWindows) {
          final result = await Process.run('powershell.exe', [
            '-NoProfile',
            '-Command',
            'Stop-Process -Id ${running.pid} -Force -ErrorAction Stop',
          ]);
          expect(
            result.exitCode,
            0,
            reason: '${result.stdout} ${result.stderr}',
          );
        } else {
          running.kill(ProcessSignal.sigkill);
        }
        await running.exitCode.timeout(const Duration(seconds: 30));
      }

      try {
        upstream.listen((incoming) async {
          await utf8.decoder.bind(incoming).join();
          final response = incoming.response;
          response.statusCode = HttpStatus.ok;
          response.headers.set(
            HttpHeaders.contentTypeHeader,
            'text/event-stream',
          );
          response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
          // The format sniffer may consume an initial role-only event. Give
          // decode observation distinct content events with real wire spacing.
          response.write(
            'data: ${jsonEncode({
              'id': 'stream-test',
              'object': 'chat.completion.chunk',
              'model': 'test-model',
              'choices': [
                {
                  'index': 0,
                  'delta': {'role': 'assistant'},
                  'finish_reason': null,
                },
              ],
            })}\n\n',
          );
          await response.flush();
          for (final piece in ['first', 'second', 'third', 'fourth']) {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            response.write(
              'data: ${jsonEncode({
                'id': 'stream-test',
                'object': 'chat.completion.chunk',
                'model': 'test-model',
                'choices': [
                  {
                    'index': 0,
                    'delta': {'content': piece},
                    'finish_reason': null,
                  },
                ],
              })}\n\n',
            );
            await response.flush();
          }
          await Future<void>.delayed(const Duration(milliseconds: 200));
          response.write(
            'data: ${jsonEncode({
              'id': 'stream-test',
              'object': 'chat.completion.chunk',
              'model': 'test-model',
              'choices': [
                {'index': 0, 'delta': {}, 'finish_reason': 'stop'},
              ],
            })}\n\n',
          );
          response.write(
            'data: ${jsonEncode({
              'id': 'stream-test',
              'object': 'chat.completion.chunk',
              'model': 'test-model',
              'choices': [],
              'usage': {'prompt_tokens': 3, 'completion_tokens': 12, 'total_tokens': 15},
            })}\n\n',
          );
          response.write('data: [DONE]\n\n');
          await response.close();
        });
        await File('${temp.path}/config.yaml').writeAsString('''
      bind_addr: 127.0.0.1:$port
      admin_password: "$password"
      db_path: ${jsonEncode('${temp.path}/isolated.db')}
      plugin_cache_dir: ${jsonEncode('${temp.path}/plugins')}
      icon_cache_dir: ${jsonEncode('${temp.path}/icons')}
      capture_payloads: true
      downstreams:
        - id: upstream
          name: Upstream
          api_formats: [openai]
          base_url: http://127.0.0.1:${upstream.port}/v1
          auth: {type: api_key, api_key: test-only}
          output_model_ids: [test-model]
      ''');
        daemon = await Process.start(executable, [
          'run',
          '--config',
          '${temp.path}/config.yaml',
        ], workingDirectory: temp.path);
        daemon!.stdout.transform(utf8.decoder).listen(output.write);
        daemon!.stderr.transform(utf8.decoder).listen(output.write);
        var ready = false;
        for (var attempt = 0; attempt < 100; attempt++) {
          try {
            final response = await request(
              'GET',
              '/api/downstreams',
            ).timeout(const Duration(seconds: 1));
            if (response.statusCode == HttpStatus.ok) {
              ready = true;
              break;
            }
          } on Exception {
            // Wait for the isolated daemon listener.
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(ready, isTrue, reason: output.toString());

        final completion = await client
            .post(
              Uri.parse('$base/v1/chat/completions'),
              headers: headers,
              body: jsonEncode({
                'model': 'test-model',
                'stream': true,
                'stream_options': {'include_usage': true},
                'messages': [
                  {'role': 'user', 'content': 'decode check'},
                ],
              }),
            )
            .timeout(const Duration(seconds: 15));
        expect(completion.statusCode, HttpStatus.ok, reason: completion.body);

        final logsResponse = await request('GET', '/api/logs');
        expect(
          logsResponse.statusCode,
          HttpStatus.ok,
          reason: logsResponse.body,
        );
        final logs = jsonDecode(logsResponse.body) as List<dynamic>;
        expect(logs, isNotEmpty);
        final log = Map<String, dynamic>.from(logs.first as Map);
        final decodeTokens = log['decode_tokens'] as num?;
        final decodeDuration = log['decode_duration_ms'] as num?;
        final decodeRate = log['decode_tokens_per_second'] as num?;
        expect(decodeTokens, 12, reason: log.toString());
        expect(decodeDuration, isNotNull);
        expect(decodeDuration!.toDouble(), greaterThan(0));
        expect(decodeRate, isNotNull);
        expect(decodeRate!.toDouble(), greaterThan(0));
        expect(log['decode_unavailable_reason'], anyOf(isNull, ''));
        final id = log['id'];
        final inspectResponse = await request('GET', '/api/logs/$id/inspect');
        expect(
          inspectResponse.statusCode,
          HttpStatus.ok,
          reason: inspectResponse.body,
        );
        final inspect =
            jsonDecode(inspectResponse.body) as Map<String, dynamic>;
        expect(inspect['decode_tokens'], 12);
        expect(inspect['decode_duration_ms'], decodeDuration);
        expect(inspect['decode_tokens_per_second'], decodeRate);

        Map<String, dynamic> persistedStats = {};
        for (var attempt = 0; attempt < 50; attempt++) {
          persistedStats = await stats();
          final total = Map<String, dynamic>.from(
            persistedStats['total'] as Map,
          );
          if ((total['decode_request_count'] as num? ?? 0) > 0) break;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        final totalStats = Map<String, dynamic>.from(
          persistedStats['total'] as Map,
        );
        expect(totalStats['decode_tokens'], 12);
        expect(totalStats['decode_request_count'], 1);
        expect(totalStats['decode_duration_ms'], greaterThan(0));
        expect(
          totalStats['decode_tokens_per_second'],
          closeTo(decodeRate.toDouble(), 0.01),
        );
        final modelStats = (persistedStats['models'] as List).cast<Map>();
        final model = Map<String, dynamic>.from(modelStats.single);
        expect(model['model'], 'test-model');
        expect(model['decode_tokens'], 12);
        expect(model['decode_request_count'], 1);
        final providerStats = (persistedStats['providers'] as List).cast<Map>();
        final provider = Map<String, dynamic>.from(providerStats.single);
        expect(provider['downstream_id'], 'upstream');
        expect(provider['decode_tokens'], 12);
        expect(provider['decode_request_count'], 1);
        final series = (persistedStats['series'] as List).cast<Map>();
        expect(series, isNotEmpty);
        expect(
          series.fold<num>(
            0,
            (sum, point) => sum + ((point['decode_tokens'] as num?) ?? 0),
          ),
          12,
        );
        expect(
          series.fold<num>(
            0,
            (sum, point) => sum + ((point['decode_duration_ms'] as num?) ?? 0),
          ),
          greaterThan(0),
        );
        final ips = (persistedStats['ips'] as List).cast<Map>();
        expect(ips, isNotEmpty);
        for (final ip in ips) {
          expect(ip.containsKey('decode_tokens'), isFalse);
          expect(ip.containsKey('decode_duration_ms'), isFalse);
          expect(ip.containsKey('decode_tokens_per_second'), isFalse);
        }

        final configResponse = await request('GET', '/api/config');
        expect(
          configResponse.statusCode,
          HttpStatus.ok,
          reason: configResponse.body,
        );
        final config = Map<String, dynamic>.from(
          jsonDecode(configResponse.body) as Map,
        );
        config['capture_payloads'] = false;
        final putResponse = await request('PUT', '/api/config', config);
        expect(
          putResponse.statusCode,
          anyOf(HttpStatus.ok, HttpStatus.noContent),
          reason: putResponse.body,
        );
        final disabledCompletion = await client
            .post(
              Uri.parse('$base/v1/chat/completions'),
              headers: headers,
              body: jsonEncode({
                'model': 'test-model',
                'stream': true,
                'stream_options': {'include_usage': true},
                'messages': [
                  {'role': 'user', 'content': 'capture disabled check'},
                ],
              }),
            )
            .timeout(const Duration(seconds: 15));
        expect(
          disabledCompletion.statusCode,
          HttpStatus.ok,
          reason: disabledCompletion.body,
        );
        var disabledLog = <String, dynamic>{};
        for (var attempt = 0; attempt < 50; attempt++) {
          final latestLogs =
              jsonDecode((await request('GET', '/api/logs')).body)
                  as List<dynamic>;
          if (latestLogs.length >= 2) {
            disabledLog = Map<String, dynamic>.from(latestLogs.first as Map);
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(disabledLog['decode_unavailable_reason'], 'capture_disabled');
        final afterDisabled = await stats();
        final historicalTotal = Map<String, dynamic>.from(
          afterDisabled['total'] as Map,
        );
        expect(historicalTotal['decode_tokens'], 12);
        expect(historicalTotal['decode_request_count'], 1);
        expect(
          historicalTotal['decode_tokens_per_second'],
          closeTo(decodeRate.toDouble(), 0.01),
        );
      } finally {
        await stop();
        client.close();
        await upstream.close(force: true);
        // Preserve isolated temp files for failure diagnosis; never touch user state.
      }
    },
    skip: binary == null
        ? 'Set TRESOR_TEST_BINARY to a compatible daemon binary.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'real daemon routing precedence survives reorder and disabled targets',
    () async {
      final temp = await Directory.systemTemp.createTemp('tresor-routing-');
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final reservation = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final port = reservation.port;
      await reservation.close();
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final client = http.Client();
      Process? daemon;
      final output = StringBuffer();
      try {
        upstream.listen((request) async {
          final body =
              jsonDecode(await utf8.decoder.bind(request).join())
                  as Map<String, dynamic>;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'id': 'fake',
              'object': 'chat.completion',
              'created': 1,
              'model': body['model'],
              'choices': [
                {
                  'index': 0,
                  'message': {
                    'role': 'assistant',
                    'content': '${request.uri.path}:${body['model']}',
                  },
                  'finish_reason': 'stop',
                },
              ],
              'usage': {
                'prompt_tokens': 1,
                'completion_tokens': 1,
                'total_tokens': 2,
              },
            }),
          );
          await request.response.close();
        });
        final config = File('${temp.path}/config.yaml');
        await config.writeAsString('''
bind_addr: 127.0.0.1:$port
admin_password: "$password"
db_path: ${jsonEncode('${temp.path}/isolated.db')}
icon_cache_dir: ${jsonEncode('${temp.path}/icons')}
downstreams:
${['exact', 'direct', 'wild'].map((id) => '''  - id: $id
    name: $id
    api_formats: [openai]
    base_url: http://127.0.0.1:${upstream.port}/$id
    auth: {type: api_key, api_key: test-only}
    output_model_ids: [${id == 'direct' ? 'shared' : '$id-output'}]
''').join()}
aliases:
  - input_model_id: shared
    options:
      - id: exact-alias
        downstream_id: exact
        output_model_id: exact-output
  - input_model_id: ".*"
    is_regex: true
    options:
      - id: wild-alias
        downstream_id: wild
        output_model_id: wild-output
        is_regex: true
''');
        daemon = await Process.start(binary!, [
          'run',
          '--config',
          config.path,
        ], workingDirectory: temp.path);
        daemon.stdout.transform(utf8.decoder).listen(output.write);
        daemon.stderr.transform(utf8.decoder).listen(output.write);
        final base = 'http://127.0.0.1:$port';
        final headers = {
          'Authorization': 'Bearer $password',
          'Content-Type': 'application/json',
        };
        var ready = false;
        for (var attempt = 0; attempt < 100; attempt++) {
          try {
            final unauth = await client
                .get(Uri.parse('$base/api/downstreams'))
                .timeout(const Duration(seconds: 1));
            final auth = await client
                .get(Uri.parse('$base/api/downstreams'), headers: headers)
                .timeout(const Duration(seconds: 1));
            if (unauth.statusCode == 401 && auth.statusCode == 200) {
              ready = true;
              break;
            }
          } on Exception {
            /* Listener not ready yet. */
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(ready, isTrue, reason: output.toString());
        final api = ApiClient(client: client, baseUrl: base, token: password);
        final aliases = AliasService(api);
        Future<void> enabled(String id, bool value) async {
          final response = await api.put(
            '/api/downstreams/$id',
            body: {'is_enabled': value},
          );
          expect(response.statusCode, 200, reason: response.body);
        }

        Future<void> route(String model, String target, String resolved) async {
          final response = await client
              .post(
                Uri.parse('$base/v1/chat/completions'),
                headers: headers,
                body: jsonEncode({
                  'model': model,
                  'messages': [
                    {'role': 'user', 'content': 'hi'},
                  ],
                }),
              )
              .timeout(const Duration(seconds: 10));
          expect(response.statusCode, 200, reason: response.body);
          final json = jsonDecode(response.body) as Map<String, dynamic>;
          expect(
            json['choices'][0]['message']['content'],
            '/$target/v1/chat/completions:$resolved',
          );
        }

        for (final order in [
          ['.*', 'shared'],
          ['shared', '.*'],
        ]) {
          await aliases.reorderGroups(order);
          await route('shared', 'exact', 'exact-output');
          await route('unregistered', 'wild', 'wild-output');
          await enabled('exact', false);
          await route('shared', 'direct', 'shared');
          await enabled('direct', false);
          await route('shared', 'wild', 'wild-output');
          await enabled('wild', false);
          final absent = await client.post(
            Uri.parse('$base/v1/chat/completions'),
            headers: headers,
            body: jsonEncode({
              'model': 'shared',
              'messages': [
                {'role': 'user', 'content': 'hi'},
              ],
            }),
          );
          expect(absent.statusCode, 404, reason: absent.body);
          final groups = await aliases.listGroups();
          expect(
            groups.expand((g) => g.options).map((a) => a.id),
            containsAll(['exact-alias', 'wild-alias']),
          );
          await enabled('wild', true);
          await enabled('direct', true);
          await enabled('exact', true);
          await route('shared', 'exact', 'exact-output');
        }
      } finally {
        client.close();
        try {
          if (daemon != null) {
            daemon.kill();
            await daemon.exitCode.timeout(const Duration(seconds: 10));
          }
        } finally {
          await upstream.close(force: true);
          await temp.delete(recursive: true);
        }
      }
    },
    skip: binary == null
        ? 'Set TRESOR_TEST_BINARY to a v0.11.0 daemon binary.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

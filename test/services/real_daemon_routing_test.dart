import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/alias_service.dart';

// Explicit opt-in: no downloads, accounts, production config or token migration.
void main() {
  final binary = Platform.environment['TRESOR_TEST_BINARY'];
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

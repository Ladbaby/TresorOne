import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/services/downstream_service.dart';

/// Opt-in against a real binary: `TRESOR_TEST_BINARY=/path/to/tresor flutter test
/// test/services/downstream_inline_edit_test.dart`.
///
/// Covers the report "editing api key and api host does not save at all". The
/// detail pane's API HOST / API KEY / per-format URL fields commit as partial
/// PUTs, so this asserts those patches persist against a real daemon, survive a
/// list refresh interleaved between them, and leave the stored credential and
/// declared headers untouched.
void main() {
  final binary = Platform.environment['TRESOR_TEST_BINARY'];

  test(
    'inline base_url and api_key patches persist across a refresh',
    () async {
      final directory = await Directory.systemTemp.createTemp('tresor-inline-');
      addTearDown(() => directory.delete(recursive: true));
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      final address = '127.0.0.1:$port';
      // Unpredictable test-only password: a port race must never let this test
      // mutate an unrelated listener.
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256),
      ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
      final config = File('${directory.path}/config.yaml');
      await config.writeAsString(
        'bind_addr: $address\nproxy_mode: none\nadmin_password: $password\n'
        'log_level: warn\ndb_path: ${jsonEncode('${directory.path}/test.db')}\n',
      );
      final process = await Process.start(binary!, [
        'run',
        '--config',
        config.path,
      ], workingDirectory: directory.path);
      addTearDown(() => process.kill(ProcessSignal.sigterm));
      final output = <String>[];
      process.stdout.transform(utf8.decoder).listen(output.add);
      process.stderr.transform(utf8.decoder).listen(output.add);

      final transport = http.Client();
      addTearDown(transport.close);
      final probe = Uri.parse('http://$address/api/config');
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (true) {
        try {
          final response = await transport
              .get(probe)
              .timeout(const Duration(seconds: 1));
          if (response.statusCode == 401 || response.statusCode == 200) break;
        } catch (_) {
          // Not listening yet.
        }
        if (DateTime.now().isAfter(deadline)) {
          fail('Daemon startup failed: $output');
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final service = DownstreamService(
        ApiClient(
          client: transport,
          baseUrl: 'http://$address',
          token: password,
        ),
      );

      final created = await service.create(
        Downstream(
          id: 'inline-edit',
          name: 'Inline',
          baseUrl: 'https://before.test',
          apiFormats: const ['openai'],
          createdAt: DateTime.now(),
        ),
      );
      addTearDown(() => service.delete(created.id));

      // Declared headers live inside the auth block, which a non-nil PUT
      // replaces wholesale — they must survive both inline edits.
      await service.saveHeaders(created.id, {'X-Test': 'kept'});

      // What the detail pane issues on blur, with a background refresh landing
      // between the two edits (the failure mode behind the bug report). The key
      // save carries the row as the pane last saw it, which is what keeps the
      // header block from being replaced away.
      await service.patchFields(created.id, {'base_url': 'https://after.test'});
      final seenByPane = (await service.list()).singleWhere(
        (row) => row.id == created.id,
      );
      await service.saveApiKey(
        created.id,
        'sk-new-key',
        preserveFrom: seenByPane.auth,
      );

      final stored = await service.get(created.id);
      expect(stored.baseUrl, 'https://after.test');
      expect(stored.name, 'Inline');
      expect(stored.apiKey, '***', reason: 'get() masks the credential');
      expect(stored.auth!.toJson()['extra_headers'], {'X-Test': 'kept'});
      expect(await service.revealApiKey(created.id), 'sk-new-key');

      // The remaining inline edits the pane performs must round-trip too.
      await service.patchFields(created.id, {
        'format_urls': {'openai': 'https://openai.after.test'},
      });
      await service.saveFormatPaths(created.id, {'openai': '/v1/chat'});
      final finalRow = await service.get(created.id);
      expect(finalRow.formatUrls, {'openai': 'https://openai.after.test'});
      expect(finalRow.formatPaths, {'openai': '/v1/chat'});
      expect(finalRow.isEnabled, isTrue);
      expect(finalRow.apiFormats, ['openai']);
    },
    skip: binary == null
        ? 'Set TRESOR_TEST_BINARY to a Tresor daemon binary to run this.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

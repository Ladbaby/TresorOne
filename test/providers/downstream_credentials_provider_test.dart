import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/downstream_provider.dart';

class _Connection extends connection.ConnectionNotifier {
  final String? version;
  _Connection(this.version);
  @override
  connection.ConnectionState build() => connection.ConnectionState(
    config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
    token: 'admin',
    daemonVersion: DaemonVersion(version: version),
  );
}

class _Downstreams extends Downstreams {
  @override
  AsyncValue<List<Downstream>> build() => const AsyncData([]);
}

void main() {
  for (final version in <String?>['v0.10.4', 'v0.11.0', null]) {
    test('toggle provider capability gate $version', () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            request.method == 'GET'
                ? '[{"id":"ds","is_enabled":false}]'
                : '{"id":"ds","is_enabled":false}',
            200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection(version),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final action = container
          .read(downstreamsProvider.notifier)
          .setEnabled('ds', false);
      if (version == 'v0.11.0') {
        await action;
        expect(requests.map((r) => r.method), ['PUT', 'GET']);
        expect(jsonDecode(requests.first.body), {'is_enabled': false});
        expect(
          container.read(downstreamsProvider).value!.single.isEnabled,
          isFalse,
        );
      } else {
        await expectLater(action, throwsStateError);
        expect(requests, isEmpty);
      }
    });
  }

  for (final version in <String?>['v0.10.4', 'v0.11.0', null]) {
    test('provider chooses detected contract $version', () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            request.method == 'GET' ? '[]' : '{"id":"ds"}',
            200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection(version),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final action = container
          .read(downstreamsProvider.notifier)
          .saveApiKey('ds', 'new');
      if (version == null) {
        await expectLater(action, throwsStateError);
        expect(requests, isEmpty);
      } else {
        await action;
        expect(requests.map((r) => r.method), ['PUT', 'GET']);
        expect(
          jsonDecode(requests.first.body),
          version == 'v0.11.0'
              ? {
                  'auth': {'type': 'api_key', 'api_key': 'new'},
                }
              : {'api_key': 'new'},
        );
        expect(container.read(downstreamsProvider).value, isEmpty);
      }
    });
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;

class _Connected extends connection.ConnectionNotifier {
  @override
  connection.ConnectionState build() => connection.ConnectionState.connected(
    config: ConnectionConfig.remote(endpoint: 'http://daemon.test'),
    token: 'admin',
  );

  void replace(connection.ConnectionState next) => state = next;
}

void main() {
  test(
    'version probe populates connected state without changing session',
    () async {
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          connection.daemonVersionHttpClientProvider.overrideWithValue(
            MockClient((r) async {
              expect(r.url.toString(), 'http://daemon.test/api/version');
              expect(r.headers['authorization'], 'Bearer admin');
              return http.Response(
                '{"version":"v0.11.0","build_time":"build"}',
                200,
              );
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(connection.connectionNotifierProvider.notifier)
          .refreshDaemonVersion();
      final state = container.read(connection.connectionNotifierProvider);
      expect(state.isConnected, isTrue);
      expect(state.token, 'admin');
      expect(state.daemonVersion.version, 'v0.11.0');
      expect(state.daemonVersion.buildTime, 'build');
    },
  );

  test('optional 401 cannot disconnect or grant capabilities', () async {
    final container = ProviderContainer(
      overrides: [
        connection.connectionNotifierProvider.overrideWith(_Connected.new),
        connection.daemonVersionHttpClientProvider.overrideWithValue(
          MockClient((_) async => http.Response('', 401)),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(connection.connectionNotifierProvider.notifier)
        .refreshDaemonVersion();
    final state = container.read(connection.connectionNotifierProvider);
    expect(state.isConnected, isTrue);
    expect(state.token, 'admin');
    expect(
      state.daemonVersion.downstreamAuthContract,
      DownstreamAuthContract.unknown,
    );
  });

  test(
    'late response cannot leak capabilities across connection switches',
    () async {
      final response = Completer<http.Response>();
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          connection.daemonVersionHttpClientProvider.overrideWithValue(
            MockClient((_) => response.future),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier =
          container.read(connection.connectionNotifierProvider.notifier)
              as _Connected;
      final pending = notifier.refreshDaemonVersion();
      notifier.replace(
        connection.ConnectionState.connected(
          config: ConnectionConfig.remote(endpoint: 'http://other.test'),
          token: 'other',
        ),
      );
      response.complete(http.Response('{"version":"v0.11.0"}', 200));
      await pending;
      expect(
        container
            .read(connection.connectionNotifierProvider)
            .daemonVersion
            .version,
        isNull,
      );
    },
  );

  test('newest concurrent probe wins', () async {
    final responses = [Completer<http.Response>(), Completer<http.Response>()];
    var calls = 0;
    final container = ProviderContainer(
      overrides: [
        connection.connectionNotifierProvider.overrideWith(_Connected.new),
        connection.daemonVersionHttpClientProvider.overrideWithValue(
          MockClient((_) => responses[calls++].future),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(
      connection.connectionNotifierProvider.notifier,
    );
    final first = notifier.refreshDaemonVersion();
    final second = notifier.refreshDaemonVersion();
    // Allow ApiClient's asynchronous header preparation to reach both handlers.
    await Future<void>.delayed(Duration.zero);
    responses[1].complete(http.Response('{"version":"v0.10.4"}', 200));
    await second;
    responses[0].complete(http.Response('{"version":"v0.11.0"}', 200));
    await first;
    expect(
      container
          .read(connection.connectionNotifierProvider)
          .daemonVersion
          .version,
      'v0.10.4',
    );
  });

  test('connection config replacement and disconnection reset metadata', () {
    final state = connection.ConnectionState(
      config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
      isConnected: true,
      daemonVersion: const DaemonVersion(version: 'v0.11.0'),
    );
    expect(
      state.copyWith(isReconnecting: true).daemonVersion.version,
      'v0.11.0',
    );
    expect(state.copyWith(isConnected: false).daemonVersion.version, isNull);
    expect(
      state
          .copyWith(
            config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
          )
          .daemonVersion
          .version,
      isNull,
    );
  });
}

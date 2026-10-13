import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/providers/plugin_package_provider.dart';
import 'package:tresor_one/providers/plugin_provider.dart';
import 'package:tresor_one/services/plugin_package_service.dart';

class TestConnection extends ConnectionNotifier {
  @override
  ConnectionState build() => ConnectionState.connected(
    config: const ConnectionConfig(host: 'first', port: 80),
    token: 'token',
  );
  void switchTo(String host) => state = ConnectionState.connected(
    config: ConnectionConfig(host: host, port: 80),
    token: 'token',
  );
  void off() => state = ConnectionState.disconnected(config: state.config);
}

Future<void> flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  for (final status in [200, 404, 401, 503]) {
    test('probe $status has independent capability', () async {
      final api = ApiClient(
        client: MockClient(
          (_) async => http.Response(status == 200 ? '[]' : '{}', status),
        ),
        baseUrl: 'http://first',
      );
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(TestConnection.new),
          apiClientProvider.overrideWith((_) => api),
        ],
      );
      addTearDown(container.dispose);
      container.read(pluginPackagesProvider);
      await flush();
      expect(
        container.read(pluginPackagesProvider).capability,
        status == 200
            ? PackageCapability.supported
            : status == 404
            ? PackageCapability.unsupported
            : status == 503
            ? PackageCapability.unavailable
            : PackageCapability.error,
      );
      expect(
        container
            .read(connectionNotifierProvider)
            .daemonVersion
            .supportsV011Features,
        isFalse,
      );
    });
  }
  test('switch clears catalog and inventory, ignores old completions', () async {
    final first = Completer<http.Response>();
    final firstCatalog = Completer<http.Response>();
    var listCalls = 0;
    var catalogCalls = 0;
    final api = ApiClient(
      client: MockClient((request) {
        if (request.url.path == '/api/plugins') {
          return ++catalogCalls == 1
              ? firstCatalog.future
              : Future.value(http.Response('[]', 200));
        }
        return ++listCalls == 1
            ? first.future
            : Future.value(http.Response('[]', 200));
      }),
      baseUrl: 'http://first',
    );
    final container = ProviderContainer(
      overrides: [
        connectionNotifierProvider.overrideWith(TestConnection.new),
        apiClientProvider.overrideWith((_) => api),
      ],
    );
    addTearDown(container.dispose);
    container.read(pluginPackagesProvider);
    unawaited(container.read(pluginsProvider.notifier).refresh());
    await flush();
    container.read(connectionNotifierProvider.notifier) as TestConnection;
    (container.read(connectionNotifierProvider.notifier) as TestConnection)
        .switchTo('second');
    await flush();
    first.complete(
      http.Response(
        '[{"id":"old","version":"1","description":"","active":true,"compatible":true,"executable":true}]',
        200,
      ),
    );
    firstCatalog.complete(
      http.Response('[{"id":"old","description":""}]', 200),
    );
    await flush();
    expect(container.read(pluginPackagesProvider).packages, isEmpty);
    expect(container.read(pluginsProvider).value, isEmpty);
    (container.read(connectionNotifierProvider.notifier) as TestConnection)
        .off();
    expect(
      container.read(pluginPackagesProvider).capability,
      PackageCapability.unknown,
    );
    expect(container.read(pluginsProvider).value, isNull);
  });
  test(
    'mutation refreshes authoritative versions and selectable catalog',
    () async {
      var active = '1';
      var probes = 0;
      var catalog = 0;
      final api = ApiClient(
        client: MockClient((request) async {
          if (request.url.path == '/api/plugin-packages/enabled') {
            active = (jsonDecode(request.body) as Map)['version'] as String;
            return http.Response('{"ok":true}', 200);
          }
          if (request.url.path == '/api/plugins') {
            catalog++;
            return http.Response('[{"id":"pkg","description":""}]', 200);
          }
          probes++;
          return http.Response(
            jsonEncode([
              for (final version in ['1', '2'])
                {
                  'id': 'pkg',
                  'version': version,
                  'description': '',
                  'active': version == active,
                  'compatible': true,
                  'executable': true,
                },
            ]),
            200,
          );
        }),
        baseUrl: 'http://first',
      );
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(TestConnection.new),
          apiClientProvider.overrideWith((_) => api),
        ],
      );
      addTearDown(container.dispose);
      container.read(pluginPackagesProvider);
      await flush();
      await container
          .read(pluginPackagesProvider.notifier)
          .setEnabled(
            container.read(pluginPackagesProvider).packages.last,
            true,
          );
      expect(probes, 2);
      expect(catalog, 1);
      expect(
        container
            .read(pluginPackagesProvider)
            .packages
            .where((p) => p.active)
            .single
            .version,
        '2',
      );
      expect(container.read(pluginPackagesProvider).busy, false);
    },
  );
  test(
    'timeout refreshes before unlocking retry without repeating write',
    () async {
      var writes = 0;
      var probes = 0;
      var catalogs = 0;
      final api = ApiClient(
        client: MockClient((request) {
          if (request.method == 'POST') {
            writes++;
            return Completer<http.Response>().future;
          }
          if (request.url.path == '/api/plugins') {
            catalogs++;
            return Future.value(http.Response('[]', 200));
          }
          probes++;
          return Future.value(http.Response('[]', 200));
        }),
        baseUrl: 'http://first',
      );
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(TestConnection.new),
          apiClientProvider.overrideWith((_) => api),
          pluginPackageServiceProvider.overrideWith(
            (_) => PluginPackageService(
              api,
              installTimeout: const Duration(milliseconds: 5),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(pluginPackagesProvider);
      await flush();
      await container
          .read(pluginPackagesProvider.notifier)
          .install('{"files":{"manifest.json":"{}"}}');
      expect(writes, 1);
      expect(probes, 2);
      expect(catalogs, 1);
      expect(
        container.read(pluginPackagesProvider).message,
        contains('may still complete'),
      );
      expect(container.read(pluginPackagesProvider).busy, false);
    },
  );
}

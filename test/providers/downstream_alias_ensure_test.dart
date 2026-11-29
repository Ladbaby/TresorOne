import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/downstream_provider.dart';

class MockHttpClient extends Mock implements http.Client {}

class _Connected extends connection.ConnectionNotifier {
  void replaceForTest(connection.ConnectionState next) => state = next;

  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
    token: 'initial',
  );
}

class _Targets extends Downstreams {
  @override
  AsyncValue<List<Downstream>> build() => AsyncData([
    Downstream(
      id: 'ds-1',
      name: 'Provider',
      baseUrl: 'https://test',
      outputModelIds: const ['gpt-x'],
      createdAt: DateTime(2026),
    ),
  ]);
}

/// Counts background refreshes so we can prove the alias cache is only
/// touched when the daemon actually changed something.
class _CountingAliases extends Aliases {
  int silentRefreshes = 0;

  @override
  AsyncValue<List<AliasGroup>> build() => const AsyncData([]);

  @override
  Future<List<AliasGroup>?> refreshSilently() async {
    silentRefreshes++;
    return const <AliasGroup>[];
  }
}

void main() {
  late MockHttpClient mockClient;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    registerFallbackValue(<String, String>{});
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockClient = MockHttpClient();
    final apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
    );
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        connection.connectionNotifierProvider.overrideWith(_Connected.new),
        downstreamsProvider.overrideWith(_Targets.new),
        aliasesProvider.overrideWith(_CountingAliases.new),
      ],
    );
  });

  tearDown(() {
    SharedPreferences.resetStatic();
    container.dispose();
  });

  void respondWith(String body, {int status = 200}) {
    when(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response(body, status));
  }

  _CountingAliases aliases() =>
      container.read(aliasesProvider.notifier) as _CountingAliases;

  for (final status in ['created', 'extended']) {
    test('$status refreshes the alias cache once', () async {
      respondWith('{"status":"$status","group":"gpt-x"}');

      final result = await container
          .read(downstreamsProvider.notifier)
          .ensureModelAliasGroup('ds-1', 'gpt-x');

      expect(status == 'created' ? result.didCreate : result.didExtend, isTrue);
      expect(aliases().silentRefreshes, 1);
    });
  }

  for (final status in ['covered', 'single', 'no-enabled', 'future-status']) {
    test('$status leaves the alias cache alone', () async {
      respondWith('{"status":"$status","group":"gpt-x"}');

      await container
          .read(downstreamsProvider.notifier)
          .ensureModelAliasGroup('ds-1', 'gpt-x');

      expect(aliases().silentRefreshes, 0, reason: status);
    });
  }

  test('a failure rethrows so the caller can toast', () async {
    respondWith(
      '{"error":"provider ds-1 does not list model gpt-x"}',
      status: 400,
    );

    await expectLater(
      container
          .read(downstreamsProvider.notifier)
          .ensureModelAliasGroup('ds-1', 'gpt-x'),
      throwsA(predicate((e) => e.toString().contains('does not list model'))),
    );
    expect(aliases().silentRefreshes, 0);
  });

  test('a session change mid-flight aborts with StateError', () async {
    final gate = Completer<http.Response>();
    when(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) => gate.future);

    final pending = container
        .read(downstreamsProvider.notifier)
        .ensureModelAliasGroup('ds-1', 'gpt-x');
    (container.read(connection.connectionNotifierProvider.notifier)
            as _Connected)
        .replaceForTest(
          const connection.ConnectionState(
            config: ConnectionConfig(host: '127.0.0.1', port: 11510),
            isConnected: true,
            token: 'replacement',
          ),
        );
    gate.complete(http.Response('{"status":"created","group":"gpt-x"}', 200));

    await expectLater(pending, throwsStateError);
    // The replacement session must not inherit the old daemon's alias cache.
    expect(aliases().silentRefreshes, 0);
  });

  test('a disconnected session refuses before any request', () async {
    (container.read(connection.connectionNotifierProvider.notifier)
            as _Connected)
        .replaceForTest(
          const connection.ConnectionState(
            config: ConnectionConfig(host: '127.0.0.1', port: 11510),
            isConnected: false,
          ),
        );

    await expectLater(
      container
          .read(downstreamsProvider.notifier)
          .ensureModelAliasGroup('ds-1', 'gpt-x'),
      throwsStateError,
    );
    verifyNever(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    );
  });
}

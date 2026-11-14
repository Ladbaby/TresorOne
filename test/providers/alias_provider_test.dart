import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/downstream.dart';

class _Connected extends connection.ConnectionNotifier {
  void replaceForTest(connection.ConnectionState next) => state = next;
  void disconnectForTest() => state = state.copyWith(isConnected: false);

  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
  );
}

class _Targets extends Downstreams {
  @override
  AsyncValue<List<Downstream>> build() => AsyncData([
    Downstream(
      id: 'anthropic',
      name: 'Provider',
      baseUrl: 'https://test',
      createdAt: DateTime(2026),
    ),
    for (final id in ['openai', 'openrouter'])
      Downstream(
        id: id,
        name: id,
        baseUrl: 'https://test',
        createdAt: DateTime(2026),
      ),
  ]);
}

class _CachedAliases extends Aliases {
  @override
  AsyncValue<List<AliasGroup>> build() => const AsyncData([]);
}

class MockHttpClient extends Mock implements http.Client {}

void main() {
  group('Aliases.activate', () {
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
          aliasesProvider.overrideWith(_CachedAliases.new),
        ],
      );
    });

    tearDown(() {
      SharedPreferences.resetStatic();
      container.dispose();
    });

    for (final fails in [false, true]) {
      test('disposed activation response (fails=$fails) is safe', () async {
        final option = Alias(
          id: 'al',
          inputModelId: 'input',
          downstreamId: 'anthropic',
          outputModelId: 'model',
          isActive: false,
          groupOrder: 0,
          createdAt: DateTime.utc(2026),
        );
        final notifier = container.read(aliasesProvider.notifier);
        notifier.state = AsyncData([
          AliasGroup(inputModelId: 'input', options: [option]),
        ]);
        final response = Completer<http.Response>();
        final started = Completer<void>();
        when(
          () => mockClient.put(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) {
          started.complete();
          return response.future;
        });
        final pending = notifier.activate('al');
        await started.future;
        container.dispose();
        response.complete(
          fails
              ? http.Response('rejected', 500)
              : http.Response(
                  jsonEncode(option.copyWith(isActive: true).toJson()),
                  200,
                ),
        );
        await expectLater(pending, completes);
        // Retained references must return before reading a disposed ref.
        await expectLater(notifier.activate('al'), completes);
        verify(
          () => mockClient.put(any(), headers: any(named: 'headers')),
        ).called(1);
        verifyNoMoreInteractions(mockClient);
      });
    }

    for (final change in ['disconnect', 'token', 'config']) {
      for (final fails in [false, true]) {
        test(
          'late activation $change response (fails=$fails) is ignored',
          () async {
            final option = Alias(
              id: 'al',
              inputModelId: 'input',
              downstreamId: 'anthropic',
              outputModelId: 'model',
              isActive: false,
              groupOrder: 0,
              createdAt: DateTime.utc(2026),
            );
            final notifier = container.read(aliasesProvider.notifier);
            notifier.state = AsyncData([
              AliasGroup(inputModelId: 'input', options: [option]),
            ]);
            final response = Completer<http.Response>();
            final started = Completer<void>();
            when(
              () => mockClient.put(any(), headers: any(named: 'headers')),
            ).thenAnswer((_) {
              started.complete();
              return response.future;
            });
            final pending = notifier.activate('al');
            await started.future;
            final session = container.read(
              connection.connectionNotifierProvider,
            );
            (container.read(connection.connectionNotifierProvider.notifier)
                    as _Connected)
                .replaceForTest(
                  session.copyWith(
                    isConnected: change != 'disconnect',
                    token: change == 'token'
                        ? 'replacement-token'
                        : session.token,
                    config: change == 'config'
                        ? const ConnectionConfig(
                            host: 'other.test',
                            port: 11510,
                          )
                        : session.config,
                  ),
                );
            // Even a colliding alias ID in replacement data must stay untouched.
            final replacement = AsyncData([
              AliasGroup(inputModelId: 'input', options: [option]),
            ]);
            notifier.state = replacement;
            response.complete(
              fails
                  ? http.Response('rejected', 500)
                  : http.Response(
                      jsonEncode(option.copyWith(isActive: true).toJson()),
                      200,
                    ),
            );
            await pending;
            expect(
              identical(container.read(aliasesProvider), replacement),
              isTrue,
            );
            verify(
              () => mockClient.put(any(), headers: any(named: 'headers')),
            ).called(1);
            verifyNoMoreInteractions(mockClient);
          },
        );
      }
    }

    test(
      'group writes replace canonical state and failures retain data',
      () async {
        final notifier = container.read(aliasesProvider.notifier);
        notifier.state = const AsyncData([
          AliasGroup(inputModelId: 'input', activeId: 'old', options: []),
        ]);
        when(
          () => mockClient.put(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'input_model_id': 'input',
              'route_mode': 'fallback',
              'announced_names': ['name'],
              'options': [],
            }),
            200,
          ),
        );
        await notifier.updateGroup('input', routeMode: AliasRouteMode.fallback);
        final cached = container.read(aliasesProvider);
        expect(cached.value!.single.routeMode, AliasRouteMode.fallback);
        expect(cached.value!.single.activeId, isNull);
        expect(cached.value!.single.announcedNames, ['name']);
        when(
          () => mockClient.put(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((_) async => http.Response('rejected', 400));
        await expectLater(
          notifier.updateGroup('input', routeMode: AliasRouteMode.defaultMode),
          throwsException,
        );
        expect(identical(container.read(aliasesProvider), cached), isTrue);
      },
    );

    for (final blocked in [
      'disconnected',
      'loading',
      'unknown-alias',
      'fallback',
      'load_balance',
    ]) {
      test(
        '$blocked activation does not write or replace cached state',
        () async {
          final option = Alias(
            id: 'al',
            inputModelId: 'input',
            downstreamId: 'anthropic',
            outputModelId: 'model',
            isActive: false,
            groupOrder: 0,
            createdAt: DateTime(2026),
          );
          final notifier = container.read(aliasesProvider.notifier);
          final cached = AsyncData([
            AliasGroup(
              inputModelId: 'input',
              options: [option],
              routeMode: AliasRouteMode.fromApi(blocked),
            ),
          ]);
          notifier.state = cached;
          if (blocked == 'disconnected') {
            (container.read(connection.connectionNotifierProvider.notifier)
                    as _Connected)
                .disconnectForTest();
          } else if (blocked == 'loading') {
            container.read(downstreamsProvider.notifier).state =
                const AsyncLoading();
          }
          await notifier.activate(
            blocked == 'unknown-alias' ? 'unknown' : 'al',
          );
          expect(identical(container.read(aliasesProvider), cached), isTrue);
          verifyZeroInteractions(mockClient);
        },
      );
    }

    for (final unavailable in ['disabled', 'missing', 'error']) {
      test(
        'unavailable target $unavailable prevents write and retains aliases',
        () async {
          final option = Alias(
            id: 'al',
            inputModelId: 'input',
            downstreamId: 'anthropic',
            outputModelId: 'model',
            isActive: false,
            groupOrder: 0,
            createdAt: DateTime(2026),
          );
          final notifier = container.read(aliasesProvider.notifier);
          final cached = AsyncData([
            AliasGroup(inputModelId: 'input', options: [option]),
          ]);
          notifier.state = cached;
          container
              .read(downstreamsProvider.notifier)
              .state = unavailable == 'error'
              ? AsyncError(Exception('unavailable'), StackTrace.current)
              : AsyncData(
                  unavailable == 'missing'
                      ? []
                      : [
                          Downstream(
                            id: 'anthropic',
                            name: 'Provider',
                            baseUrl: 'https://test',
                            isEnabled: false,
                            createdAt: DateTime(2026),
                          ),
                        ],
                );
          await notifier.activate('al');
          expect(identical(container.read(aliasesProvider), cached), isTrue);
          verifyNever(
            () => mockClient.put(any(), headers: any(named: 'headers')),
          );
        },
      );
    }

    /// Regression test for the bug where toggling the active option in a
    /// regex alias group wiped the cached `announcedNames` because the
    /// optimistic local update reconstructed the `AliasGroup` without that
    /// field (it lives only on `AliasGroup`, never on `Alias`, and the
    /// activate endpoint returns a bare `Alias`).
    test(
      'preserves announcedNames when hot-switching the active option',
      () async {
        final initialGroups = <AliasGroup>[
          AliasGroup(
            inputModelId: 'claude-opus.*',
            activeId: 'al-1',
            announcedNames: const ['claude-opus-4', 'claude-opus-5'],
            options: [
              Alias(
                id: 'al-1',
                inputModelId: 'claude-opus.*',
                downstreamId: 'anthropic',
                outputModelId: 'claude-opus-4-20250514',
                isActive: true,
                isRegex: true,
                groupOrder: 0,
                createdAt: DateTime.utc(2026, 1, 1),
              ),
              Alias(
                id: 'al-2',
                inputModelId: 'claude-opus.*',
                downstreamId: 'anthropic',
                outputModelId: 'claude-opus-4',
                isActive: false,
                isRegex: true,
                groupOrder: 1,
                createdAt: DateTime.utc(2026, 1, 1),
              ),
            ],
          ),
        ];

        // Prime the cache directly so we don't depend on a network round-trip.
        container.read(aliasesProvider.notifier).state = AsyncValue.data(
          initialGroups,
        );

        // The activate endpoint returns the now-active Alias row.
        when(
          () => mockClient.put(any(), headers: any(named: 'headers')),
        ).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'id': 'al-2',
              'input_model_id': 'claude-opus.*',
              'downstream_id': 'anthropic',
              'output_model_id': 'claude-opus-4',
              'is_active': true,
              'is_regex': true,
              'group_order': 1,
              'created_at': '2026-01-01T00:00:00Z',
            }),
            200,
          ),
        );

        await container.read(aliasesProvider.notifier).activate('al-2');

        final result = container.read(aliasesProvider);
        expect(result, isA<AsyncData<List<AliasGroup>>>());

        final groups = result.value!;
        expect(groups, hasLength(1));

        // Primary assertion: announcedNames must survive the optimistic update.
        expect(
          groups.first.announcedNames,
          ['claude-opus-4', 'claude-opus-5'],
          reason:
              'announcedNames live on the group, not the option — activating '
              'an option must not wipe them from the cached state.',
        );

        // Secondary assertions: the active marker moved correctly.
        expect(groups.first.activeId, 'al-2');
        final al1 = groups.first.options.firstWhere((a) => a.id == 'al-1');
        final al2 = groups.first.options.firstWhere((a) => a.id == 'al-2');
        expect(al1.isActive, isFalse);
        expect(al2.isActive, isTrue);
      },
    );

    test('surfaces service errors as AsyncValue.error without mutating cache '
        'to a data state', () async {
      final initialGroups = <AliasGroup>[
        AliasGroup(
          inputModelId: 'gpt-4',
          activeId: 'al-1',
          announcedNames: const ['gpt-4o', 'gpt-4-turbo'],
          options: [
            Alias(
              id: 'al-1',
              inputModelId: 'gpt-4',
              downstreamId: 'openai',
              outputModelId: 'gpt-4o',
              isActive: true,
              groupOrder: 0,
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          ],
        ),
      ];

      container.read(aliasesProvider.notifier).state = AsyncValue.data(
        initialGroups,
      );

      when(
        () => mockClient.put(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('Internal Server Error', 500));

      await container.read(aliasesProvider.notifier).activate('al-1');

      final result = container.read(aliasesProvider);
      expect(result, isA<AsyncError<List<AliasGroup>>>());
      // The cached data should not still be present as AsyncData — the
      // existing error-path behavior is to surface the error to the UI.
      // The point of this test is just that we don't regress by leaving
      // data in place while also throwing.
      expect(result.hasValue, isFalse);
    });

    test(
      'preserves announcedNames across multiple sequential activations',
      () async {
        final initialGroups = <AliasGroup>[
          AliasGroup(
            inputModelId: 'claude-sonnet.*',
            activeId: 'al-1',
            announcedNames: const ['claude-sonnet-4-6', 'claude-sonnet-5'],
            options: [
              Alias(
                id: 'al-1',
                inputModelId: 'claude-sonnet.*',
                downstreamId: 'anthropic',
                outputModelId: 'claude-sonnet-4-20250514',
                isActive: true,
                isRegex: true,
                groupOrder: 0,
                createdAt: DateTime.utc(2026, 1, 1),
              ),
              Alias(
                id: 'al-2',
                inputModelId: 'claude-sonnet.*',
                downstreamId: 'anthropic',
                outputModelId: 'claude-sonnet-4',
                isActive: false,
                isRegex: true,
                groupOrder: 1,
                createdAt: DateTime.utc(2026, 1, 1),
              ),
              Alias(
                id: 'al-3',
                inputModelId: 'claude-sonnet.*',
                downstreamId: 'openrouter',
                outputModelId: 'claude-sonnet-3.5',
                isActive: false,
                isRegex: true,
                groupOrder: 2,
                createdAt: DateTime.utc(2026, 1, 1),
              ),
            ],
          ),
        ];

        container.read(aliasesProvider.notifier).state = AsyncValue.data(
          initialGroups,
        );

        // First activation: al-2.
        when(
          () => mockClient.put(any(), headers: any(named: 'headers')),
        ).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'id': 'al-2',
              'input_model_id': 'claude-sonnet.*',
              'downstream_id': 'anthropic',
              'output_model_id': 'claude-sonnet-4',
              'is_active': true,
              'is_regex': true,
              'group_order': 1,
              'created_at': '2026-01-01T00:00:00Z',
            }),
            200,
          ),
        );

        await container.read(aliasesProvider.notifier).activate('al-2');

        var state = container.read(aliasesProvider).value!;
        expect(state.first.activeId, 'al-2');
        expect(state.first.announcedNames, [
          'claude-sonnet-4-6',
          'claude-sonnet-5',
        ]);

        // Second activation: al-3 (different downstream).
        when(
          () => mockClient.put(any(), headers: any(named: 'headers')),
        ).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'id': 'al-3',
              'input_model_id': 'claude-sonnet.*',
              'downstream_id': 'openrouter',
              'output_model_id': 'claude-sonnet-3.5',
              'is_active': true,
              'is_regex': true,
              'group_order': 2,
              'created_at': '2026-01-01T00:00:00Z',
            }),
            200,
          ),
        );

        await container.read(aliasesProvider.notifier).activate('al-3');

        state = container.read(aliasesProvider).value!;
        expect(state.first.activeId, 'al-3');
        expect(
          state.first.announcedNames,
          ['claude-sonnet-4-6', 'claude-sonnet-5'],
          reason:
              'announcedNames must survive every activate() call, not '
              'just the first one.',
        );

        // And the per-option active flags are still consistent.
        expect(
          state.first.options.firstWhere((a) => a.id == 'al-3').isActive,
          isTrue,
        );
        expect(
          state.first.options.firstWhere((a) => a.id == 'al-2').isActive,
          isFalse,
        );
        expect(
          state.first.options.firstWhere((a) => a.id == 'al-1').isActive,
          isFalse,
        );
      },
    );
  });

  group('Aliases.refreshSilently', () {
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
          aliasesProvider.overrideWith(_CachedAliases.new),
        ],
      );
    });

    tearDown(() {
      SharedPreferences.resetStatic();
      container.dispose();
    });

    void respondWith(http.Response response) {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => response);
    }

    test('publishes fresh groups and returns them', () async {
      respondWith(
        http.Response(
          jsonEncode([
            {'input_model_id': 'gpt-x', 'route_mode': 'default', 'options': []},
          ]),
          200,
        ),
      );

      final groups = await container
          .read(aliasesProvider.notifier)
          .refreshSilently();

      expect(groups?.single.inputModelId, 'gpt-x');
      // Promoting the cache matters: the Aliases tab is rebuilt from it.
      expect(
        container.read(aliasesProvider).value?.single.inputModelId,
        'gpt-x',
      );
    });

    test('a failure leaves the cache untouched and reports null', () async {
      final notifier = container.read(aliasesProvider.notifier);
      notifier.state = const AsyncData([
        AliasGroup(inputModelId: 'kept', options: []),
      ]);
      final before = container.read(aliasesProvider);
      respondWith(http.Response('{"error":"boom"}', 500));

      final groups = await notifier.refreshSilently();

      expect(groups, isNull);
      // The contrast with refresh(): a background failure must not replace a
      // rendered grid with an error view.
      expect(identical(container.read(aliasesProvider), before), isTrue);
    });

    test('a disconnected session neither fetches nor reports', () async {
      (container.read(connection.connectionNotifierProvider.notifier)
              as _Connected)
          .disconnectForTest();

      final groups = await container
          .read(aliasesProvider.notifier)
          .refreshSilently();

      expect(groups, isNull);
      verifyNever(() => mockClient.get(any(), headers: any(named: 'headers')));
    });

    test('a response that crosses a reconnect is discarded', () async {
      final notifier = container.read(aliasesProvider.notifier);
      notifier.state = const AsyncData([
        AliasGroup(inputModelId: 'old-session', options: []),
      ]);
      final before = container.read(aliasesProvider);
      final gate = Completer<void>();
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async {
        await gate.future;
        return http.Response(
          jsonEncode([
            {'input_model_id': 'other-daemon', 'options': []},
          ]),
          200,
        );
      });

      final pending = notifier.refreshSilently();
      (container.read(connection.connectionNotifierProvider.notifier)
              as _Connected)
          .replaceForTest(
            const connection.ConnectionState(
              config: ConnectionConfig(host: '10.0.0.9', port: 11510),
              isConnected: true,
              token: 'other',
            ),
          );
      gate.complete();

      expect(await pending, isNull);
      expect(identical(container.read(aliasesProvider), before), isTrue);
    });
  });
}

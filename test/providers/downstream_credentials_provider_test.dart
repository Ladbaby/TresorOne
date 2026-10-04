import 'dart:async';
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
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/rule_provider.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/services/icon_service.dart';
import 'package:tresor_one/providers/icon_provider.dart';
import 'package:tresor_one/models/rule.dart';

class _Connection extends connection.ConnectionNotifier {
  final String? version;
  _Connection(this.version);
  void replace(connection.ConnectionState next) => state = next;
  @override
  connection.ConnectionState build() => connection.ConnectionState(
    config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
    token: 'admin',
    daemonVersion: DaemonVersion(version: version),
  );
}

class _Downstreams extends Downstreams {
  void replaceForTest(AsyncValue<List<Downstream>> next) => state = next;

  @override
  AsyncValue<List<Downstream>> build() => const AsyncData([]);
}

class _Aliases extends Aliases {
  int refreshes = 0;
  @override
  AsyncValue<List<AliasGroup>> build() => const AsyncData([]);
  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

class _Rules extends Rules {
  int refreshes = 0;
  @override
  AsyncValue<List<Rule>> build() => const AsyncData([]);
  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

class _IconIndex extends IconIndexInfo {
  int refreshes = 0;
  @override
  IconIndexStatus build() => IconIndexStatus.empty;
  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

void main() {
  test(
    'OAuth disconnect reloads reverted auth and legacy actions fail closed',
    () async {
      final methods = <String>[];
      final client = ApiClient(
        baseUrl: 'http://daemon.test',
        client: MockClient((r) async {
          methods.add(r.method);
          return r.method == 'DELETE'
              ? http.Response('', 204)
              : http.Response('[{"id":"ds","auth":{"type":"api_key"}}]', 200);
        }),
      );
      addTearDown(client.dispose);
      for (final version in ['v0.10.4', 'v0.11.0']) {
        final container = ProviderContainer(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(
              () => _Connection(version),
            ),
            downstreamsProvider.overrideWith(_Downstreams.new),
            apiClientProvider.overrideWithValue(client),
          ],
        );
        try {
          final notifier = container.read(downstreamsProvider.notifier);
          if (version == 'v0.10.4') {
            await expectLater(notifier.startOAuth('ds'), throwsStateError);
            await expectLater(notifier.oauthStatus('ds'), throwsStateError);
            await expectLater(notifier.disconnectOAuth('ds'), throwsStateError);
            expect(methods, isEmpty);
          } else {
            await notifier.disconnectOAuth('ds');
            expect(methods, ['DELETE', 'GET']);
            expect(
              container
                  .read(downstreamsProvider)
                  .requireValue
                  .single
                  .auth!
                  .type,
              'api_key',
            );
          }
        } finally {
          container.dispose();
        }
      }
    },
  );

  for (final switchSession in [false, true]) {
    test(
      'toggle confirms catalog before dependent refresh sessionChange=$switchSession',
      () async {
        final entered = Completer<void>();
        final reply = Completer<http.Response>();
        final client = ApiClient(
          client: MockClient((request) async {
            if (request.method == 'PUT') {
              expect(jsonDecode(request.body), {'is_enabled': false});
              return http.Response('{"id":"ds","is_enabled":false}', 200);
            }
            entered.complete();
            return reply.future;
          }),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final session = _Connection('v0.11.0');
        final downstreams = _Downstreams();
        final aliases = _Aliases();
        final rules = _Rules();
        final container = ProviderContainer(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(() => session),
            downstreamsProvider.overrideWith(() => downstreams),
            aliasesProvider.overrideWith(() => aliases),
            rulesProvider.overrideWith(() => rules),
            apiClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);
        container.read(downstreamsProvider);
        container.read(aliasesProvider);
        container.read(rulesProvider);
        final pending = downstreams.setEnabled('ds', false);
        final checked = switchSession
            ? expectLater(pending, throwsStateError)
            : pending;
        await entered.future;
        expect(aliases.refreshes, 0);
        expect(rules.refreshes, 0);
        if (switchSession) {
          session.replace(
            container
                .read(connection.connectionNotifierProvider)
                .copyWith(token: 'new'),
          );
        }
        reply.complete(
          http.Response(
            '[{"id":"ds","is_enabled":false,"output_model_ids":["retained"]}]',
            200,
          ),
        );
        await checked;
        expect(aliases.refreshes, switchSession ? 0 : 1);
        expect(rules.refreshes, switchSession ? 0 : 1);
        final catalog = container.read(downstreamsProvider).requireValue;
        if (switchSession) {
          expect(catalog, isEmpty);
        } else {
          expect(catalog.single.isEnabled, isFalse);
          expect(catalog.single.outputModelIds, ['retained']);
        }
      },
    );
  }

  for (final mutation in ['add', 'remove']) {
    for (final transition in [
      'disconnect',
      'token',
      'config',
      'roundtrip',
      'disposed',
    ]) {
      for (final outcome in ['success', 'rejected', 'transport']) {
        test(
          '$mutation confirming refresh safety: $transition $outcome',
          () async {
            final response = Completer<http.Response>();
            final entered = Completer<void>();
            final requests = <http.Request>[];
            final client = ApiClient(
              client: MockClient((request) async {
                requests.add(request);
                if (request.method == (mutation == 'add' ? 'POST' : 'DELETE')) {
                  return http.Response('{"id":"ds"}', 200);
                }
                entered.complete();
                return response.future;
              }),
              baseUrl: 'http://daemon.test',
            );
            addTearDown(client.dispose);
            final session = _Connection('v0.11.0');
            final downstreams = _Downstreams();
            final icons = _IconIndex();
            final container = ProviderContainer(
              overrides: [
                connection.connectionNotifierProvider.overrideWith(
                  () => session,
                ),
                downstreamsProvider.overrideWith(() => downstreams),
                iconIndexInfoProvider.overrideWith(() => icons),
                apiClientProvider.overrideWithValue(client),
              ],
            );
            addTearDown(container.dispose);
            container.read(iconIndexInfoProvider);
            container.read(downstreamsProvider);
            final assertion = expectLater(
              mutation == 'add'
                  ? downstreams.addModelId('ds', 'model')
                  : downstreams.removeModelId('ds', 'model'),
              throwsA(
                isA<StateError>().having(
                  (error) => error.message,
                  'message',
                  contains('original daemon'),
                ),
              ),
            );
            await entered.future;
            final original = container.read(
              connection.connectionNotifierProvider,
            );
            switch (transition) {
              case 'disconnect':
              case 'roundtrip':
                session.replace(original.copyWith(isConnected: false));
              case 'token':
                session.replace(original.copyWith(token: 'replacement'));
              case 'config':
                session.replace(
                  original.copyWith(
                    config: const ConnectionConfig(
                      host: 'replacement',
                      port: 11510,
                    ),
                  ),
                );
            }
            if (transition == 'roundtrip') session.replace(original);
            final cache = AsyncData<List<Downstream>>([
              Downstream(
                id: 'replacement',
                name: 'replacement',
                baseUrl: 'https://replacement',
                createdAt: DateTime(2026),
              ),
            ]);
            downstreams.replaceForTest(cache);
            if (transition == 'disposed') container.dispose();
            if (outcome == 'transport') {
              response.completeError(
                http.ClientException('stale refresh transport'),
              );
            } else {
              response.complete(
                http.Response(
                  outcome == 'success'
                      ? '[{"id":"stale"}]'
                      : '{"error":"denied"}',
                  outcome == 'success' ? 200 : 403,
                ),
              );
            }
            await assertion;
            expect(requests.map((request) => request.method), [
              mutation == 'add' ? 'POST' : 'DELETE',
              'GET',
            ]);
            expect(requests.map((request) => request.url.toString()), [
              'http://daemon.test/api/downstreams/ds/models${mutation == 'add' ? '' : '/model'}',
              'http://daemon.test/api/downstreams',
            ]);
            if (mutation == 'add') {
              expect(jsonDecode(requests.first.body), {'model_id': 'model'});
            } else {
              expect(requests.first.body, isEmpty);
            }
            expect(requests.last.body, isEmpty);
            expect(icons.refreshes, 1);
            if (transition != 'disposed') {
              expect(
                identical(container.read(downstreamsProvider), cache),
                isTrue,
              );
            }
          },
        );
      }
    }
  }
  for (final scenario in [
    'disconnect',
    'token',
    'config',
    'rejected',
    'disconnect rejected',
    'token rejected',
    'config rejected',
    'transport',
    'disconnect transport',
    'token transport',
    'config transport',
    'disconnect-roundtrip',
    'disconnect-roundtrip rejected',
    'disconnect-roundtrip transport',
    'token-roundtrip',
    'config-roundtrip',
    'disposed',
    'disposed rejected',
    'disposed transport',
  ]) {
    final rejected = scenario.contains('rejected');
    final transportFailure = http.ClientException(
      'original removal transport failure',
    );
    test('model removal completion safety: $scenario', () async {
      final response = Completer<http.Response>();
      final entered = Completer<void>();
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'DELETE') {
            entered.complete();
            return response.future;
          }
          return http.Response('[]', 200);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final session = _Connection('v0.11.0');
      final icons = _IconIndex();
      final downstreams = _Downstreams();
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(() => session),
          downstreamsProvider.overrideWith(() => downstreams),
          iconIndexInfoProvider.overrideWith(() => icons),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      container.read(iconIndexInfoProvider);
      container.read(downstreamsProvider);
      final assertion = expectLater(
        downstreams.removeModelId('ds', 'model'),
        scenario == 'transport'
            ? throwsA(same(transportFailure))
            : scenario == 'rejected'
            ? throwsA(
                isA<Exception>().having(
                  (error) => error.toString(),
                  'original error',
                  'Exception: Downstream error: denied',
                ),
              )
            : throwsA(
                isA<StateError>().having(
                  (error) => error.message,
                  'message',
                  contains('original daemon'),
                ),
              ),
      );
      await entered.future;
      final original = container.read(connection.connectionNotifierProvider);
      switch (scenario.split(' ').first) {
        case 'disconnect':
        case 'disconnect-roundtrip':
          session.replace(original.copyWith(isConnected: false));
        case 'token':
        case 'token-roundtrip':
          session.replace(original.copyWith(token: 'replacement'));
        case 'config':
        case 'config-roundtrip':
          session.replace(
            original.copyWith(
              config: ConnectionConfig(host: 'replacement', port: 11510),
            ),
          );
      }
      if (scenario.contains('roundtrip')) {
        session.replace(original);
        expect(
          identical(
            container.read(connection.connectionNotifierProvider),
            original,
          ),
          isTrue,
        );
      }
      final replacementCache = AsyncData<List<Downstream>>([
        Downstream(
          id: 'ds',
          name: 'replacement',
          baseUrl: 'https://replacement',
          outputModelIds: ['model'],
          createdAt: DateTime(2026),
        ),
      ]);
      downstreams.replaceForTest(replacementCache);
      if (scenario.startsWith('disposed')) container.dispose();
      if (scenario.contains('transport')) {
        response.completeError(transportFailure);
      } else {
        response.complete(
          http.Response(
            rejected ? '{"error":"denied"}' : '{"id":"ds"}',
            rejected ? 403 : 200,
          ),
        );
      }
      await assertion;
      expect(requests, hasLength(1));
      expect(requests.single.method, 'DELETE');
      expect(
        requests.single.url.toString(),
        'http://daemon.test/api/downstreams/ds/models/model',
      );
      expect(requests.single.body, isEmpty);
      expect(icons.refreshes, 0);
      if (scenario.startsWith('disposed')) {
        await expectLater(
          downstreams.removeModelId('ds', 'another'),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('disposed'),
            ),
          ),
        );
        expect(requests, hasLength(1));
      } else {
        expect(
          identical(container.read(downstreamsProvider), replacementCache),
          isTrue,
        );
      }
    });
  }

  for (final mutation in ['add', 'remove']) {
    for (final newerFirst in [false, true]) {
      for (final oldOutcome in ['success', 'rejected', 'transport']) {
        test(
          'overlapping model $mutation newerFirst=$newerFirst oldOutcome=$oldOutcome',
          () async {
            final oldResponse = Completer<http.Response>();
            final newResponse = Completer<http.Response>();
            final oldEntered = Completer<void>();
            final newEntered = Completer<void>();
            final requests = <http.Request>[];
            final confirmedModels = mutation == 'add' ? ['new'] : ['retained'];
            final client = ApiClient(
              client: MockClient((request) async {
                requests.add(request);
                if (request.method == (mutation == 'add' ? 'POST' : 'DELETE')) {
                  final model = mutation == 'add'
                      ? (jsonDecode(request.body)
                            as Map<String, dynamic>)['model_id']
                      : request.url.pathSegments.last;
                  if (model == 'old') {
                    oldEntered.complete();
                    return oldResponse.future;
                  }
                  newEntered.complete();
                  return newResponse.future;
                }
                return http.Response(
                  jsonEncode([
                    {'id': 'ds', 'output_model_ids': confirmedModels},
                  ]),
                  200,
                );
              }),
              baseUrl: 'http://daemon.test',
            );
            addTearDown(client.dispose);
            final session = _Connection('v0.11.0');
            final icons = _IconIndex();
            final container = ProviderContainer(
              overrides: [
                connection.connectionNotifierProvider.overrideWith(
                  () => session,
                ),
                downstreamsProvider.overrideWith(_Downstreams.new),
                iconIndexInfoProvider.overrideWith(() => icons),
                apiClientProvider.overrideWithValue(client),
              ],
            );
            addTearDown(container.dispose);
            container.read(iconIndexInfoProvider);
            final notifier = container.read(downstreamsProvider.notifier);
            final initialCache = container.read(downstreamsProvider);
            final original = container.read(
              connection.connectionNotifierProvider,
            );
            Future<void> mutate(String model) => mutation == 'add'
                ? notifier.addModelId('ds', model)
                : notifier.removeModelId('ds', model);
            final oldAssertion = expectLater(
              mutate('old'),
              throwsA(
                isA<StateError>().having(
                  (error) => error.message,
                  'message',
                  contains('original daemon'),
                ),
              ),
            );
            await oldEntered.future;
            session.replace(original.copyWith(isConnected: false));
            session.replace(original);
            var newCompleted = false;
            final newAction = mutate('new').then((_) => newCompleted = true);
            await newEntered.future;
            Future<void> finishOld() async {
              if (oldOutcome == 'transport') {
                oldResponse.completeError(
                  http.ClientException('old session transport failure'),
                );
              } else {
                oldResponse.complete(
                  http.Response(
                    oldOutcome == 'rejected'
                        ? '{"error":"old denied"}'
                        : '{"id":"ds"}',
                    oldOutcome == 'rejected' ? 403 : 200,
                  ),
                );
              }
              await oldAssertion;
            }

            Future<void> finishNew() async {
              newResponse.complete(http.Response('{"id":"ds"}', 200));
              await newAction;
            }

            if (newerFirst) {
              await finishNew();
              expect(newCompleted, isTrue);
              expect(icons.refreshes, 1);
              expect(requests, hasLength(3));
              final confirmedCache = container.read(downstreamsProvider);
              expect(
                confirmedCache.requireValue.single.outputModelIds,
                confirmedModels,
              );
              await finishOld();
              expect(
                identical(container.read(downstreamsProvider), confirmedCache),
                isTrue,
              );
            } else {
              await finishOld();
              expect(newCompleted, isFalse);
              expect(requests, hasLength(2));
              expect(icons.refreshes, 0);
              expect(
                identical(container.read(downstreamsProvider), initialCache),
                isTrue,
              );
              await finishNew();
            }
            expect(newCompleted, isTrue);
            expect(requests, hasLength(3));
            expect(requests.take(2).map((request) => request.method), [
              mutation == 'add' ? 'POST' : 'DELETE',
              mutation == 'add' ? 'POST' : 'DELETE',
            ]);
            for (var index = 0; index < 2; index++) {
              final request = requests[index];
              final model = index == 0 ? 'old' : 'new';
              expect(
                request.url.toString(),
                'http://daemon.test/api/downstreams/ds/models${mutation == 'add' ? '' : '/$model'}',
              );
              if (mutation == 'add') {
                expect(jsonDecode(request.body), {'model_id': model});
              } else {
                expect(request.body, isEmpty);
              }
            }
            expect(requests.last.method, 'GET');
            expect(
              requests.last.url.toString(),
              'http://daemon.test/api/downstreams',
            );
            expect(requests.last.body, isEmpty);
            expect(icons.refreshes, 1);
            expect(
              container
                  .read(downstreamsProvider)
                  .requireValue
                  .single
                  .outputModelIds,
              confirmedModels,
            );
          },
        );
      }
    }
  }

  for (final mutation in ['add', 'remove']) {
    for (final outcome in ['success', 'rejected', 'transport']) {
      test('model $mutation tolerates same-session metadata: $outcome', () async {
        final response = Completer<http.Response>();
        final entered = Completer<void>();
        final requests = <http.Request>[];
        final transportFailure = http.ClientException(
          'original transport failure',
        );
        final client = ApiClient(
          client: MockClient((request) async {
            requests.add(request);
            if (request.method == (mutation == 'add' ? 'POST' : 'DELETE')) {
              entered.complete();
              return response.future;
            }
            return http.Response(
              '[{"id":"ds","output_model_ids":${mutation == 'add' ? '["model"]' : '[]'}}]',
              200,
            );
          }),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final session = _Connection(null);
        final icons = _IconIndex();
        final container = ProviderContainer(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(() => session),
            downstreamsProvider.overrideWith(_Downstreams.new),
            iconIndexInfoProvider.overrideWith(() => icons),
            apiClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);
        container.read(iconIndexInfoProvider);
        final notifier = container.read(downstreamsProvider.notifier);
        final cache = container.read(downstreamsProvider);
        final original = container.read(connection.connectionNotifierProvider);
        final action = mutation == 'add'
            ? notifier.addModelId('ds', 'model')
            : notifier.removeModelId('ds', 'model');
        final assertion = outcome == 'success'
            ? expectLater(action, completes)
            : expectLater(
                action,
                outcome == 'transport'
                    ? throwsA(same(transportFailure))
                    : throwsA(
                        isA<Exception>().having(
                          (error) => error.toString(),
                          'original error',
                          'Exception: Downstream error: denied',
                        ),
                      ),
              );
        await entered.future;
        session.replace(
          original.copyWith(
            daemonVersion: const DaemonVersion(version: 'v0.11.0'),
            isResuming: true,
            isReconnecting: true,
          ),
        );
        final updated = container.read(connection.connectionNotifierProvider);
        expect(identical(updated.config, original.config), isTrue);
        expect(updated.token, original.token);
        expect(updated.isConnected, isTrue);
        expect(updated.daemonVersion.version, 'v0.11.0');
        expect(updated.isResuming, isTrue);
        expect(updated.isReconnecting, isTrue);
        if (outcome == 'transport') {
          response.completeError(transportFailure);
        } else {
          response.complete(
            http.Response(
              outcome == 'rejected' ? '{"error":"denied"}' : '{"id":"ds"}',
              outcome == 'rejected' ? 403 : 200,
            ),
          );
        }
        await assertion;
        expect(requests, hasLength(outcome == 'success' ? 2 : 1));
        expect(requests.first.method, mutation == 'add' ? 'POST' : 'DELETE');
        expect(
          requests.first.url.toString(),
          'http://daemon.test/api/downstreams/ds/models${mutation == 'add' ? '' : '/model'}',
        );
        if (mutation == 'add') {
          expect(jsonDecode(requests.first.body), {'model_id': 'model'});
        } else {
          expect(requests.first.body, isEmpty);
        }
        expect(icons.refreshes, outcome == 'success' ? 1 : 0);
        if (outcome == 'success') {
          expect(requests.last.method, 'GET');
          expect(
            requests.last.url.toString(),
            'http://daemon.test/api/downstreams',
          );
          expect(requests.last.body, isEmpty);
          expect(
            container
                .read(downstreamsProvider)
                .requireValue
                .single
                .outputModelIds,
            mutation == 'add' ? ['model'] : isEmpty,
          );
        } else {
          expect(identical(container.read(downstreamsProvider), cache), isTrue);
        }
      });
    }
  }

  for (final outcome in ['success', 'rejected', 'transport']) {
    test('disposed model add ignores response: $outcome', () async {
      final response = Completer<http.Response>();
      final entered = Completer<void>();
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          entered.complete();
          return response.future;
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final icons = _IconIndex();
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection('v0.11.0'),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          iconIndexInfoProvider.overrideWith(() => icons),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      container.read(iconIndexInfoProvider);
      final notifier = container.read(downstreamsProvider.notifier);
      final assertion = expectLater(
        notifier.addModelId('ds', 'model'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('disposed'), contains('original daemon')),
          ),
        ),
      );
      await entered.future;
      container.dispose();
      if (outcome == 'transport') {
        response.completeError(http.ClientException('late transport failure'));
      } else {
        response.complete(
          http.Response(
            outcome == 'rejected' ? '{"error":"denied"}' : '{"id":"ds"}',
            outcome == 'rejected' ? 403 : 200,
          ),
        );
      }
      await assertion;
      await expectLater(
        notifier.addModelId('ds', 'another'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('disposed'),
          ),
        ),
      );
      expect(requests, hasLength(1));
      expect(requests.single.method, 'POST');
      expect(
        requests.single.url.toString(),
        'http://daemon.test/api/downstreams/ds/models',
      );
      expect(jsonDecode(requests.single.body), {'model_id': 'model'});
      expect(icons.refreshes, 0);
    });
  }

  for (final scenario in [
    'disconnect',
    'token',
    'config',
    'rejected',
    'disconnect rejected',
    'token rejected',
    'config rejected',
    'transport',
    'disconnect transport',
    'token transport',
    'config transport',
    'disconnect-roundtrip',
    'disconnect-roundtrip rejected',
    'disconnect-roundtrip transport',
    'token-roundtrip',
    'config-roundtrip',
  ]) {
    final rejected = scenario.contains('rejected');
    final transportFailure = http.ClientException('original transport failure');
    test('model add completion safety: $scenario', () async {
      final response = Completer<http.Response>();
      final entered = Completer<void>();
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'POST') {
            entered.complete();
            return response.future;
          }
          return http.Response('[]', 200);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final session = _Connection('v0.11.0');
      final icons = _IconIndex();
      final downstreams = _Downstreams();
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(() => session),
          downstreamsProvider.overrideWith(() => downstreams),
          iconIndexInfoProvider.overrideWith(() => icons),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      container.read(iconIndexInfoProvider);
      container.read(downstreamsProvider);
      final action = downstreams.addModelId('ds', 'model');
      final assertion = expectLater(
        action,
        scenario == 'transport'
            ? throwsA(same(transportFailure))
            : scenario == 'rejected'
            ? throwsA(
                isA<Exception>().having(
                  (error) => error.toString(),
                  'original error',
                  'Exception: Downstream error: denied',
                ),
              )
            : throwsA(
                isA<StateError>().having(
                  (error) => error.message,
                  'message',
                  contains('original daemon'),
                ),
              ),
      );
      await entered.future;
      final original = container.read(connection.connectionNotifierProvider);
      switch (scenario.split(' ').first) {
        case 'disconnect':
        case 'disconnect-roundtrip':
          session.replace(original.copyWith(isConnected: false));
        case 'token':
        case 'token-roundtrip':
          session.replace(original.copyWith(token: 'replacement'));
        case 'config':
        case 'config-roundtrip':
          session.replace(
            original.copyWith(
              config: ConnectionConfig(host: 'replacement', port: 11510),
            ),
          );
      }
      if (scenario.contains('roundtrip')) {
        session.replace(original);
        expect(
          identical(
            container.read(connection.connectionNotifierProvider),
            original,
          ),
          isTrue,
        );
      }
      final replacementCache = AsyncData<List<Downstream>>([
        Downstream(
          id: 'ds',
          name: 'replacement',
          baseUrl: 'https://replacement',
          createdAt: DateTime(2026),
        ),
      ]);
      downstreams.replaceForTest(replacementCache);
      if (scenario.contains('transport')) {
        response.completeError(transportFailure);
      } else {
        response.complete(
          http.Response(
            rejected ? '{"error":"denied"}' : '{"id":"ds"}',
            rejected ? 403 : 200,
          ),
        );
      }
      await assertion;
      expect(requests, hasLength(1));
      expect(requests.single.method, 'POST');
      expect(
        requests.single.url.toString(),
        'http://daemon.test/api/downstreams/ds/models',
      );
      expect(jsonDecode(requests.single.body), {'model_id': 'model'});
      expect(icons.refreshes, 0);
      expect(
        identical(container.read(downstreamsProvider), replacementCache),
        isTrue,
      );
    });
  }

  for (final version in ['v0.10.4', 'v0.11.0', null]) {
    for (final remove in [false, true]) {
      test(
        'model ${remove ? 'remove' : 'add'} connection preflight and recovery: $version',
        () async {
          final requests = <http.Request>[];
          final client = ApiClient(
            client: MockClient((request) async {
              requests.add(request);
              return http.Response(
                request.method == 'GET'
                    ? (remove
                          ? '[{"id":"ds","output_model_ids":[]}]'
                          : '[{"id":"ds","output_model_ids":["model"]}]')
                    : '{"id":"ds"}',
                200,
              );
            }),
            baseUrl: 'http://daemon.test',
          );
          addTearDown(client.dispose);
          var clientReads = 0;
          final session = _Connection(version);
          final icons = _IconIndex();
          final container = ProviderContainer(
            overrides: [
              connection.connectionNotifierProvider.overrideWith(() => session),
              downstreamsProvider.overrideWith(_Downstreams.new),
              iconIndexInfoProvider.overrideWith(() => icons),
              apiClientProvider.overrideWith((ref) {
                clientReads++;
                return client;
              }),
            ],
          );
          addTearDown(container.dispose);
          container.read(iconIndexInfoProvider);
          final notifier = container.read(downstreamsProvider.notifier);
          final cache = container.read(downstreamsProvider);
          final original = container.read(
            connection.connectionNotifierProvider,
          );
          session.replace(original.copyWith(isConnected: false));
          Future<void> mutate() => remove
              ? notifier.removeModelId('ds', 'model')
              : notifier.addModelId('ds', 'model');
          await expectLater(mutate(), throwsStateError);
          expect(clientReads, 0);
          expect(requests, isEmpty);
          expect(icons.refreshes, 0);
          expect(identical(container.read(downstreamsProvider), cache), isTrue);
          session.replace(original);
          await mutate();
          expect(clientReads, 1);
          expect(requests, hasLength(2));
          expect(requests[0].method, remove ? 'DELETE' : 'POST');
          expect(
            requests[0].url.toString(),
            remove
                ? 'http://daemon.test/api/downstreams/ds/models/model'
                : 'http://daemon.test/api/downstreams/ds/models',
          );
          if (remove) {
            expect(requests[0].body, isEmpty);
          } else {
            expect(jsonDecode(requests[0].body), {'model_id': 'model'});
          }
          expect(requests[1].method, 'GET');
          expect(
            requests[1].url.toString(),
            'http://daemon.test/api/downstreams',
          );
          expect(requests[1].body, isEmpty);
          expect(icons.refreshes, 1);
          expect(
            container
                .read(downstreamsProvider)
                .requireValue
                .single
                .outputModelIds,
            remove ? <String>[] : ['model'],
          );
        },
      );
    }
  }
  for (final version in ['v0.10.4', 'v0.11.0', null]) {
    test(
      'discovery connection preflight preserves compatibility: $version',
      () async {
        final requests = <http.Request>[];
        final client = ApiClient(
          client: MockClient((request) async {
            requests.add(request);
            return http.Response('{"model_ids":["discovered"]}', 200);
          }),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final session = _Connection(version);
        final container = ProviderContainer(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(() => session),
            downstreamsProvider.overrideWith(_Downstreams.new),
            apiClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);
        final notifier = container.read(downstreamsProvider.notifier);
        final cache = container.read(downstreamsProvider);
        final original = container.read(connection.connectionNotifierProvider);
        session.replace(original.copyWith(isConnected: false));
        await expectLater(notifier.fetchModels('ds'), throwsStateError);
        expect(requests, isEmpty);
        expect(identical(container.read(downstreamsProvider), cache), isTrue);
        session.replace(original);
        expect(await notifier.fetchModels('ds'), ['discovered']);
        expect(requests, hasLength(1));
        expect(requests.single.method, 'POST');
        expect(
          requests.single.url.toString(),
          'http://daemon.test/api/downstreams/ds/fetch-models',
        );
        expect(requests.single.body, isEmpty);
        expect(identical(container.read(downstreamsProvider), cache), isTrue);
      },
    );
  }

  for (final fails in [false, true]) {
    test(
      'toggle refreshes dependent routing only after success: $fails',
      () async {
        final aliases = _Aliases();
        final rules = _Rules();
        final client = ApiClient(
          client: MockClient(
            (r) async => http.Response(
              r.method == 'GET'
                  ? '[]'
                  : fails
                  ? '{"error":"rejected"}'
                  : '{"id":"ds"}',
              r.method == 'PUT' && fails ? 400 : 200,
            ),
          ),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final container = ProviderContainer(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(
              () => _Connection('v0.11.0'),
            ),
            downstreamsProvider.overrideWith(_Downstreams.new),
            aliasesProvider.overrideWith(() => aliases),
            rulesProvider.overrideWith(() => rules),
            apiClientProvider.overrideWithValue(client),
          ],
        );
        addTearDown(container.dispose);
        // Build both spies before the failed action as well.
        container.read(aliasesProvider);
        container.read(rulesProvider);
        final action = container
            .read(downstreamsProvider.notifier)
            .setEnabled('ds', false);
        if (fails) {
          await expectLater(action, throwsException);
        } else {
          await action;
        }
        expect(aliases.refreshes, fails ? 0 : 1);
        expect(rules.refreshes, fails ? 0 : 1);
      },
    );
  }

  for (final scenario in ['disconnected path', 'clear paths', 'invalid path']) {
    test('path intent safety: $scenario', () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(
            r.method == 'GET'
                ? '[{"id":"ds","format_paths":{}}]'
                : '{"id":"ds","format_paths":{}}',
            200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection('v0.11.0'),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          aliasesProvider.overrideWith(_Aliases.new),
          rulesProvider.overrideWith(_Rules.new),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final cached = container.read(downstreamsProvider);
      if (scenario == 'disconnected path') {
        (container.read(connection.connectionNotifierProvider.notifier)
                as _Connection)
            .replace(
              const connection.ConnectionState(
                config: ConnectionConfig(host: '127.0.0.1', port: 11510),
                isConnected: false,
                daemonVersion: DaemonVersion(version: 'v0.11.0'),
              ),
            );
      }
      final action = container
          .read(downstreamsProvider.notifier)
          .saveFormatPaths(
            'ds',
            scenario == 'invalid path'
                ? {'openai_responses': '//host/responses'}
                : {},
          );
      if (scenario == 'clear paths') {
        await action;
        expect(requests.map((r) => r.method), ['PUT', 'GET']);
        expect(jsonDecode(requests.first.body), {'format_paths': {}});
        expect(
          container.read(downstreamsProvider).value!.single.formatPaths,
          isEmpty,
        );
      } else {
        await expectLater(
          action,
          scenario == 'invalid path' ? throwsArgumentError : throwsStateError,
        );
        expect(requests, isEmpty);
        expect(identical(container.read(downstreamsProvider), cached), isTrue);
      }
    });
  }

  for (final scenario in [
    'success',
    'legacy',
    'unknown',
    'session change',
    'server error',
  ]) {
    test('path provider save: $scenario', () async {
      final requests = <http.Request>[];
      late ProviderContainer container;
      final client = ApiClient(
        client: MockClient((r) async {
          requests.add(r);
          if (scenario == 'session change') {
            (container.read(connection.connectionNotifierProvider.notifier)
                    as _Connection)
                .replace(
                  const connection.ConnectionState(
                    config: ConnectionConfig(host: 'other', port: 11510),
                    isConnected: true,
                    token: 'other',
                    daemonVersion: DaemonVersion(version: 'v0.11.0'),
                  ),
                );
          }
          return http.Response(
            scenario == 'server error'
                ? '{"error":"path rejected"}'
                : r.method == 'GET'
                ? '[{"id":"ds","format_paths":{"openai_responses":"/responses"}}]'
                : '{"id":"ds","format_paths":{"openai_responses":"/responses"}}',
            scenario == 'server error' ? 400 : 200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection(
              scenario == 'legacy'
                  ? 'v0.10.4'
                  : scenario == 'unknown'
                  ? null
                  : 'v0.11.0',
            ),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          aliasesProvider.overrideWith(_Aliases.new),
          rulesProvider.overrideWith(_Rules.new),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final cached = container.read(downstreamsProvider);
      final action = container
          .read(downstreamsProvider.notifier)
          .saveFormatPaths('ds', {'openai_responses': '/responses'});
      if (scenario == 'success') {
        await action;
        expect(requests.map((r) => r.method), ['PUT', 'GET']);
        expect(container.read(downstreamsProvider).value!.single.formatPaths, {
          'openai_responses': '/responses',
        });
      } else {
        await expectLater(
          action,
          throwsA(
            predicate<Object>(
              (e) => e.toString().contains(
                scenario == 'session change'
                    ? 'original daemon'
                    : scenario == 'server error'
                    ? 'path rejected'
                    : 'capability',
              ),
            ),
          ),
        );
        expect(
          requests.map((r) => r.method),
          ['legacy', 'unknown'].contains(scenario) ? <String>[] : ['PUT'],
        );
        expect(identical(container.read(downstreamsProvider), cached), isTrue);
      }
      if (requests.isNotEmpty) {
        expect(jsonDecode(requests.first.body), {
          'format_paths': {'openai_responses': '/responses'},
        });
      }
    });
  }

  for (final scenario in [
    'disconnected',
    'disconnect during write',
    'token change',
    'config change',
    'server error',
  ]) {
    test('toggle safety: $scenario preserves cached state', () async {
      final requests = <http.Request>[];
      late ProviderContainer container;
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          final notifier =
              container.read(connection.connectionNotifierProvider.notifier)
                  as _Connection;
          if (scenario != 'server error') {
            notifier.replace(
              connection.ConnectionState(
                config: scenario == 'config change'
                    ? const ConnectionConfig(host: 'other.test', port: 11510)
                    : container
                          .read(connection.connectionNotifierProvider)
                          .config,
                isConnected: scenario != 'disconnect during write',
                token: scenario == 'token change' ? 'new-admin' : 'admin',
                daemonVersion: const DaemonVersion(version: 'v0.11.0'),
              ),
            );
          }
          return http.Response(
            scenario == 'server error'
                ? '{"error":"toggle rejected"}'
                : '{"id":"ds","is_enabled":false}',
            scenario == 'server error' ? 400 : 200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      container = ProviderContainer(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection('v0.11.0'),
          ),
          downstreamsProvider.overrideWith(_Downstreams.new),
          aliasesProvider.overrideWith(_Aliases.new),
          rulesProvider.overrideWith(_Rules.new),
          apiClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final cached = container.read(downstreamsProvider);
      if (scenario == 'disconnected') {
        (container.read(connection.connectionNotifierProvider.notifier)
                as _Connection)
            .replace(
              const connection.ConnectionState(
                config: ConnectionConfig(host: '127.0.0.1', port: 11510),
                isConnected: false,
              ),
            );
      }
      await expectLater(
        container.read(downstreamsProvider.notifier).setEnabled('ds', false),
        throwsA(
          predicate<Object>(
            (e) => e.toString().contains(
              scenario == 'disconnected'
                  ? 'No daemon connected'
                  : scenario == 'server error'
                  ? 'toggle rejected'
                  : 'original daemon',
            ),
          ),
        ),
      );
      expect(
        requests.map((r) => r.method),
        scenario == 'disconnected' ? <String>[] : ['PUT'],
      );
      expect(identical(container.read(downstreamsProvider), cached), isTrue);
    });
  }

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
          aliasesProvider.overrideWith(_Aliases.new),
          rulesProvider.overrideWith(_Rules.new),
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
          aliasesProvider.overrideWith(_Aliases.new),
          rulesProvider.overrideWith(_Rules.new),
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

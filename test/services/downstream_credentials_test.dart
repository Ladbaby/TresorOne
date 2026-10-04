import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/services/downstream_service.dart';

void main() {
  test(
    'OAuth routes use saved recipe and consume daemon status without tokens',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        baseUrl: 'http://daemon.test',
        client: MockClient((r) async {
          requests.add(r);
          if (r.method == 'DELETE') return http.Response('', 204);
          return http.Response(
            jsonEncode({
              'status': 'failed',
              'connected': false,
              'has_token': true,
              'needs_login': true,
              'expires_at': '2026-10-01T00:00:00Z',
              'error': 'Reconnect required',
              'provider': 'codex',
              'flow': 'device',
              'verification_url': 'https://verify.test',
              'user_code': 'ABC',
              'authorize_url': 'https://authorize.test',
              'redirect_uri': 'http://localhost/callback',
            }),
            200,
          );
        }),
      );
      addTearDown(client.dispose);
      final service = DownstreamService(client);
      const id = 'provider /?#';
      final start = await service.startOAuth(id);
      expect(start.verificationUrl, 'https://verify.test');
      expect(start.userCode, 'ABC');
      expect(start.authorizeUrl, 'https://authorize.test');
      expect(start.redirectUri, 'http://localhost/callback');
      final status = await service.oauthStatus(id);
      expect(status.status, 'failed');
      expect(status.connected, isFalse);
      expect(status.hasToken, isTrue);
      expect(status.needsLogin, isTrue);
      expect(status.error, 'Reconnect required');
      expect(status.provider, 'codex');
      expect(status.flow, 'device');
      expect(status.expiresAt, '2026-10-01T00:00:00Z');
      await service.disconnectOAuth(id);
      expect(requests.map((r) => r.method), ['POST', 'GET', 'DELETE']);
      expect(requests.map((r) => r.url.pathSegments), [
        ['api', 'downstreams', id, 'oauth', 'start'],
        ['api', 'downstreams', id, 'oauth-status'],
        ['api', 'downstreams', id, 'oauth'],
      ]);
      expect(requests.first.body, isEmpty);
    },
  );

  test(
    'creation rejects disabled intent; disable requires saved PUT',
    () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        client: MockClient((request) async {
          requests.add(request);
          final enabled = request.method == 'POST';
          return http.Response(
            jsonEncode({'id': 'ds', 'is_enabled': enabled}),
            200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final service = DownstreamService(client);
      final draft = Downstream(
        id: 'ds',
        name: 'Provider',
        baseUrl: 'https://provider.test',
        isEnabled: false,
        createdAt: DateTime(2026),
      );
      for (final contract in DownstreamAuthContract.values) {
        await expectLater(
          service.create(draft, contract: contract),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'guidance',
              contains('Create first, then disable'),
            ),
          ),
        );
      }
      expect(requests, isEmpty);
      final created = await service.create(draft.copyWith(isEnabled: true));
      expect(created.isEnabled, isTrue);
      expect(requests.single.method, 'POST');
      expect(
        (jsonDecode(requests.single.body) as Map).containsKey('is_enabled'),
        isFalse,
      );
      final disabled = await service.setEnabled(created.id, false);
      expect(disabled.isEnabled, isFalse);
      expect(requests.last.method, 'PUT');
      expect(requests.last.url.path, '/api/downstreams/ds');
      expect(jsonDecode(requests.last.body), {'is_enabled': false});
    },
  );

  test(
    'collection edits reconcile deltas and omit unchanged collections',
    () async {
      final methods = <String>[];
      final bodies = <Map<String, dynamic>>[];
      final baseline = Downstream(
        id: 'ds',
        name: 'Before',
        baseUrl: 'https://provider.test',
        apiFormats: ['openai'],
        outputModelIds: ['keep', 'remove'],
        formatUrls: {'openai': 'https://old'},
        createdAt: DateTime(2026),
      );
      final latest = baseline.copyWith(
        apiFormats: ['openai', 'gemini'],
        outputModelIds: ['keep', 'remove', 'concurrent'],
        formatUrls: {'openai': 'https://old', 'gemini': 'https://concurrent'},
      );
      final client = ApiClient(
        client: MockClient((r) async {
          methods.add(r.method);
          if (r.method == 'PUT') {
            bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
          }
          return http.Response(jsonEncode(latest.toJson()), 200);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final service = DownstreamService(client);
      await service.update(
        baseline.copyWith(name: 'Renamed'),
        baseline: baseline,
      );
      expect(methods, ['PUT']);
      expect(bodies.single, {
        'name': 'Renamed',
        'base_url': 'https://provider.test',
      });
      await service.update(
        baseline.copyWith(
          apiFormats: ['anthropic'],
          outputModelIds: ['keep', 'new'],
          formatUrls: {},
        ),
        baseline: baseline,
      );
      expect(methods, ['PUT', 'GET', 'PUT']);
      expect(bodies.last, {
        'name': 'Before',
        'base_url': 'https://provider.test',
        'api_formats': ['gemini', 'anthropic'],
        'output_model_ids': ['keep', 'concurrent', 'new'],
        'format_urls': {'gemini': 'https://concurrent'},
      });
      await service.update(latest.copyWith(formatUrls: {}), baseline: latest);
      expect(bodies.last['format_urls'], isEmpty);
      final count = bodies.length;
      await expectLater(
        service.update(
          baseline.copyWith(apiFormats: []),
          baseline: baseline,
          validateSession: () {
            if (methods.last == 'GET') throw StateError('changed');
          },
        ),
        throwsStateError,
      );
      expect(bodies.length, count);
    },
  );

  for (final contract in DownstreamAuthContract.values) {
    test('update credential intent uses contract $contract', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = ApiClient(
        client: MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
          return http.Response('{"id":"ds"}', 200);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final service = DownstreamService(client);
      final ds = Downstream(
        id: 'ds',
        name: 'Renamed',
        baseUrl: 'https://provider.test',
        createdAt: DateTime(2026),
      );
      await service.update(ds, contract: contract);
      // Unmasked legacy and nested read-back secrets are not edit intent.
      await service.update(ds.copyWith(apiKey: 'existing'), contract: contract);
      await service.update(
        ds.copyWith(auth: DownstreamAuth.apiKey('existing')),
        contract: contract,
      );
      await service.update(ds.copyWith(apiKey: '***'), contract: contract);
      await service.update(
        ds.copyWith(
          auth: DownstreamAuth.fromJson({
            'type': 'oauth',
            'client_secret': '***',
            'future_field': true,
          }),
        ),
        contract: contract,
      );
      for (final body in bodies) {
        expect(body.containsKey('auth'), isFalse);
        expect(body.containsKey('api_key'), isFalse);
      }
      await expectLater(
        service.update(ds, apiKeyChange: '***', contract: contract),
        throwsArgumentError,
      );
      final future = service.update(
        ds.copyWith(apiKey: 'old'),
        apiKeyChange: 'new',
        contract: contract,
      );
      if (contract == DownstreamAuthContract.unknown) {
        await expectLater(future, throwsStateError);
        expect(bodies.length, 5);
      } else {
        await future;
        expect(bodies.last, {
          'name': 'Renamed',
          'base_url': 'https://provider.test',
          if (contract == DownstreamAuthContract.nestedAuth)
            'auth': {'type': 'api_key', 'api_key': 'new'}
          else
            'api_key': 'new',
        });
      }
    });
  }

  for (final contract in DownstreamAuthContract.values) {
    test('creation selects credential schema $contract', () async {
      var calls = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          calls++;
          expect(request.method, 'POST');
          expect(request.url.toString(), 'http://daemon.test/api/downstreams');
          expect(jsonDecode(request.body), {
            'id': 'ds',
            'name': 'Provider',
            'base_url': 'https://provider.test',
            'api_formats': [],
            'output_model_ids': [],
            'format_urls': {},
            if (contract == DownstreamAuthContract.nestedAuth)
              'auth': {'type': 'api_key', 'api_key': 'draft-key'}
            else
              'api_key': 'draft-key',
          });
          return http.Response('{"id":"ds"}', 201);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final future = DownstreamService(client).create(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://provider.test',
          apiKey: 'draft-key',
          createdAt: DateTime(2026),
        ),
        contract: contract,
      );
      if (contract == DownstreamAuthContract.unknown) {
        await expectLater(future, throwsStateError);
        expect(calls, 0);
      } else {
        await future;
        expect(calls, 1);
      }
    });
  }

  test(
    'nested static auth creation uses only intentional API-key fields',
    () async {
      final client = ApiClient(
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['auth'], {'type': 'api_key', 'api_key': 'typed-key'});
          expect(body.containsKey('api_key'), isFalse);
          return http.Response('{"id":"ds"}', 201);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      await DownstreamService(client).create(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          auth: DownstreamAuth.fromJson({
            'type': 'api_key',
            'api_key': 'typed-key',
            'client_secret': 'irrelevant',
          }),
          createdAt: DateTime(2026),
        ),
        contract: DownstreamAuthContract.nestedAuth,
      );
    },
  );

  test('creation rejects masked keys and legacy OAuth without HTTP', () async {
    final client = ApiClient(
      client: MockClient((_) async => fail('No request allowed')),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    final service = DownstreamService(client);
    final ds = Downstream(
      id: 'ds',
      name: 'Provider',
      baseUrl: 'https://provider.test',
      apiKey: '***',
      createdAt: DateTime(2026),
    );
    await expectLater(
      service.create(ds, contract: DownstreamAuthContract.nestedAuth),
      throwsArgumentError,
    );
    await expectLater(
      service.create(
        ds.copyWith(auth: DownstreamAuth.fromJson({'type': 'oauth'})),
        contract: DownstreamAuthContract.legacyApiKey,
      ),
      throwsStateError,
    );
  });

  for (final contract in [
    DownstreamAuthContract.legacyApiKey,
    DownstreamAuthContract.nestedAuth,
  ]) {
    for (final key in ['replacement-key', '']) {
      test(
        'intentional key save $contract with empty=${key.isEmpty}',
        () async {
          var calls = 0;
          final expected = contract == DownstreamAuthContract.legacyApiKey
              ? {'api_key': key}
              : {
                  'auth': {'type': 'api_key', 'api_key': key},
                };
          final client = ApiClient(
            client: MockClient((request) async {
              calls++;
              expect(request.method, 'PUT');
              expect(
                request.url.toString(),
                'http://daemon.test/api/downstreams/ds',
              );
              expect(jsonDecode(request.body), expected);
              return http.Response(jsonEncode({'id': 'ds', ...expected}), 200);
            }),
            baseUrl: 'http://daemon.test',
          );
          addTearDown(client.dispose);
          final result = await DownstreamService(
            client,
          ).saveApiKey('ds', key, contract: contract);
          expect(result.apiKey, key);
          expect(calls, 1);
        },
      );
    }
  }

  test('credential save encodes provider ID as one path segment', () async {
    const id = 'provider/a?b#c';
    final client = ApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'http://daemon.test/api/downstreams/provider%2Fa%3Fb%23c',
        );
        expect(request.url.query, isEmpty);
        expect(request.url.fragment, isEmpty);
        return http.Response('{"id":"provider/a?b#c"}', 200);
      }),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    await DownstreamService(
      client,
    ).saveApiKey(id, 'new', contract: DownstreamAuthContract.nestedAuth);
  });

  test('unknown contract and mask never issue a credential write', () {
    final client = ApiClient(
      client: MockClient((_) async => fail('No HTTP request permitted')),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    final service = DownstreamService(client);
    expect(
      () => service.saveApiKey(
        'ds',
        'new',
        contract: DownstreamAuthContract.unknown,
      ),
      throwsStateError,
    );
    for (final contract in DownstreamAuthContract.values) {
      expect(
        () => service.saveApiKey('ds', '***', contract: contract),
        throwsArgumentError,
      );
    }
  });

  test(
    'credential write errors surface without retrying a different schema',
    () async {
      var calls = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          calls++;
          expect(jsonDecode(request.body), {
            'auth': {'type': 'api_key', 'api_key': 'new'},
          });
          return http.Response('{"error":"invalid auth"}', 400);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      await expectLater(
        DownstreamService(
          client,
        ).saveApiKey('ds', 'new', contract: DownstreamAuthContract.nestedAuth),
        throwsException,
      );
      expect(calls, 1);
    },
  );
}

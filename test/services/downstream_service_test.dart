import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/services/downstream_service.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late ApiClient apiClient;
  late DownstreamService service;

  final testDate = DateTime(2026, 1, 1);

  setUp(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    registerFallbackValue(<String, String>{});
    registerFallbackValue(<String, dynamic>{});
    mockClient = MockHttpClient();
    apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
    );
    service = DownstreamService(apiClient);
  });

  test(
    'provider OAuth failures stay separate from admin authentication',
    () async {
      var adminFailures = 0;
      apiClient.setToken('admin-session');
      apiClient.onAuthError = () async {
        adminFailures++;
      };
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'status': 'failed',
            'has_token': true,
            'needs_login': true,
            'error': 'upstream returned 401',
            'access_token': 'must-not-be-exposed',
            'refresh_token': 'must-not-be-exposed',
          }),
          200,
        ),
      );
      final status = await service.oauthStatus('provider');
      expect(status.status, 'failed');
      expect(status.hasToken, isTrue);
      expect(adminFailures, 0);
      expect(apiClient.token, 'admin-session');
      for (final code in [400, 502, 503]) {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => http.Response('{"error":"provider login failed"}', code),
        );
        await expectLater(
          service.startOAuth('provider'),
          throwsA(
            predicate(
              (error) => error.toString().contains('Provider OAuth error'),
            ),
          ),
        );
        expect(adminFailures, 0);
        expect(apiClient.token, 'admin-session');
      }
      // An actual daemon HTTP 401 must still trigger the admin-session handler.
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"error":"unauthorized"}', 401));
      await expectLater(service.oauthStatus('provider'), throwsException);
      expect(adminFailures, 1);
    },
  );

  test('OAuth recipe replacement has explicit secret intent', () async {
    when(
      () => mockClient.get(any(), headers: any(named: 'headers')),
    ).thenAnswer(
      (_) async =>
          http.Response('{"auth":{"type":"oauth","client_secret":"***"}}', 200),
    );
    when(
      () => mockClient.put(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('{}', 200));
    final recipe = DownstreamAuth.fromJson({
      'type': 'oauth',
      'flow': 'device',
      'client_secret': 'stale',
      'scopes': ['openid', 'offline_access'],
      'future_field': {'value': 1},
    });
    for (final intent in [
      const SecretIntent.preserve(),
      const SecretIntent.change('new-secret'),
      const SecretIntent.clear(),
    ]) {
      await service.saveOAuthRecipe('provider', recipe, clientSecret: intent);
    }
    final writes = verify(
      () => mockClient.put(
        any(),
        headers: any(named: 'headers'),
        body: captureAny(named: 'body'),
      ),
    ).captured;
    expect(writes.map((body) => jsonDecode(body as String)), [
      for (final secret in ['***', 'new-secret', ''])
        {
          'auth': {
            'type': 'oauth',
            'flow': 'device',
            'scopes': 'openid offline_access',
            'future_field': {'value': 1},
            'client_secret': secret,
          },
        },
    ]);
    verify(
      () => mockClient.get(any(), headers: any(named: 'headers')),
    ).called(1);
    for (final secret in ['***', '']) {
      await expectLater(
        service.saveOAuthRecipe(
          'provider',
          recipe,
          clientSecret: SecretIntent.change(secret),
        ),
        throwsArgumentError,
      );
    }
    verifyNoMoreInteractions(mockClient);
  });

  test(
    'preserve rejects unavailable OAuth secrets without replacing auth',
    () async {
      for (final auth in [
        {'type': 'api_key'},
        {'type': 'oauth'},
        {'type': 'oauth', 'client_secret': null},
      ]) {
        when(
          () => mockClient.get(any(), headers: any(named: 'headers')),
        ).thenAnswer(
          (_) async => http.Response(jsonEncode({'auth': auth}), 200),
        );
        await expectLater(
          service.saveOAuthRecipe(
            'provider',
            DownstreamAuth.fromJson({'type': 'oauth'}),
            clientSecret: const SecretIntent.preserve(),
          ),
          throwsStateError,
        );
      }
      verifyNever(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      );
    },
  );

  testWidgets('OAuth start has a bounded, request-local timeout', (
    tester,
  ) async {
    apiClient.setTimeout(const Duration(seconds: 1));
    final response = Completer<http.Response>();
    when(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) => response.future);
    Object? failure;
    var completed = false;
    final login = service
        .startOAuth('provider')
        .then<void>(
          (_) => completed = true,
          onError: (Object error) {
            failure = error;
            completed = true;
          },
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 29));
    expect(completed, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(completed, isTrue);
    expect(failure, isA<TimeoutException>());
    await login;
    response.complete(http.Response('{"status":"pending"}', 200));
    await tester.pump();
    expect(failure, isA<TimeoutException>());

    final statusResponse = Completer<http.Response>();
    when(
      () => mockClient.get(any(), headers: any(named: 'headers')),
    ).thenAnswer((_) => statusResponse.future);
    Object? statusFailure;
    final status = service
        .oauthStatus('provider')
        .then<void>((_) {}, onError: (Object error) => statusFailure = error);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(statusFailure, isA<TimeoutException>());
    await status;
    statusResponse.complete(http.Response('{"status":"pending"}', 200));
    await tester.pump();
  });

  test(
    'resource get update delete encode IDs without altering update fields',
    () async {
      const id = 'team/provider ?#%模型';
      final ds = Downstream(
        id: id,
        name: 'Provider',
        baseUrl: 'https://test',
        auth: DownstreamAuth.fromJson({'type': 'oauth', 'flow': 'device'}),
        apiFormats: const ['openai_responses'],
        outputModelIds: const ['model'],
        formatPaths: const {'openai_responses': '/responses'},
        createdAt: testDate,
      );
      final response = jsonEncode(ds.toJson());
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          response,
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          response,
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      when(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('', 204));
      expect(await service.get(id), ds);
      expect(await service.update(ds), ds);
      await service.delete(id);
      final getUri =
          verify(
                () => mockClient.get(
                  captureAny(),
                  headers: any(named: 'headers'),
                ),
              ).captured.single
              as Uri;
      final update = verify(
        () => mockClient.put(
          captureAny(),
          headers: any(named: 'headers'),
          body: captureAny(named: 'body'),
        ),
      ).captured;
      final deleteUri =
          verify(
                () => mockClient.delete(
                  captureAny(),
                  headers: any(named: 'headers'),
                ),
              ).captured.single
              as Uri;
      for (final uri in [getUri, update[0] as Uri, deleteUri]) {
        expect(
          uri.toString(),
          'http://127.0.0.1:11510/api/downstreams/${Uri.encodeComponent(id)}',
        );
        expect(uri.pathSegments, ['api', 'downstreams', id]);
        expect(uri.query, isEmpty);
        expect(uri.fragment, isEmpty);
      }
      expect(jsonDecode(update[1] as String), {
        'name': 'Provider',
        'base_url': 'https://test',
      });
      verifyNoMoreInteractions(mockClient);
    },
  );

  test('key reveal encodes ID and retains only the fixed reveal query', () async {
    const id = 'team/provider ?reveal=0#%模型';
    when(
      () => mockClient.get(any(), headers: any(named: 'headers')),
    ).thenAnswer(
      (_) async => http.Response(
        '{"auth":{"type":"api_key","api_key":"nested-secret"}}',
        200,
      ),
    );
    expect(await service.revealApiKey(id), 'nested-secret');
    final uri =
        verify(
              () =>
                  mockClient.get(captureAny(), headers: any(named: 'headers')),
            ).captured.single
            as Uri;
    expect(
      uri.toString(),
      'http://127.0.0.1:11510/api/downstreams/${Uri.encodeComponent(id)}?reveal=1',
    );
    expect(uri.pathSegments, ['api', 'downstreams', id]);
    expect(uri.queryParametersAll, {
      'reveal': ['1'],
    });
    expect(uri.fragment, isEmpty);
    verifyNoMoreInteractions(mockClient);
  });

  test(
    'saved discovery rejects non-string IDs and recovers with Unicode IDs',
    () async {
      for (final invalid in [
        null,
        42,
        true,
        <String, dynamic>{'id': 'bad'},
        <String>['bad'],
      ]) {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'model_ids': ['valid', invalid],
            }),
            200,
          ),
        );
        await expectLater(
          service.fetchModels('ds'),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'Invalid model discovery response: model_ids must contain strings.',
            ),
          ),
        );
      }
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'model_ids': ['模型/α', 'vendor/model'],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final recovered = await service.fetchModels('ds');
      expect(recovered, ['模型/α', 'vendor/model']);
      expect(() => recovered.add('extra'), throwsUnsupportedError);
      verify(
        () => mockClient.post(
          Uri.parse('http://127.0.0.1:11510/api/downstreams/ds/fetch-models'),
          headers: any(named: 'headers'),
          body: null,
        ),
      ).called(6);
      verifyNoMoreInteractions(mockClient);
    },
  );

  test(
    'raw discovery snapshots formats before async HTTP preparation',
    () async {
      final formats = ['openai_responses', 'anthropic'];
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response('{"model_ids":[]}', 200));
      final pending = service.fetchModelsForNew(
        baseUrl: 'https://typed-host',
        apiKey: 'typed-key',
        formats: formats,
      );
      // ApiClient awaits header preparation before encoding the body.
      formats
        ..clear()
        ..add('gemini');
      expect(await pending, isEmpty);
      final body =
          verify(
                () => mockClient.post(
                  Uri.parse('http://127.0.0.1:11510/api/fetch-models'),
                  headers: any(named: 'headers'),
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as String;
      expect(jsonDecode(body), {
        'base_url': 'https://typed-host',
        'api_key': 'typed-key',
        'formats': ['openai_responses', 'anthropic'],
      });
      expect(formats, ['gemini']);
      verifyNoMoreInteractions(mockClient);
    },
  );

  test('model mutations encode both IDs and keep add payload scoped', () async {
    const id = 'team/provider ?#%';
    const modelId = 'vendor/model ?#%';
    final base =
        'http://127.0.0.1:11510/api/downstreams/${Uri.encodeComponent(id)}/models';
    const response =
        '{"id":"ds","name":"Test","base_url":"https://test","created_at":"2026-01-01T00:00:00Z"}';
    when(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response(response, 200));
    when(
      () => mockClient.delete(any(), headers: any(named: 'headers')),
    ).thenAnswer((_) async => http.Response(response, 200));
    await service.addModelId(id, modelId);
    await service.removeModelId(id, modelId);
    final added = verify(
      () => mockClient.post(
        captureAny(),
        headers: any(named: 'headers'),
        body: captureAny(named: 'body'),
      ),
    ).captured;
    final addUri = added[0] as Uri;
    expect(addUri, Uri.parse(base));
    expect(addUri.pathSegments, ['api', 'downstreams', id, 'models']);
    expect(jsonDecode(added[1] as String), {'model_id': modelId});
    final removed =
        verify(
              () => mockClient.delete(
                captureAny(),
                headers: any(named: 'headers'),
              ),
            ).captured.single
            as Uri;
    expect(removed, Uri.parse('$base/${Uri.encodeComponent(modelId)}'));
    expect(removed.pathSegments, ['api', 'downstreams', id, 'models', modelId]);
    for (final uri in [addUri, removed]) {
      expect(uri.hasQuery, isFalse);
      expect(uri.hasFragment, isFalse);
    }
    verifyNoMoreInteractions(mockClient);
  });

  test(
    'raw discovery rejects non-string IDs before returning a catalog',
    () async {
      var body = '';
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          body,
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      for (final invalid in [
        null,
        42,
        true,
        <String, dynamic>{},
        <dynamic>[],
      ]) {
        body = jsonEncode({
          'model_ids': ['valid', invalid],
        });
        // Awaiting the service itself must fail, not later list iteration in UI.
        await expectLater(
          service.fetchModelsForNew(baseUrl: 'https://test', apiKey: 'key'),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('must contain strings'),
            ),
          ),
        );
      }
      body = '{"model_ids":["valid","雪/model"]}';
      final ids = await service.fetchModelsForNew(
        baseUrl: 'https://test',
        apiKey: 'key',
      );
      expect(ids.toList(), ['valid', '雪/model']);
      verify(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).called(6);
      verifyNoMoreInteractions(mockClient);
    },
  );

  for (final saved in [true, false]) {
    test(
      'discovery rejects malformed catalogs but accepts empty lists (saved=$saved)',
      () async {
        var body = '{}';
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((_) async => http.Response(body, 200));
        Future<List<String>> discover() => saved
            ? service.fetchModels('ds-1')
            : service.fetchModelsForNew(baseUrl: 'https://test', apiKey: 'key');
        for (final invalid in [
          '{}',
          '{"model_ids":null}',
          '{"model_ids":"model"}',
          '{"model_ids":{}}',
          '[]',
          'null',
          '<html>bad gateway</html>',
        ]) {
          body = invalid;
          await expectLater(discover(), throwsFormatException);
        }
        body = '{"model_ids":[]}';
        expect(await discover(), isEmpty);
        verify(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).called(8);
        verifyNoMoreInteractions(mockClient);
      },
    );
  }

  test(
    'saved discovery encodes ID as one segment without credential body',
    () async {
      const id = 'team/provider ?#% 雪';
      final endpoint = Uri.parse(
        'http://127.0.0.1:11510/api/downstreams/'
        '${Uri.encodeComponent(id)}/fetch-models',
      );
      when(
        () => mockClient.post(
          endpoint,
          headers: any(named: 'headers'),
          body: null,
        ),
      ).thenAnswer((_) async => http.Response('{"model_ids":["model"]}', 200));
      expect(await service.fetchModels(id), ['model']);
      final sent =
          verify(
                () => mockClient.post(
                  captureAny(),
                  headers: any(named: 'headers'),
                  body: null,
                ),
              ).captured.single
              as Uri;
      expect(sent, endpoint);
      expect(sent.pathSegments, ['api', 'downstreams', id, 'fetch-models']);
      expect(sent.hasQuery, isFalse);
      expect(sent.hasFragment, isFalse);
      verifyNoMoreInteractions(mockClient);
    },
  );

  for (final saved in [true, false]) {
    testWidgets('discovery timeout is bounded and isolated (saved=$saved)', (
      tester,
    ) async {
      apiClient.setTimeout(const Duration(seconds: 1));
      final response = Completer<http.Response>();
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) => response.future);
      var completed = false;
      Object? failure;
      final pending = (saved
          ? service.fetchModels('ds-1')
          : service.fetchModelsForNew(baseUrl: 'https://test', apiKey: 'key'));
      pending.then<void>(
        (_) => completed = true,
        onError: (Object error) {
          completed = true;
          failure = error;
        },
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 16));
      expect(completed, isFalse);
      await tester.pump(const Duration(seconds: 14));
      expect(completed, isTrue);
      expect(failure, isA<TimeoutException>());
      // A late empty result must not convert timeout into a successful result.
      response.complete(http.Response('{"model_ids":[]}', 200));
      await tester.pump();
      expect(failure, isA<TimeoutException>());

      final ordinaryResponse = Completer<http.Response>();
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) => ordinaryResponse.future);
      Object? ordinaryFailure;
      apiClient
          .post('/ordinary')
          .then(
            (_) {},
            onError: (Object error) {
              ordinaryFailure = error;
            },
          );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(ordinaryFailure, isA<TimeoutException>());
      ordinaryResponse.complete(http.Response('{}', 200));
      await tester.pump();
    });
  }

  testWidgets('POST timeout override allows a slower successful response', (
    tester,
  ) async {
    apiClient.setTimeout(const Duration(seconds: 1));
    final response = Completer<http.Response>();
    when(
      () => mockClient.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) => response.future);
    List<String>? result;
    final pending = service.fetchModels('ds-1');
    pending.then<void>((ids) => result = ids);
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    expect(result, isNull);
    response.complete(http.Response('{"model_ids":["model"]}', 200));
    await tester.pump();
    expect(await pending, ['model']);
    expect(result, ['model']);
  });

  group('DownstreamService.list', () {
    test('returns list of downstreams on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":"ds-1","name":"Anthropic","base_url":"https://api.anthropic.com","api_key":"sk-...123","api_formats":["anthropic"],"output_model_ids":["claude-sonnet-4-20250514"],"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final result = await service.list();

      expect(result, hasLength(1));
      expect(result.first.id, 'ds-1');
      expect(result.first.name, 'Anthropic');
    });

    test('throws on non-200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('Not found', 404));

      expect(() => service.list(), throwsException);
    });
  });

  group('DownstreamService.create', () {
    test('creates downstream on 201', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-2","name":"Test","base_url":"https://test.com","api_key":"sk-...abc","api_formats":["openai"],"output_model_ids":["gpt-4"],"created_at":"2026-01-01T00:00:00Z"}',
          201,
        ),
      );

      final newDs = Downstream(
        id: 'ds-2',
        name: 'Test',
        baseUrl: 'https://test.com',
        apiFormats: ['openai'],
        outputModelIds: ['gpt-4'],
        createdAt: testDate,
      );
      final result = await service.create(newDs);

      expect(result.id, 'ds-2');
      expect(result.name, 'Test');
    });
  });

  group('DownstreamService.delete', () {
    test('succeeds on 200', () async {
      when(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('', 200));

      await service.delete('ds-1');
      verify(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).called(1);
    });

    test('throws on non-200/204', () async {
      when(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('Not found', 404));

      expect(() => service.delete('ds-1'), throwsException);
    });
  });

  group('DownstreamService.list defensive null filtering', () {
    test('filters nulls out of arrays and tolerates malformed dates', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '['
          '{"id":"good","name":"Good","base_url":"https://a","api_key":"***","api_formats":["openai"],"output_model_ids":["gpt-4"],"created_at":"2026-01-01T00:00:00Z"},'
          '{"id":"bad","name":"Bad","base_url":"https://b","api_key":null,"api_formats":[null,"openai"],"output_model_ids":["gpt-4",null],"created_at":"not-a-date"}'
          ']',
          200,
        ),
      );

      final result = await service.list();

      // The good row is untouched.
      final good = result.firstWhere((d) => d.id == 'good');
      expect(good.apiFormats, ['openai']);
      expect(good.outputModelIds, ['gpt-4']);
      // The "bad" row survives too: null array entries are dropped and
      // a malformed created_at falls back to DateTime.now().
      final bad = result.firstWhere((d) => d.id == 'bad');
      expect(bad.apiFormats, ['openai']);
      expect(bad.outputModelIds, ['gpt-4']);
    });
  });

  group('DownstreamService.revealApiKey', () {
    for (final entry in <String, String?>{
      '{"auth":{"type":"api_key","api_key":"nested-secret"},"api_key":"stale"}':
          'nested-secret',
      '{"auth":{"type":"api_key","api_key":"***"}}': null,
      '{"auth":{"type":"api_key","api_key":""}}': null,
      '{"auth":{"type":"api_key"},"api_key":"stale"}': null,
      '{"auth":{"type":"oauth","client_secret":"secret"},"api_key":"stale"}':
          null,
    }.entries) {
      test('nested reveal response ${entry.key}', () async {
        when(
          () => mockClient.get(any(), headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(entry.key, 200));
        expect(await service.revealApiKey('ds-1'), entry.value);
      });
    }
    test('returns the unmasked key on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-1","name":"x","base_url":"https://x","auth":{"type":"api_key","api_key":"sk-real-secret"},"api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final key = await service.revealApiKey('ds-1');

      expect(key, 'sk-real-secret');
      // Must hit the daemon with the reveal=1 opt-in flag.
      verify(
        () => mockClient.get(
          Uri.parse('http://127.0.0.1:11510/api/downstreams/ds-1?reveal=1'),
          headers: any(named: 'headers'),
        ),
      ).called(1);
    });

    test('returns null when the server masked the key', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-1","name":"x","base_url":"https://x","api_key":"***","api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final key = await service.revealApiKey('ds-1');

      expect(key, isNull);
    });

    test('throws on non-200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('Forbidden', 403));

      expect(() => service.revealApiKey('ds-1'), throwsException);
    });
  });

  group('DownstreamService.patchFields', () {
    test('PUTs the exact patch map to /api/downstreams/{id}', () async {
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-1","name":"Renamed","base_url":"https://x","api_key":"***","api_formats":["openai"],"output_model_ids":["gpt-4"],"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final result = await service.patchFields('ds-1', {'name': 'Renamed'});

      expect(result.name, 'Renamed');
      verify(
        () => mockClient.put(
          Uri.parse('http://127.0.0.1:11510/api/downstreams/ds-1'),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).called(1);
    });
  });

  group('DownstreamService.addModelId', () {
    test('POSTs the model_id to /api/downstreams/{id}/models', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-1","name":"x","base_url":"https://x","api_key":"***","api_formats":[],"output_model_ids":["new-model"],"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final result = await service.addModelId('ds-1', 'new-model');

      expect(result.outputModelIds, contains('new-model'));
    });
  });

  group('DownstreamService.format_urls wire-through', () {
    // The per-format URL map (PER-FORMAT URLS feature in Tresor) must
    // travel in both directions: sent on create/update, parsed on
    // response. Empty maps are sent as `{}` on create/update so the
    // server can replace existing overrides; pre-feature daemons (no
    // field in response) coerce to an empty map via the lenient
    // decoder.
    //
    // Each wire-through test below captures the body argument via the
    // `thenAnswer` callback rather than via `verify(...).captured`,
    // which would require the body matcher to be a deeply-compatible
    // type for mocktail's argument matching.

    test('create POSTs format_urls in the request body', () async {
      String? capturedBody;
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((invocation) async {
        // The body argument is a JSON-encoded STRING when it reaches
        // the http client (ApiClient encodes the map before calling).
        capturedBody = invocation.namedArguments[#body] as String?;
        return http.Response(
          '{"id":"ds-fu","name":"DeepSeek","base_url":"https://api.deepseek.com","api_key":"sk-ds","api_formats":["openai","anthropic"],"output_model_ids":["deepseek-chat"],"format_urls":{"anthropic":"https://api.deepseek.com/anthropic"},"created_at":"2026-01-01T00:00:00Z"}',
          201,
        );
      });

      final newDs = Downstream(
        id: 'ds-fu',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        apiKey: 'sk-ds',
        apiFormats: ['openai', 'anthropic'],
        outputModelIds: ['deepseek-chat'],
        formatUrls: const {'anthropic': 'https://api.deepseek.com/anthropic'},
        createdAt: testDate,
      );
      final result = await service.create(newDs);

      expect(
        result.formatUrls,
        equals({'anthropic': 'https://api.deepseek.com/anthropic'}),
      );
      // The POST body must include format_urls with the full map (the
      // server treats the field as a full-replacement PATCH).
      expect(capturedBody, isNotNull);
      final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
      expect(
        decoded['format_urls'],
        equals({'anthropic': 'https://api.deepseek.com/anthropic'}),
      );
    });

    test('update omits read-back format_urls without edit baseline', () async {
      String? capturedBody;
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((invocation) async {
        capturedBody = invocation.namedArguments[#body] as String?;
        return http.Response(
          '{"id":"ds-1","name":"DeepSeek","base_url":"https://api.deepseek.com","api_key":"***","api_formats":["anthropic"],"output_model_ids":[],"format_urls":{"anthropic":"https://api.deepseek.com/anthropic"},"created_at":"2026-01-01T00:00:00Z"}',
          200,
        );
      });

      final ds = Downstream(
        id: 'ds-1',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        apiFormats: ['anthropic'],
        outputModelIds: const [],
        formatUrls: const {'anthropic': 'https://api.deepseek.com/anthropic'},
        createdAt: testDate,
      );
      await service.update(ds);

      expect(capturedBody, isNotNull);
      final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
      expect(decoded.containsKey('format_urls'), isFalse);
    });

    test('update omits empty format_urls without explicit edits', () async {
      // Empty read-back collections are not an explicit clear request.
      String? capturedBody;
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((invocation) async {
        capturedBody = invocation.namedArguments[#body] as String?;
        return http.Response(
          '{"id":"ds-1","name":"x","base_url":"https://x","api_key":"***","api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}',
          200,
        );
      });

      final ds = Downstream(
        id: 'ds-1',
        name: 'x',
        baseUrl: 'https://x',
        apiFormats: const [],
        outputModelIds: const [],
        formatUrls: const {},
        createdAt: testDate,
      );
      await service.update(ds);

      expect(capturedBody, isNotNull);
      final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
      expect(decoded.containsKey('format_urls'), isFalse);
    });

    test('list parses format_urls from each downstream row', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":"ds-a","name":"A","base_url":"https://a","api_key":"***","api_formats":["openai","anthropic"],"output_model_ids":[],"format_urls":{"anthropic":"https://a/anthropic"},"created_at":"2026-01-01T00:00:00Z"},{"id":"ds-b","name":"B","base_url":"https://b","api_key":"***","api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final list = await service.list();

      final a = list.firstWhere((d) => d.id == 'ds-a');
      final b = list.firstWhere((d) => d.id == 'ds-b');
      expect(a.formatUrls, equals({'anthropic': 'https://a/anthropic'}));
      // Pre-feature rows (no format_urls key) must default to an empty
      // map, not null — callers iterate the map without null checks.
      expect(b.formatUrls, isEmpty);
    });
  });

  group('DownstreamService null id/name/baseUrl tolerance', () {
    // The server occasionally returns a downstream where id, name or
    // base_url come back as JSON null (e.g. for partially-initialised
    // rows fetched via /fetch-models). The decoder must not crash on
    // the cast — the surrounding list should still render.
    test('missing id/name/base_url are coerced to empty strings', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":null,"name":null,"base_url":null,"api_key":"***","api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final result = await service.list();

      expect(result, hasLength(1));
      final d = result.single;
      expect(d.id, '');
      expect(d.name, '');
      expect(d.baseUrl, '');
    });
  });

  group('DownstreamService.fetchModelsForNew', () {
    for (final formats in <List<String>>[
      [],
      ['openai_responses', 'anthropic'],
    ]) {
      test('keeps raw key discovery contract for formats $formats', () async {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async =>
              http.Response('{"model_ids":["model-a","model-b"]}', 200),
        );

        final ids = await service.fetchModelsForNew(
          baseUrl: 'https://provider.example',
          apiKey: 'draft-key',
          formats: formats,
        );
        expect(ids, ['model-a', 'model-b']);
        final body =
            verify(
                  () => mockClient.post(
                    Uri.parse('http://127.0.0.1:11510/api/fetch-models'),
                    headers: any(named: 'headers'),
                    body: captureAny(named: 'body'),
                  ),
                ).captured.single
                as String;
        expect(jsonDecode(body), {
          'base_url': 'https://provider.example',
          'api_key': 'draft-key',
          if (formats.isNotEmpty) 'formats': formats,
        });
        // One discovery POST only: no creation or model persistence.
        verifyNoMoreInteractions(mockClient);
      });
    }

    test(
      'allows an explicitly empty key for unauthenticated providers',
      () async {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((_) async => http.Response('{"model_ids":[]}', 200));
        expect(
          await service.fetchModelsForNew(
            baseUrl: 'http://localhost:11434',
            apiKey: '',
          ),
          isEmpty,
        );
        final body =
            verify(
                  () => mockClient.post(
                    any(),
                    headers: any(named: 'headers'),
                    body: captureAny(named: 'body'),
                  ),
                ).captured.single
                as String;
        expect(jsonDecode(body), {
          'base_url': 'http://localhost:11434',
          'api_key': '',
        });
      },
    );

    test('surfaces provider discovery errors', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async =>
            http.Response('{"error":"upstream rejected credentials"}', 502),
      );
      await expectLater(
        service.fetchModelsForNew(
          baseUrl: 'https://provider.example',
          apiKey: 'draft-key',
        ),
        throwsA(
          predicate<Exception>(
            (e) => e.toString().contains('upstream rejected credentials'),
          ),
        ),
      );
    });
  });

  group('DownstreamService.fetchModels', () {
    // The server returns {"model_ids": [...]} WITHOUT auto-persisting
    // them. The service must parse this flat response (not a full
    // Downstream) so the caller can render the picker dialog.
    test(
      'returns the discovered IDs without touching the downstream',
      () async {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => http.Response(
            '{"model_ids":["qwen3:latest","gemma4:e4b","llama3:8b"]}',
            200,
          ),
        );

        final ids = await service.fetchModels('ds-1');

        expect(ids, ['qwen3:latest', 'gemma4:e4b', 'llama3:8b']);
      },
    );

    test('throws on non-2xx', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response('{"error":"upstream unreachable"}', 502),
      );

      await expectLater(service.fetchModels('ds-1'), throwsA(isA<Exception>()));
    });

    test(
      'rejects numeric IDs rather than inventing string model names',
      () async {
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer(
          (_) async => http.Response('{"model_ids":[1, 2, 3]}', 200),
        );

        await expectLater(service.fetchModels('ds-1'), throwsFormatException);
      },
    );
  });

  // The daemon treats an absent `plugins` key as "keep existing" and an
  // explicit `[]` as "clear". These tests pin the client side of that contract:
  // no CRUD payload may mention `plugins`, even when the model carries
  // provider-installed bindings.
  group('write payloads never mention downstream plugins', () {
    final bound = Downstream(
      id: 'ds-1',
      name: 'Provider',
      baseUrl: 'https://api.example.com',
      apiKey: 'sk-1',
      apiFormats: const ['openai'],
      outputModelIds: const ['m'],
      plugins: const [
        DownstreamPlugin(
          id: 'step-1',
          pluginId: 'dialect',
          config: {'mode': 'x'},
          failurePolicy: 'fail_closed',
        ),
      ],
      createdAt: DateTime(2026, 1, 1),
    );

    test('create omits plugins', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response(jsonEncode(bound.toJson()), 201));
      await service.create(bound);
      final body =
          jsonDecode(
                verify(
                      () => mockClient.post(
                        any(),
                        headers: any(named: 'headers'),
                        body: captureAny(named: 'body'),
                      ),
                    ).captured.single
                    as String,
              )
              as Map<String, dynamic>;
      expect(body.containsKey('plugins'), isFalse);
    });

    test('update omits plugins, including on the reconcile path', () async {
      // A baseline that differs from the draft forces the fresh-GET reconcile
      // branch, which builds the widest possible payload.
      final baseline = bound.copyWith(
        apiFormats: const ['openai', 'anthropic'],
        outputModelIds: const [],
      );
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            ...bound.toJson(),
            'api_formats': ['openai', 'anthropic'],
            'output_model_ids': <String>[],
          }),
          200,
        ),
      );
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response(jsonEncode(bound.toJson()), 200));
      await service.update(bound, baseline: baseline);
      final body =
          jsonDecode(
                verify(
                      () => mockClient.put(
                        any(),
                        headers: any(named: 'headers'),
                        body: captureAny(named: 'body'),
                      ),
                    ).captured.single
                    as String,
              )
              as Map<String, dynamic>;
      expect(body.containsKey('plugins'), isFalse);
      // The reconcile branch really ran, so this was the wide payload.
      expect(body.containsKey('api_formats'), isTrue);
    });
  });

  group('saveHeaders', () {
    // The daemon only replaces the auth block wholesale and only preserves the
    // stored key when it sees the mask echoed back, so the client must send the
    // mask — never a blank key, which would clear the credential.
    Map<String, dynamic> upstream() => {
      'id': 'ds-1',
      'name': 'Provider',
      'base_url': 'https://api.example.com',
      'auth': {'type': 'api_key', 'api_key': '***'},
      'api_formats': ['openai'],
      'output_model_ids': <String>[],
      'created_at': '2026-01-01T00:00:00Z',
    };

    test('echoes the stored mask and adds the headers', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response(jsonEncode(upstream()), 200));
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response(jsonEncode(upstream()), 200));

      await service.saveHeaders('ds-1', {
        'originator': 'pi',
        'User-Agent': {'template': 'pi ({os})'},
      });

      final body =
          jsonDecode(
                verify(
                      () => mockClient.put(
                        any(),
                        headers: any(named: 'headers'),
                        body: captureAny(named: 'body'),
                      ),
                    ).captured.single
                    as String,
              )
              as Map<String, dynamic>;
      final auth = body['auth'] as Map<String, dynamic>;
      expect(auth['type'], 'api_key');
      // The mask is what tells the daemon to keep the real key.
      expect(auth['api_key'], '***');
      expect(auth['extra_headers'], {
        'originator': 'pi',
        'User-Agent': {'template': 'pi ({os})'},
      });
      // Nothing else is rewritten.
      expect(body.keys, ['auth']);
    });

    test('null clears the block without touching the key', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response(jsonEncode(upstream()), 200));
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response(jsonEncode(upstream()), 200));

      await service.saveHeaders('ds-1', null);

      final auth =
          (jsonDecode(
                    verify(
                          () => mockClient.put(
                            any(),
                            headers: any(named: 'headers'),
                            body: captureAny(named: 'body'),
                          ),
                        ).captured.single
                        as String,
                  )
                  as Map<String, dynamic>)['auth']
              as Map<String, dynamic>;
      expect(auth.containsKey('extra_headers'), isFalse);
      expect(auth['api_key'], '***');
    });

    test('rejects invalid header values before any request', () async {
      await expectLater(
        service.saveHeaders('ds-1', {
          'X': {'template': '{bogus}'},
        }),
        throwsArgumentError,
      );
      verifyNever(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      );
    });

    test('works on an OAuth row and preserves the masked secret', () async {
      // The user's OAuth path owns this editor too, and `auth` is replaced
      // wholesale: only the echoed mask keeps the real secret alive.
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            ...upstream(),
            'auth': {
              'type': 'oauth',
              'flow': 'device',
              'client_id': 'cid',
              'client_secret': '***',
            },
          }),
          200,
        ),
      );
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            ...upstream(),
            'auth': {
              'type': 'oauth',
              'flow': 'device',
              'client_id': 'cid',
              'client_secret': '***',
              'extra_headers': {'X': 'y'},
            },
          }),
          200,
        ),
      );

      await service.saveHeaders('ds-1', {'X': 'y'});

      final body =
          jsonDecode(
                verify(
                      () => mockClient.put(
                        any(),
                        headers: any(named: 'headers'),
                        body: captureAny(named: 'body'),
                      ),
                    ).captured.single
                    as String,
              )
              as Map<String, dynamic>;
      final auth = body['auth'] as Map<String, dynamic>;
      expect(auth['type'], 'oauth');
      expect(auth['client_secret'], '***');
      expect(auth['extra_headers'], {'X': 'y'});
    });

    test('rejects a row with no auth block', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async =>
            http.Response(jsonEncode({...upstream()}..remove('auth')), 200),
      );
      await expectLater(
        service.saveHeaders('ds-1', {'X': 'y'}),
        throwsArgumentError,
      );
    });
  });
}

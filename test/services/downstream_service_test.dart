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
    test('returns the unmasked key on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"ds-1","name":"x","base_url":"https://x","api_key":"sk-real-secret","api_formats":[],"output_model_ids":[],"created_at":"2026-01-01T00:00:00Z"}',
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

      final result = await service.patchFields('ds-1', {
        'name': 'Renamed',
      });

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

  group('DownstreamService.fetchModels', () {
    // The server returns {"model_ids": [...]} WITHOUT auto-persisting
    // them. The service must parse this flat response (not a full
    // Downstream) so the caller can render the picker dialog.
    test('returns the discovered IDs without touching the downstream',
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
    });

    test('throws on non-2xx', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"error":"upstream unreachable"}',
          502,
        ),
      );

      await expectLater(
        service.fetchModels('ds-1'),
        throwsA(isA<Exception>()),
      );
    });

    test('coerces non-string IDs to their toString()', () async {
      // Defensive: if the server somehow returns non-string IDs (e.g.
      // numbers), we still surface them so the UI can render — better
      // than crashing the picker dialog.
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"model_ids":[1, 2, 3]}',
          200,
        ),
      );

      final ids = await service.fetchModels('ds-1');

      expect(ids, ['1', '2', '3']);
    });
  });
}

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
}

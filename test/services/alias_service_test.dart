import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/services/alias_service.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late ApiClient apiClient;
  late AliasService service;

  setUp(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    registerFallbackValue(<String, String>{});
    registerFallbackValue(<String, dynamic>{});
    mockClient = MockHttpClient();
    apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
    );
    service = AliasService(apiClient);
  });

  group('AliasService.listGroups', () {
    test('returns list of alias groups on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"input_model_id":"gpt-4","active_id":"al-1","options":[{"id":"al-1","input_model_id":"gpt-4","downstream_id":"anthropic","downstream_name":"Anthropic","output_model_id":"claude-sonnet","is_active":true,"is_regex":false,"group_order":0,"created_at":"2026-01-01T00:00:00Z"}]}]',
          200,
        ),
      );

      final result = await service.listGroups();

      expect(result, hasLength(1));
      expect(result.first.inputModelId, 'gpt-4');
      expect(result.first.options, hasLength(1));
      expect(result.first.options.first.id, 'al-1');
      expect(result.first.options.first.isActive, true);
    });
  });

  group('AliasService.activate', () {
    test('activates alias on success', () async {
      when(
        () => mockClient.put(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"al-2","input_model_id":"gpt-4","downstream_id":"openai","downstream_name":"OpenAI","output_model_id":"gpt-4","is_active":true,"is_regex":false,"group_order":1,"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final result = await service.activate('al-2');

      expect(result.id, 'al-2');
      expect(result.isActive, true);
    });
  });

  group('AliasService.reorderGroups', () {
    test('reorders groups on success', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response('', 200));

      await service.reorderGroups(['gpt-4', 'gpt-3.5']);

      verify(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: '{"order":["gpt-4","gpt-3.5"]}',
        ),
      ).called(1);
    });
  });

  group('AliasService.deleteGroup', () {
    test('deletes group on success', () async {
      when(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('', 200));

      await service.deleteGroup('gpt-4');
      verify(
        () => mockClient.delete(any(), headers: any(named: 'headers')),
      ).called(1);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/services/rule_service.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late ApiClient apiClient;
  late RuleService service;

  setUp(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    registerFallbackValue(<String, String>{});
    registerFallbackValue(<String, dynamic>{});
    mockClient = MockHttpClient();
    apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
    );
    service = RuleService(apiClient);
  });

  group('RuleService.list', () {
    test('returns list of rules on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat","pattern_model":null,"match_format":["openai"],"match_downstream_format":["anthropic"],"match_downstreams":["anthropic"],"pipeline_config":"[]","is_enabled":true,"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final result = await service.list();

      expect(result, hasLength(1));
      expect(result.first.id, 'r-1');
      expect(result.first.isEnabled, true);
    });
  });

  group('RuleService.setEnabled', () {
    test('toggles enabled state', () async {
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat","pattern_model":null,"match_format":[],"match_downstream_format":[],"match_downstreams":[],"pipeline_config":"[]","is_enabled":false,"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final result = await service.setEnabled('r-1', false);

      expect(result.isEnabled, false);
    });
  });
}

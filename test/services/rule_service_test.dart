import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/rule.dart';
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

  test('metadata update omits pipeline and response-only metadata', () async {
    final rule = Rule(
      id: 'r',
      name: 'Rename',
      patternPath: '*',
      pipelineConfig: '[{"plugin_id":"missing","config":{"secret":1}}]',
      ignoredPipelineSteps: const [0],
      isEnabled: true,
      createdAt: DateTime.utc(2026),
    );
    when(
      () => mockClient.put(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((invocation) async {
      final body =
          jsonDecode(invocation.namedArguments[#body] as String) as Map;
      expect(body.containsKey('pipeline_config'), isFalse);
      expect(body.containsKey('ignored_pipeline_steps'), isFalse);
      return http.Response(jsonEncode(rule.toJson()), 200);
    });
    final result = await service.update(rule, includePipeline: false);
    expect(result.pipelineConfig, rule.pipelineConfig);
  });

  test('ignored indexes default empty, copy and compare, never serialize', () {
    final rule = Rule(
      id: 'r',
      name: 'Rule',
      patternPath: '*',
      pipelineConfig: '[]',
      isEnabled: true,
      createdAt: DateTime.utc(2026),
    );
    expect(Rule.fromJson(rule.toJson()).ignoredPipelineSteps, isEmpty);
    final migrated = Rule.fromJson({
      ...rule.toJson(),
      'ignored_pipeline_steps': [0, 2],
    });
    expect(migrated.ignoredPipelineSteps, [0, 2]);
    expect(migrated.copyWith(), migrated);
    expect(migrated, isNot(rule));
    expect(migrated.toJson().containsKey('ignored_pipeline_steps'), isFalse);
  });

  group('RuleService.list', () {
    test('returns list of rules on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat","pattern_models":[],"match_format":["openai"],"match_downstream_format":["anthropic"],"match_downstreams":["anthropic"],"pipeline_config":"[]","is_enabled":true,"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final result = await service.list();

      expect(result, hasLength(1));
      expect(result.first.id, 'r-1');
      expect(result.first.isEnabled, true);
      expect(result.first.patternModels, isEmpty);
    });

    test('parses pattern_models array (plural, multi-value)', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat",'
          '"pattern_models":["gpt-4o","claude-sonnet"],'
          '"match_format":[],"match_downstream_format":[],'
          '"match_downstreams":[],"pipeline_config":"[]",'
          '"is_enabled":true,"created_at":"2026-01-01T00:00:00Z"}]',
          200,
        ),
      );

      final result = await service.list();

      expect(result, hasLength(1));
      expect(result.first.patternModels, ['gpt-4o', 'claude-sonnet']);
    });
  });

  group('RuleService.create', () {
    test(
      'omits created_at from POST payload so Go RFC3339 parser is not triggered',
      () async {
        String? capturedBody;
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((invocation) async {
          capturedBody = invocation.namedArguments[#body] as String?;
          return http.Response(
            '{"id":"r-new","name":"Chat Rule","pattern_path":"/v1/chat","pattern_models":[],"match_format":[],"match_downstream_format":[],"match_downstreams":[],"pipeline_config":"[]","is_enabled":true,"created_at":"2026-07-31T09:00:19.551677Z"}',
            200,
          );
        });

        final rule = Rule(
          id: '',
          name: 'Chat Rule',
          patternPath: '/v1/chat',
          matchFormat: const [],
          matchDownstreamFormat: const [],
          matchDownstreams: const [],
          pipelineConfig: '[]',
          isEnabled: true,
          // Local-time DateTime: without the fix this would serialize as
          // "2026-07-31T09:00:19.551677" and break Go's RFC3339 parser.
          createdAt: DateTime(2026, 7, 31, 9, 0, 19, 551, 677),
        );

        final result = await service.create(rule);

        expect(result.id, 'r-new');
        expect(capturedBody, isNotNull);
        final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
        expect(
          decoded.containsKey('created_at'),
          isFalse,
          reason:
              'created_at must be omitted from the POST payload because the '
              'Go server cannot parse Dart local-time ISO8601 strings. '
              'The server assigns created_at server-side.',
        );
      },
    );

    test(
      'sends plural pattern_models key only — deprecated pattern_model is dropped',
      () async {
        String? capturedBody;
        when(
          () => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((invocation) async {
          capturedBody = invocation.namedArguments[#body] as String?;
          return http.Response(
            '{"id":"r-new","name":"Chat Rule","pattern_path":"/v1/chat",'
            '"pattern_models":["gpt-4o"],"match_format":[],'
            '"match_downstream_format":[],"match_downstreams":[],'
            '"pipeline_config":"[]","is_enabled":true,'
            '"created_at":"2026-08-01T09:00:00Z"}',
            200,
          );
        });

        final rule = Rule(
          id: '',
          name: 'Chat Rule',
          patternPath: '/v1/chat',
          patternModels: const ['gpt-4o'],
          pipelineConfig: '[]',
          isEnabled: true,
          createdAt: DateTime.utc(2026, 8, 1, 9),
        );

        final result = await service.create(rule);

        expect(result.id, 'r-new');
        expect(capturedBody, isNotNull);
        final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
        expect(decoded['pattern_models'], ['gpt-4o']);
        expect(
          decoded.containsKey('pattern_model'),
          isFalse,
          reason:
              'The deprecated singular pattern_model key must never be sent.',
        );
      },
    );
  });

  group('RuleService.update', () {
    for (final targets in <List<String>>[
      ['disabled-provider', 'missing-provider'],
      ['disabled-provider'],
      [],
    ]) {
      test('writes and decodes exact target intent $targets', () async {
        final rule = Rule(
          id: 'r-1',
          name: 'Renamed rule',
          patternPath: '/v1/*',
          patternModels: const ['requested-model'],
          matchFormat: const ['openai'],
          matchDownstreamFormat: const ['anthropic'],
          matchDownstreams: targets,
          pipelineConfig: '[]',
          isEnabled: false,
          createdAt: DateTime.utc(2026),
        );
        final expectedBody = <String, dynamic>{
          'name': 'Renamed rule',
          'pattern_path': '/v1/*',
          'pattern_models': ['requested-model'],
          'match_format': ['openai'],
          'match_downstream_format': ['anthropic'],
          'match_downstreams': targets,
          'pipeline_config': '[]',
          'is_enabled': false,
        };
        final endpoint = Uri.parse('http://127.0.0.1:11510/api/rules/r-1');
        final wireResponse = jsonEncode(rule.toJson());
        when(
          () => mockClient.put(
            endpoint,
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((invocation) async {
          expect(
            jsonDecode(invocation.namedArguments[#body] as String),
            expectedBody,
          );
          return http.Response(wireResponse, 200);
        });
        when(
          () => mockClient.get(endpoint, headers: any(named: 'headers')),
        ).thenAnswer((_) async => http.Response(wireResponse, 200));

        final updated = await service.update(rule);
        final readBack = await service.get(rule.id);
        // Assert the routing field explicitly as part of the wire contract.
        expect(updated.matchDownstreams, targets);
        expect(readBack.matchDownstreams, targets);
        expect(readBack.isEnabled, isFalse);
        expect(readBack.name, 'Renamed rule');
        verify(
          () => mockClient.put(
            endpoint,
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).called(1);
        verify(
          () => mockClient.get(endpoint, headers: any(named: 'headers')),
        ).called(1);
        verifyNoMoreInteractions(mockClient);
      });
    }
    test(
      'sends plural pattern_models on PUT, never the singular pattern_model',
      () async {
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
            '{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat",'
            '"pattern_models":["gpt-4o","claude-sonnet"],'
            '"match_format":[],"match_downstream_format":[],'
            '"match_downstreams":[],"pipeline_config":"[]",'
            '"is_enabled":true,"created_at":"2026-01-01T00:00:00Z"}',
            200,
          );
        });

        final rule = Rule(
          id: 'r-1',
          name: 'Chat Rule',
          patternPath: '/v1/chat',
          patternModels: const ['gpt-4o', 'claude-sonnet'],
          pipelineConfig: '[]',
          isEnabled: true,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        await service.update(rule);

        expect(capturedBody, isNotNull);
        final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
        expect(decoded['pattern_models'], ['gpt-4o', 'claude-sonnet']);
        expect(
          decoded.containsKey('pattern_model'),
          isFalse,
          reason:
              'The deprecated singular pattern_model key must never be sent.',
        );
      },
    );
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
          '{"id":"r-1","name":"Chat Rule","pattern_path":"/v1/chat","pattern_models":[],"match_format":[],"match_downstream_format":[],"match_downstreams":[],"pipeline_config":"[]","is_enabled":false,"created_at":"2026-01-01T00:00:00Z"}',
          200,
        ),
      );

      final result = await service.setEnabled('r-1', false);

      expect(result.isEnabled, false);
    });
  });
}

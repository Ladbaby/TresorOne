import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/alias.dart';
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

  group('AliasService.updateGroup', () {
    for (final mode in AliasRouteMode.values) {
      test('sends ${mode.apiValue} and preserves canonical ordering', () async {
        final input = r'model/foo+bar.*';
        when(
          () => mockClient.put(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((invocation) async {
          expect(
            (invocation.positionalArguments.first as Uri).toString(),
            'http://127.0.0.1:11510/api/aliases/group/${Uri.encodeComponent(input)}',
          );
          expect(jsonDecode(invocation.namedArguments[#body] as String), {
            'route_mode': mode.apiValue,
            'option_order': ['b', 'a'],
          });
          return http.Response(
            jsonEncode({
              'input_model_id': input,
              'route_mode': mode.apiValue,
              'options': [
                {'id': 'b', 'route_mode': mode.apiValue, 'option_order': 0},
                {'id': 'a', 'route_mode': mode.apiValue, 'option_order': 1},
              ],
            }),
            200,
          );
        });
        final result = await service.updateGroup(
          input,
          routeMode: mode,
          optionOrder: ['b', 'a'],
        );
        expect(result.routeMode, mode);
        expect(result.supportsActivation, mode == AliasRouteMode.defaultMode);
        expect(result.options.map((a) => a.id), ['b', 'a']);
        expect(result.options.last.optionOrder, 1);
        expect(result.options.last.copyWith().routeMode, mode);
        expect(AliasGroup.fromJson(result.toJson()).routeMode, mode);
        expect(Alias.fromJson(result.options.last.toJson()).routeMode, mode);
      });
    }

    test('omits unchanged fields and surfaces rejected updates', () async {
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((invocation) async {
        expect(jsonDecode(invocation.namedArguments[#body] as String), {
          'option_order': ['a'],
        });
        return http.Response('{"error":"invalid option order"}', 400);
      });
      await expectLater(
        service.updateGroup('input', optionOrder: ['a']),
        throwsException,
      );
    });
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

  group('AliasService.create', () {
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
            '{"id":"al-new","input_model_id":"gpt-4","downstream_id":"anthropic","downstream_name":"Anthropic","output_model_id":"claude-sonnet","is_active":false,"is_regex":false,"group_order":0,"created_at":"2026-07-31T09:00:19.551677Z"}',
            200,
          );
        });

        final alias = Alias(
          id: '',
          inputModelId: 'gpt-4',
          downstreamId: 'anthropic',
          downstreamName: 'Anthropic',
          outputModelId: 'claude-sonnet',
          isActive: false,
          isRegex: false,
          groupOrder: 0,
          // Local-time DateTime: without the fix this would serialize as
          // "2026-07-31T09:00:19.551677" and break Go's RFC3339 parser.
          createdAt: DateTime(2026, 7, 31, 9, 0, 19, 551, 677),
        );

        final result = await service.create(alias);

        expect(result.id, 'al-new');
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

  group('AliasService.updateAnnouncedNames', () {
    test(
      'PUTs announced_names to the option id and parses the response',
      () async {
        // The daemon propagates an announced_names update from the PUT
        // target to every sibling row in the group, so the client only
        // sends the new list once at the group's first option id.
        String? capturedBody;
        String? capturedUrl;
        when(
          () => mockClient.put(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ),
        ).thenAnswer((invocation) async {
          capturedUrl = invocation.positionalArguments[0].toString();
          capturedBody = invocation.namedArguments[#body] as String?;
          return http.Response(
            '{"id":"al-1","input_model_id":"claude-opus.*","downstream_id":"anthropic","downstream_name":"Anthropic","output_model_id":"claude-opus-4","is_active":true,"is_regex":true,"group_order":0,"created_at":"2026-07-31T09:00:19.551677Z"}',
            200,
          );
        });

        final updated = await service.updateAnnouncedNames(
          optionId: 'al-1',
          inputModelId: 'claude-opus.*',
          downstreamId: 'anthropic',
          outputModelId: 'claude-opus-4',
          isRegex: true,
          announcedNames: const ['claude-opus-5', 'claude-opus-2026'],
        );

        // The server returns the updated option; the announced_names
        // field is group-level so it doesn't appear on the Alias row.
        expect(updated.id, 'al-1');
        expect(updated.isRegex, true);
        expect(capturedUrl, endsWith('/api/aliases/al-1'));
        expect(capturedBody, isNotNull);
        final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
        expect(decoded['input_model_id'], 'claude-opus.*');
        expect(decoded['downstream_id'], 'anthropic');
        expect(decoded['output_model_id'], 'claude-opus-4');
        expect(decoded['is_regex'], true);
        expect(decoded['announced_names'], [
          'claude-opus-5',
          'claude-opus-2026',
        ]);
      },
    );

    test('sends an empty announced_names list to clear them', () async {
      // The client must be able to clear the list to its empty state,
      // so the wire payload sends an empty list (not a missing key).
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
          '{"id":"al-1","input_model_id":"claude-opus.*","downstream_id":"anthropic","output_model_id":"claude-opus-4","is_active":true,"is_regex":true,"group_order":0,"created_at":"2026-07-31T09:00:19.551677Z"}',
          200,
        );
      });

      await service.updateAnnouncedNames(
        optionId: 'al-1',
        inputModelId: 'claude-opus.*',
        downstreamId: 'anthropic',
        outputModelId: 'claude-opus-4',
        isRegex: true,
        announcedNames: const [],
      );

      final decoded = jsonDecode(capturedBody!) as Map<String, dynamic>;
      expect(decoded['announced_names'], isEmpty);
    });

    test('raises a descriptive error on 400 (validation failure)', () async {
      // The daemon rejects announced names that don't match the regex
      // pattern. The service should surface that error so the UI can
      // display it inline.
      when(
        () => mockClient.put(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          '{"error":"announced name \\"gpt-4o\\" does not match regex pattern \\"claude-opus.*\\""}',
          400,
        ),
      );

      await expectLater(
        service.updateAnnouncedNames(
          optionId: 'al-1',
          inputModelId: 'claude-opus.*',
          downstreamId: 'anthropic',
          outputModelId: 'claude-opus-4',
          isRegex: true,
          announcedNames: const ['gpt-4o'],
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'toString',
            contains('does not match regex pattern'),
          ),
        ),
      );
    });
  });
}

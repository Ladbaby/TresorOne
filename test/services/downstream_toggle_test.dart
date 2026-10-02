import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/downstream_service.dart';

void main() {
  test('intentional path writes and clear send only format_paths', () async {
    final bodies = <Object?>[];
    final client = ApiClient(
      client: MockClient((r) async {
        expect(r.method, 'PUT');
        expect(
          r.url.toString(),
          'http://daemon.test/api/downstreams/provider%2Fa',
        );
        bodies.add(jsonDecode(r.body));
        return http.Response(r.body, 200);
      }),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    final service = DownstreamService(client);
    final paths = {
      'openai_responses': '/responses',
      'future': '/v1/models?x=%20',
    };
    final saved = await service.saveFormatPaths('provider/a', paths);
    expect(saved.formatPaths, paths);
    final cleared = await service.saveFormatPaths('provider/a', {});
    expect(cleared.formatPaths, isEmpty);
    expect(bodies, [
      {'format_paths': paths},
      {'format_paths': {}},
    ]);
  });

  test('invalid path drafts do not issue HTTP requests', () async {
    var calls = 0;
    final client = ApiClient(
      client: MockClient((r) async {
        calls++;
        return http.Response('{}', 200);
      }),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    for (final path in [
      '',
      'responses',
      'https://host/responses',
      '//host/path',
      '/bad%zz',
      '/bad\npath',
    ]) {
      expect(
        () => DownstreamService(client).saveFormatPaths('ds', {'openai': path}),
        throwsArgumentError,
      );
    }
    expect(calls, 0);
  });

  for (final enabled in [false, true]) {
    test(
      'availability toggle sends only explicit is_enabled=$enabled',
      () async {
        var calls = 0;
        final client = ApiClient(
          client: MockClient((request) async {
            calls++;
            expect(request.method, 'PUT');
            expect(
              request.url.toString(),
              'http://daemon.test/api/downstreams/provider%2Fa',
            );
            expect(jsonDecode(request.body), {'is_enabled': enabled});
            return http.Response(
              jsonEncode({
                'id': 'provider/a',
                'name': 'Provider',
                'is_enabled': enabled,
                'auth': {
                  'type': 'oauth',
                  'client_secret': '***',
                  'future_field': true,
                },
                'api_formats': ['openai_responses'],
                'output_model_ids': ['model'],
                'format_urls': {'openai_responses': 'https://provider.test'},
              }),
              200,
            );
          }),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final ds = await DownstreamService(
          client,
        ).setEnabled('provider/a', enabled);
        expect(ds.isEnabled, enabled);
        expect(ds.outputModelIds, ['model']);
        expect(ds.apiFormats, ['openai_responses']);
        expect(ds.auth!.toJson()['future_field'], isTrue);
        expect(ds.auth!.toJson()['client_secret'], '***');
        expect(ds.formatUrls, {'openai_responses': 'https://provider.test'});
        expect(calls, 1);
      },
    );
  }

  test(
    'failed toggle surfaces server error without deleting or retrying',
    () async {
      var calls = 0;
      final client = ApiClient(
        client: MockClient((request) async {
          calls++;
          expect(request.method, 'PUT');
          expect(jsonDecode(request.body), {'is_enabled': false});
          return http.Response('{"error":"toggle rejected"}', 400);
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      await expectLater(
        DownstreamService(client).setEnabled('ds', false),
        throwsA(
          predicate<Exception>((e) => e.toString().contains('toggle rejected')),
        ),
      );
      expect(calls, 1);
    },
  );
}

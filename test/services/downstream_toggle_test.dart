import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/downstream_service.dart';

void main() {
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

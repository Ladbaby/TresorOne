import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/services/downstream_service.dart';

void main() {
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

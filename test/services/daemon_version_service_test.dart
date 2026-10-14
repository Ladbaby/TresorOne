import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/daemon_version_service.dart';

void main() {
  test(
    'fetches connected daemon metadata from exact version endpoint',
    () async {
      final client = ApiClient(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.toString(), 'http://daemon.test/api/version');
          return http.Response(
            '{"version":"v0.11.0","build_time":"2026-09-30T12:00:00Z"}',
            200,
          );
        }),
        baseUrl: 'http://daemon.test',
      );
      addTearDown(client.dispose);
      final info = await DaemonVersionService(client).fetch();
      expect(info.version, 'v0.11.0');
      expect(info.buildTime, '2026-09-30T12:00:00Z');
    },
  );

  test(
    'optional endpoint failures and bad payloads do not fail login',
    () async {
      for (final response in [
        http.Response('', 404),
        http.Response('', 500),
        http.Response('not-json', 200),
        http.Response('[]', 200),
        http.Response('{"version":11,"build_time":false}', 200),
      ]) {
        final client = ApiClient(
          client: MockClient((_) async => response),
          baseUrl: 'http://daemon.test',
        );
        addTearDown(client.dispose);
        final info = await DaemonVersionService(client).fetch();
        expect(info.version, isNull);
        expect(info.buildTime, isNull);
      }
    },
  );

  test('network failures leave capabilities unknown', () async {
    final client = ApiClient(
      client: MockClient((_) async => throw http.ClientException('offline')),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    expect((await DaemonVersionService(client).fetch()).version, isNull);
  });
}

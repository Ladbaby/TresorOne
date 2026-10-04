import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/services/daemon_version_service.dart';

void main() {
  test('stable audited families select only one credential contract', () {
    for (final version in ['0.10.4', 'v0.10.4', 'v0.10.5']) {
      expect(
        DaemonVersion(version: version).compatibilityDescription,
        contains('Legacy compatibility'),
      );
      expect(
        DaemonVersion(version: version).downstreamAuthContract,
        DownstreamAuthContract.legacyApiKey,
      );
    }
    for (final version in ['0.11.0', 'v0.11.0', 'v0.11.1']) {
      final info = DaemonVersion(version: version);
      expect(info.downstreamAuthContract, DownstreamAuthContract.nestedAuth);
      expect(info.supportsV011Features, isTrue);
      expect(
        info.compatibilityDescription,
        contains('Stable v0.11.x compatibility'),
      );
    }
  });

  test('unsupported, RC, dev and malformed versions remain unknown', () {
    for (final version in <String?>[
      null,
      '',
      'dev',
      'v0.11.0-rc.1',
      '0.11.0-dev+hash',
      '0.11.0+build',
      'v0.10.3',
      'v0.12.0',
      'v1.0.0',
      '0.11',
      '0.11.00',
      ' 0.11.0 ',
      '0.11.0junk',
    ]) {
      final info = DaemonVersion(version: version);
      expect(
        info.downstreamAuthContract,
        DownstreamAuthContract.unknown,
        reason: '$version',
      );
      expect(info.supportsV011Features, isFalse);
      expect(
        info.compatibilityDescription,
        contains('Unverified compatibility'),
      );
      expect(
        info.compatibilityDescription,
        contains('Basic management remains available'),
      );
    }
  });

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
      expect(info.downstreamAuthContract, DownstreamAuthContract.nestedAuth);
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
        expect(info.downstreamAuthContract, DownstreamAuthContract.unknown);
      }
    },
  );

  test('network failures leave capabilities unknown', () async {
    final client = ApiClient(
      client: MockClient((_) async => throw http.ClientException('offline')),
      baseUrl: 'http://daemon.test',
    );
    addTearDown(client.dispose);
    expect(
      (await DaemonVersionService(client).fetch()).downstreamAuthContract,
      DownstreamAuthContract.unknown,
    );
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/config_provider.dart';
import 'package:tresor_one/services/config_service.dart';

void main() {
  test(
    'connection switch cancels queued writes and discards old response',
    () async {
      final response = Completer<http.Response>();
      var requests = 0;
      final client = ApiClient(
        baseUrl: 'http://old:9000',
        client: MockClient((_) async {
          requests++;
          return response.future;
        }),
      );
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(runtimeConfigNotifierProvider.notifier);
      final first = notifier.patch(RuntimeConfigPatch(capturePayloads: true));
      final second = notifier.patch(RuntimeConfigPatch(retryOnEmpty: true));
      final firstFailure = expectLater(first, throwsStateError);
      final secondFailure = expectLater(second, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      client.setBaseUrl('http://new:9000');
      response.complete(http.Response('{"proxy_mode":"auto"}', 200));
      await firstFailure;
      await secondFailure;
      expect(requests, 1);
      expect(container.read(runtimeConfigNotifierProvider).hasValue, isFalse);
    },
  );

  test(
    'writes serialize, retain confirmed state on error and continue queue',
    () async {
      final first = Completer<http.Response>();
      final bodies = <Map<String, dynamic>>[];
      final client = ApiClient(
        baseUrl: 'http://localhost:9000',
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (bodies.length == 1) return first.future;
          if (bodies.length == 2) throw StateError('network failure');
          return http.Response(
            '{"proxy_mode":"auto","capture_payloads":true,"retry_on_empty":true}',
            200,
          );
        }),
      );
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(runtimeConfigNotifierProvider.notifier);
      final a = notifier.patch(RuntimeConfigPatch(capturePayloads: true));
      final b = notifier.patch(RuntimeConfigPatch(retryOnEmpty: false));
      final failed = expectLater(b, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(bodies, [
        {'capture_payloads': true},
      ]);
      first.complete(
        http.Response('{"proxy_mode":"auto","capture_payloads":true}', 200),
      );
      await a;
      await failed;
      expect(
        container.read(runtimeConfigNotifierProvider).value!.capturePayloads,
        isTrue,
      );
      expect(container.read(runtimeConfigNotifierProvider).hasError, isFalse);
      await notifier.patch(RuntimeConfigPatch(retryOnEmpty: true));
      expect(bodies, [
        {'capture_payloads': true},
        {'retry_on_empty': false},
        {'retry_on_empty': true},
      ]);
      expect(
        container.read(runtimeConfigNotifierProvider).value!.retryOnEmpty,
        isTrue,
      );
    },
  );
}

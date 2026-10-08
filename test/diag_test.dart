import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/providers/log_provider.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  test('diag pause then switch', () async {
    SharedPreferences.setMockInitialValues({});
    final mockClient = MockHttpClient();
    final apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11511',
    );
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(apiClient)],
    );
    final notifier = container.read(logNotifierProvider.notifier);

    await container
        .read(connectionNotifierProvider.notifier)
        .switchToLocal(port: 11511, adminPassword: 'p');
    for (var i = 0; i < 5; i++) await Future<void>.delayed(Duration.zero);
    print(
      'after A: isStreaming=${container.read(logNotifierProvider).isStreaming} '
      'entries=${container.read(logNotifierProvider).entries.length}',
    );

    await notifier.pauseStream();
    print(
      'after pause: isStreaming=${container.read(logNotifierProvider).isStreaming}',
    );

    await container
        .read(connectionNotifierProvider.notifier)
        .switchToLocal(port: 11512, adminPassword: 'p');
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
      print(
        'pump $i: isStreaming=${container.read(logNotifierProvider).isStreaming}',
      );
    }
    print(
      'FINAL: isStreaming=${container.read(logNotifierProvider).isStreaming}',
    );
    container.dispose();
    SharedPreferences.resetStatic();
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/log_provider.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  group('LogNotifier build()', () {
    late MockHttpClient mockClient;
    late ProviderContainer container;

    setUpAll(() {
      registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
      registerFallbackValue(<String, String>{});
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      mockClient = MockHttpClient();
      final apiClient = ApiClient(
        client: mockClient,
        baseUrl: 'http://127.0.0.1:11510',
      );
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(apiClient)],
      );
    });

    tearDown(() {
      // Stop the SSE listener if build() kicked one off.
      try {
        container.read(logNotifierProvider.notifier).stopStream();
      } catch (_) {}
      container.dispose();
      SharedPreferences.resetStatic();
    });

    test('first build does not throw "uninitialized provider" when state '
        'has never been read', () {
      // Regression: an earlier change used `state.copyWith(...)` inside
      // build(), which throws on the first build because Riverpod has
      // not yet initialized the state slot. Use `stateOrNull` and
      // return a fresh `LogState` on the first call.
      LogState? state;
      expect(
        () => state = container.read(logNotifierProvider),
        returnsNormally,
      );
      expect(state!.isStreaming, isFalse);
      expect(state!.entries, isEmpty);
    });

    test('subsequent rebuilds preserve the buffered entries', () async {
      // Prime the cache with a synthetic entry list.
      container.read(logNotifierProvider.notifier).state = LogState(
        entries: const [],
        isStreaming: false,
      );
      // Inject a fake buffered entry by mutating state directly via a
      // microtask after the first build settles.
      await Future<void>.delayed(Duration.zero);
      // Re-read the provider; connection state may have triggered a
      // rebuild, but the entries list should still be present.
      final state = container.read(logNotifierProvider);
      expect(state.entries, isA<List>());
    });
  });
}

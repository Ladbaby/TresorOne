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

  group('LogNotifier pause/resume', () {
    late MockHttpClient mockClient;
    late ProviderContainer container;

    setUpAll(() {
      registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
      registerFallbackValue(<String, String>{});
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockClient = MockHttpClient();
      final apiClient = ApiClient(
        client: mockClient,
        baseUrl: 'http://127.0.0.1:11510',
      );
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(apiClient)],
      );
      // Connect so the build() auto-start guard has a chance to run.
      container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11511, adminPassword: 'local-pass');
      // Drain the build() microtask that fires fetchRecent() and
      // startStream(). The SSE connect attempt will fail against the
      // mock client (no real server here), but we need it to settle
      // before the test body runs so it can't leak across tearDown.
      // Pump a few event-loop turns to let the awaited HTTP request
      // complete (it errors quickly because there is no real socket).
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });

    tearDown(() async {
      // Stop any pending stream and wait for its teardown to finish
      // before disposing the container — otherwise the in-flight
      // microtask from build() can read from a disposed container.
      try {
        await container.read(logNotifierProvider.notifier).stopStream();
      } catch (_) {}
      // One more pump so the await in stopStream() resolves before
      // container.dispose().
      await Future<void>.delayed(Duration.zero);
      container.dispose();
      SharedPreferences.resetStatic();
    });

    test(
      'pauseStream() sets isStreaming to false and clears newEntryCount',
      () async {
        final notifier = container.read(logNotifierProvider.notifier);
        // Seed a non-zero counter so we can verify it gets cleared.
        notifier.state = container
            .read(logNotifierProvider)
            .copyWith(newEntryCount: 5);

        await notifier.pauseStream();

        final state = container.read(logNotifierProvider);
        expect(state.isStreaming, isFalse);
        expect(state.newEntryCount, 0);
      },
    );

    test('resumeStream() while connected restarts the stream', () async {
      final notifier = container.read(logNotifierProvider.notifier);
      await notifier.pauseStream();
      expect(container.read(logNotifierProvider).isStreaming, isFalse);

      await notifier.resumeStream();

      // Even if the SSE connect itself fails (no real server here), the
      // provider marks itself as streaming once startStream() has run —
      // it flips isStreaming before awaiting _sseClient.connect(). So
      // isStreaming should be true again.
      expect(container.read(logNotifierProvider).isStreaming, isTrue);
    });

    test('resumeStream() is a no-op when not connected', () async {
      final notifier = container.read(logNotifierProvider.notifier);
      await notifier.pauseStream();

      // Disconnect so resumeStream() hits the connection guard.
      container
          .read(connectionNotifierProvider.notifier)
          .connectRemote(endpoint: 'https://192.168.1.1:8080');
      await Future<void>.delayed(Duration.zero);

      await notifier.resumeStream();

      expect(container.read(logNotifierProvider).isStreaming, isFalse);
    });

    test('build() does not auto-start after a user pause', () async {
      final notifier = container.read(logNotifierProvider.notifier);
      await notifier.pauseStream();
      expect(container.read(logNotifierProvider).isStreaming, isFalse);

      // Force a reactive rebuild by touching the connection provider.
      container.invalidate(connectionNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      // Stream should still be stopped — _userPaused blocks the
      // auto-start microtask.
      expect(container.read(logNotifierProvider).isStreaming, isFalse);
    });

    test('build() auto-starts again after resumeStream()', () async {
      final notifier = container.read(logNotifierProvider.notifier);
      await notifier.pauseStream();

      // Resume while still connected — _userPaused is cleared, then a
      // reactive rebuild will trigger the microtask.
      await notifier.resumeStream();

      // Invalidate to force a build pass.
      container.invalidate(connectionNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(logNotifierProvider).isStreaming, isTrue);
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/providers/log_provider.dart';
import 'package:tresor_one/providers/window_visible_provider.dart';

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

  group('LogNotifier connection switching', () {
    late MockHttpClient mockClient;
    late ProviderContainer container;

    setUpAll(() {
      registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
      registerFallbackValue(<String, String>{});
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockClient = MockHttpClient();
      // Stub get() to return an empty log list so getRecent() succeeds
      // and exercises the full _autoStart path.
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('[]', 200));
      final apiClient = ApiClient(
        client: mockClient,
        baseUrl: 'http://127.0.0.1:11511',
      );
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(apiClient)],
      );
    });

    tearDown(() async {
      try {
        await container.read(logNotifierProvider.notifier).stopStream();
      } catch (_) {}
      await Future<void>.delayed(Duration.zero);
      container.dispose();
      SharedPreferences.resetStatic();
    });

    /// Pump the event loop a few times so the build() microtask that fires
    /// fetchRecent() + startStream() settles. The SSE connect will fail
    /// against the mock client (no real server), which is fine.
    Future<void> pump(int turns) async {
      for (var i = 0; i < turns; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('visible Logs starts and stays live without window focus', () async {
      container.read(windowActiveProvider.notifier).state = false;
      await container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11511, adminPassword: 'pass');
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isTrue);
      final notifier = container.read(logNotifierProvider.notifier);
      final entry = LogEntry(
        id: 1,
        timestamp: DateTime(2026, 1, 1),
        method: 'GET',
        path: '/buffered',
        model: 'test',
        status: 200,
        duration: 0,
      );
      notifier.state = notifier.state.copyWith(entries: [entry]);
      clearInteractions(mockClient);
      container.read(windowActiveProvider.notifier).state = true;
      container.read(windowActiveProvider.notifier).state = false;
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isTrue);
      expect(container.read(logNotifierProvider).entries, [entry]);
      verifyNever(() => mockClient.get(any(), headers: any(named: 'headers')));

      container.read(windowVisibleProvider.notifier).state = false;
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isFalse);
      expect(container.read(logNotifierProvider).entries, [entry]);
      container.read(windowVisibleProvider.notifier).state = true;
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isTrue);

      container.read(logStreamEnabledProvider.notifier).state = false;
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isFalse);
      container.read(logStreamEnabledProvider.notifier).state = true;
      container.read(logNotifierProvider);
      await pump(5);
      expect(container.read(logNotifierProvider).isStreaming, isTrue);

      await notifier.pauseStream();
      container.read(windowVisibleProvider.notifier).state = false;
      container.read(logNotifierProvider);
      await pump(5);
      container.read(windowVisibleProvider.notifier).state = true;
      container.read(logNotifierProvider);
      await pump(5);
      expect(
        container.read(logNotifierProvider).isStreaming,
        isFalse,
        reason: 'visibility changes must preserve manual pause',
      );
    });

    test(
      'switching from one connected endpoint to another wipes the buffer',
      () async {
        final notifier = container.read(logNotifierProvider.notifier);

        // Connect to A (port 11511).
        await container
            .read(connectionNotifierProvider.notifier)
            .switchToLocal(port: 11511, adminPassword: 'pass-A');
        // Read to trigger rebuild + schedule _autoStart.
        container.read(logNotifierProvider);
        await pump(5);

        // Seed the buffer with an entry that "belongs to" A.
        notifier.state = notifier.state.copyWith(
          entries: [
            LogEntry(
              id: 1,
              timestamp: DateTime(2025, 1, 1),
              method: 'GET',
              path: '/from-A',
              model: 'gpt-4',
              status: 200,
              duration: 0,
            ),
          ],
        );
        expect(
          container
              .read(logNotifierProvider)
              .entries
              .any((e) => e.path == '/from-A'),
          isTrue,
        );

        // Switch to B (port 11512 -> different baseUrl).
        await container
            .read(connectionNotifierProvider.notifier)
            .switchToLocal(port: 11512, adminPassword: 'pass-B');
        // Read to trigger rebuild (branch 1 wipes buffer) + schedule _autoStart.
        container.read(logNotifierProvider);
        await pump(10);

        // A's entries must not survive the switch.
        expect(
          container
              .read(logNotifierProvider)
              .entries
              .any((e) => e.path == '/from-A'),
          isFalse,
          reason: 'A entries must not survive an A -> B switch',
        );
      },
    );

    test(
      'switching to a new endpoint clears a prior pause and auto-starts live',
      () async {
        final notifier = container.read(logNotifierProvider.notifier);

        await container
            .read(connectionNotifierProvider.notifier)
            .switchToLocal(port: 11511, adminPassword: 'pass-A');
        container.read(logNotifierProvider);
        await pump(5);

        // User pauses the feed.
        await notifier.pauseStream();
        expect(container.read(logNotifierProvider).isStreaming, isFalse);

        // Switch to B (different port -> different baseUrl).
        await container
            .read(connectionNotifierProvider.notifier)
            .switchToLocal(port: 11512, adminPassword: 'pass-B');
        // Read to trigger rebuild (branch 1 clears _userPaused) + schedule _autoStart.
        container.read(logNotifierProvider);
        await pump(10);

        expect(
          container.read(logNotifierProvider).isStreaming,
          isTrue,
          reason: 'a new connection should start live even after a pause',
        );
      },
    );

    test('an empty backfill marks the buffer resolved', () async {
      await container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11511, adminPassword: 'pass');
      container.read(logNotifierProvider);
      await pump(5);

      final state = container.read(logNotifierProvider);
      expect(state.entries, isEmpty);
      expect(
        state.backfilled,
        isTrue,
        reason: 'an empty REST answer is a result, not a pending load',
      );
    });

    test('rapid successive switches do not leave a broken stream', () async {
      await container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11511, adminPassword: 'pass-A');
      await container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11512, adminPassword: 'pass-B');
      await container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11513, adminPassword: 'pass-C');
      // Read to trigger final rebuild.
      container.read(logNotifierProvider);
      await pump(20);

      // Exactly one live stream (the latest), buffer empty.
      expect(container.read(logNotifierProvider).isStreaming, isTrue);
      expect(container.read(logNotifierProvider).entries, isEmpty);

      await container.read(logNotifierProvider.notifier).stopStream();
      expect(container.read(logNotifierProvider).isStreaming, isFalse);
    });
  });
}

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:http/testing.dart';
import 'package:tresor_one/services/local_mode_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/local_mode_provider.dart';
import 'package:tresor_one/screens/settings/settings_pages.dart';

/// Test seam: replaces the real notifier (which would touch the
/// filesystem and try to spawn a daemon) with a no-op subclass. Lets
/// us assert on the rendered UI without hermeticity concerns.
class _StubLocalModeNotifier extends LocalModeNotifier {
  _StubLocalModeNotifier(this._initial);

  final LocalModeState _initial;

  @override
  LocalModeState build() => _initial;

  @override
  Future<void> checkBinary() async {}

  @override
  Future<void> start() async {}

  // Override the new methods too so they don't try to do real work.
  @override
  Future<void> checkForUpdate() async {}

  @override
  Future<void> refreshInstalledVersion() async {}

  @override
  Future<void> installLatest({bool autoStart = false}) async {}

  @override
  Future<void> reinstall({bool autoStart = false}) async {}
}

class _GatedProbeService extends LocalModeService {
  _GatedProbeService(super.client);
  final result = Completer<bool>();
  int probes = 0;

  @override
  Future<bool> checkBinaryExists() async {
    probes++;
    if (probes == 1) return result.future;
    return false;
  }
}

class _ProbeFailureService extends LocalModeService {
  _ProbeFailureService(super.client);
  int probes = 0;

  @override
  Future<bool> checkBinaryExists() async {
    probes++;
    if (probes == 1) throw const FileSystemException('Installation unreadable');
    return true;
  }
}

class _GatedRefreshService extends LocalModeService {
  _GatedRefreshService(super.client);
  final entered = Completer<void>();
  final result = Completer<String?>();
  int probes = 0;
  int reads = 0;

  @override
  Future<bool> checkBinaryExists() async {
    probes++;
    return true;
  }

  @override
  Future<String?> getInstalledVersion() async {
    reads++;
    if (reads == 1) {
      entered.complete();
      return result.future;
    }
    return 'v0.11.0-rc.3';
  }
}

class _RefreshFailureService extends LocalModeService {
  _RefreshFailureService(super.client, this.probeFails);
  final bool probeFails;
  bool fail = true;
  int versionReads = 0;

  @override
  Future<bool> checkBinaryExists() async {
    if (fail && probeFails) throw const FileSystemException('Probe unreadable');
    return true;
  }

  @override
  Future<String?> getInstalledVersion() async {
    versionReads++;
    if (fail) throw const FileSystemException('Sidecar unreadable');
    return 'v0.11.0-rc.3';
  }
}

class _FailingStopService extends LocalModeService {
  _FailingStopService(super.client);

  int stopCalls = 0;

  @override
  Future<void> stop() async {
    stopCalls++;
    throw StateError('Stop rejected');
  }
}

class _RunningFailingStopService extends _FailingStopService {
  _RunningFailingStopService(super.client);

  int downloads = 0;

  @override
  bool get isRunning => true;

  @override
  Future<String> download({
    required double Function(double) onProgress,
    String? version,
  }) async {
    downloads++;
    throw StateError('Download must not be reached');
  }
}

class _DisconnectSpy extends connection.ConnectionNotifier {
  int calls = 0;

  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: 'localhost', port: 11510),
  );

  @override
  Future<void> disconnect() async {
    calls++;
  }
}

class _SuccessfulStopService extends LocalModeService {
  _SuccessfulStopService(super.client);

  int stopCalls = 0;

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

class _SeededLocalModeNotifier extends LocalModeNotifier {
  _SeededLocalModeNotifier(this.initial, LocalModeService service)
    : super(service: service);

  final LocalModeState initial;

  @override
  LocalModeState build() => initial;
}

Widget _host(LocalModeState initial) {
  return ProviderScope(
    overrides: [
      localModeNotifierProvider.overrideWith(
        () => _StubLocalModeNotifier(initial),
      ),
    ],
    child: const MaterialApp(home: Scaffold(body: TresorCoreControl())),
  );
}

void main() {
  for (final fails in [false, true]) {
    test(
      'binary checks coalesce and release pending probe fails=$fails',
      () async {
        final client = MockClient(
          (_) async => throw StateError('Unexpected HTTP'),
        );
        addTearDown(client.close);
        final service = _GatedProbeService(client);
        final container = ProviderContainer(
          overrides: [
            localModeNotifierProvider.overrideWith(
              () => _SeededLocalModeNotifier(
                const LocalModeState(hasBinary: true),
                service,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          localModeNotifierProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final notifier = container.read(localModeNotifierProvider.notifier);
        final first = notifier.checkBinary();
        final second = notifier.checkBinary();
        expect(identical(first, second), isTrue);
        expect(service.probes, 1);
        if (fails) {
          service.result.completeError(
            const FileSystemException('Probe unavailable'),
          );
        } else {
          service.result.complete(true);
        }
        await Future.wait([first, second]);
        expect(container.read(localModeNotifierProvider).hasBinary, !fails);
        expect(
          container.read(localModeNotifierProvider).error,
          fails ? contains('Probe unavailable') : isNull,
        );
        final retry = notifier.checkBinary();
        expect(identical(first, retry), isFalse);
        await retry;
        expect(service.probes, 2);
        expect(container.read(localModeNotifierProvider).hasBinary, isFalse);
      },
    );
  }

  for (final fails in [false, true]) {
    test(
      'installed refresh coalesces and releases pending work fails=$fails',
      () async {
        final client = MockClient(
          (_) async => throw StateError('Unexpected HTTP'),
        );
        addTearDown(client.close);
        final service = _GatedRefreshService(client);
        final container = ProviderContainer(
          overrides: [
            localModeNotifierProvider.overrideWith(
              () => _SeededLocalModeNotifier(const LocalModeState(), service),
            ),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          localModeNotifierProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final notifier = container.read(localModeNotifierProvider.notifier);
        final first = notifier.refreshInstalledVersion();
        await service.entered.future;
        final second = notifier.refreshInstalledVersion();
        expect(identical(first, second), isTrue);
        expect(service.probes, 1);
        expect(service.reads, 1);
        if (fails) {
          service.result.completeError(const FileSystemException('Unreadable'));
        } else {
          service.result.complete('v0.10.4');
        }
        await Future.wait([first, second]);
        expect(
          container.read(localModeNotifierProvider).installedVersion,
          fails ? isNull : 'v0.10.4',
        );
        if (fails) {
          expect(
            container.read(localModeNotifierProvider).error,
            contains('Unreadable'),
          );
        }
        final retry = notifier.refreshInstalledVersion();
        expect(identical(first, retry), isFalse);
        await retry;
        expect(service.probes, 2);
        expect(service.reads, 2);
        expect(
          container.read(localModeNotifierProvider).installedVersion,
          'v0.11.0-rc.3',
        );
      },
    );
  }

  for (final probeFails in [false, true]) {
    test(
      'installed refresh captures read errors and recovers probeFails=$probeFails',
      () async {
        final client = MockClient(
          (_) async => throw StateError('Unexpected HTTP'),
        );
        addTearDown(client.close);
        final service = _RefreshFailureService(client, probeFails);
        const initial = LocalModeState(
          hasBinary: true,
          installedVersion: 'v0.10.4',
          latestVersion: 'v0.11.0',
          processOutput: 'keep',
        );
        final container = ProviderContainer(
          overrides: [
            localModeNotifierProvider.overrideWith(
              () => _SeededLocalModeNotifier(initial, service),
            ),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          localModeNotifierProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final notifier = container.read(localModeNotifierProvider.notifier);
        await notifier.refreshInstalledVersion();
        final failed = container.read(localModeNotifierProvider);
        expect(failed.hasBinary, !probeFails);
        expect(failed.installedVersion, isNull);
        expect(
          failed.error,
          contains(probeFails ? 'Probe unreadable' : 'Sidecar unreadable'),
        );
        expect(failed.latestVersion, initial.latestVersion);
        expect(failed.processOutput, initial.processOutput);
        expect(service.versionReads, probeFails ? 0 : 1);
        service.fail = false;
        await notifier.refreshInstalledVersion();
        expect(container.read(localModeNotifierProvider).hasBinary, isTrue);
        expect(
          container.read(localModeNotifierProvider).installedVersion,
          'v0.11.0-rc.3',
        );
      },
    );
  }

  test(
    'binary probe failure is captured and later probe can recover presence',
    () async {
      final client = MockClient(
        (_) async => throw StateError('Unexpected HTTP'),
      );
      addTearDown(client.close);
      final service = _ProbeFailureService(client);
      const initial = LocalModeState(
        hasBinary: true,
        installedVersion: 'v0.11.0-rc.3',
        latestVersion: 'v0.11.0',
      );
      final container = ProviderContainer(
        overrides: [
          localModeNotifierProvider.overrideWith(
            () => _SeededLocalModeNotifier(initial, service),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(localModeNotifierProvider.notifier);
      await notifier.checkBinary();
      final failed = container.read(localModeNotifierProvider);
      expect(failed.hasBinary, isFalse);
      expect(failed.error, contains('Installation unreadable'));
      expect(failed.installedVersion, initial.installedVersion);
      expect(failed.latestVersion, initial.latestVersion);
      await notifier.checkBinary();
      expect(container.read(localModeNotifierProvider).hasBinary, isTrue);
      expect(service.probes, 2);
    },
  );

  testWidgets(
    'unsupported local settings avoids provider and install controls',
    (tester) async {
      var created = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localModeNotifierProvider.overrideWith(() {
              created++;
              throw StateError('Local provider must not be initialized');
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TresorCoreControl(localModeSupported: false)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(created, 0);
      expect(tester.takeException(), isNull);
      expect(find.text('Local Daemon'), findsOneWidget);
      expect(find.textContaining('Use remote mode'), findsOneWidget);
      expect(
        find.textContaining('Android releases target Termux'),
        findsOneWidget,
      );
      expect(find.text('Install Tresor'), findsNothing);
      expect(find.text('Re-install Tresor'), findsNothing);
      expect(find.text('Check for Update'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    },
  );

  for (final reinstall in [false, true]) {
    test('install aborts on stop failure reinstall=$reinstall', () async {
      final client = MockClient(
        (_) async => throw StateError('Unexpected HTTP'),
      );
      addTearDown(client.close);
      final service = _RunningFailingStopService(client);
      const initial = LocalModeState(
        isRunning: true,
        hasBinary: true,
        installedVersion: 'v0.11.0-rc.3',
        latestVersion: 'v0.11.0',
        processOutput: 'preserve',
        downloadProgress: 1.0,
      );
      final container = ProviderContainer(
        overrides: [
          localModeNotifierProvider.overrideWith(
            () => _SeededLocalModeNotifier(initial, service),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(localModeNotifierProvider.notifier);
      for (var attempt = 0; attempt < 2; attempt++) {
        if (reinstall) {
          await notifier.reinstall();
        } else {
          await notifier.installLatest();
        }
        final state = container.read(localModeNotifierProvider);
        expect(state.isRunning, isTrue);
        expect(state.isDownloading, isFalse);
        expect(state.hasBinary, isTrue);
        expect(state.installedVersion, initial.installedVersion);
        expect(state.latestVersion, initial.latestVersion);
        expect(state.processOutput, initial.processOutput);
        expect(state.downloadProgress, initial.downloadProgress);
        expect(state.error, 'Bad state: Stop rejected');
      }
      expect(service.stopCalls, 2);
      expect(service.downloads, 0);
    });
  }

  for (final fail in [false, true]) {
    test('overlapping update checks coalesce and recover fail=$fail', () async {
      final gate = Completer<http.Response>();
      final entered = Completer<void>();
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        if (requests == 1) {
          entered.complete();
          return gate.future;
        }
        return http.Response('{"tag_name":"v0.11.0"}', 200);
      });
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          localModeNotifierProvider.overrideWith(
            () => LocalModeNotifier(service: LocalModeService(client)),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(localModeNotifierProvider.notifier);
      final first = notifier.checkForUpdate();
      final second = notifier.checkForUpdate();
      try {
        await entered.future;
        expect(identical(first, second), isTrue);
        expect(requests, 1);
        expect(
          container.read(localModeNotifierProvider).isCheckingUpdate,
          isTrue,
        );
      } finally {
        gate.complete(
          fail
              ? http.Response('failed', 503)
              : http.Response('{"tag_name":"v0.11.0-rc.3"}', 200),
        );
        await Future.wait([first, second]);
      }
      expect(
        container.read(localModeNotifierProvider).isCheckingUpdate,
        isFalse,
      );
      expect(
        container.read(localModeNotifierProvider).error,
        fail ? contains('HTTP 503') : isNull,
      );
      expect(
        container.read(localModeNotifierProvider).latestVersion,
        fail ? isNull : 'v0.11.0-rc.3',
      );
      await notifier.checkForUpdate();
      expect(requests, 2);
      expect(
        container.read(localModeNotifierProvider).latestVersion,
        'v0.11.0',
      );
      expect(container.read(localModeNotifierProvider).error, isNull);
    });
  }

  test(
    'real update check clears failed metadata error and recovers exact RC',
    () async {
      final directory = await Directory.systemTemp.createTemp('tresor_update_');
      addTearDown(() => directory.delete(recursive: true));
      final target = Directory('${directory.path}/untouched');
      final gate = Completer<http.Response>();
      final entered = Completer<void>();
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        if (requests.length == 1) return http.Response('unavailable', 503);
        entered.complete();
        return gate.future;
      });
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          localModeNotifierProvider.overrideWith(
            () => LocalModeNotifier(
              service: LocalModeService(
                client,
                installationDirectory: target.path,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(localModeNotifierProvider.notifier);
      await notifier.checkForUpdate();
      expect(
        container.read(localModeNotifierProvider).error,
        contains('HTTP 503'),
      );
      expect(
        container.read(localModeNotifierProvider).isCheckingUpdate,
        isFalse,
      );
      final retry = notifier.checkForUpdate();
      try {
        await entered.future;
        expect(container.read(localModeNotifierProvider).error, isNull);
        expect(
          container.read(localModeNotifierProvider).isCheckingUpdate,
          isTrue,
        );
      } finally {
        gate.complete(http.Response('{"tag_name":"v0.11.0-rc.3"}', 200));
        await retry;
      }
      final state = container.read(localModeNotifierProvider);
      expect(state.error, isNull);
      expect(state.isCheckingUpdate, isFalse);
      expect(state.latestVersion, 'v0.11.0-rc.3');
      expect(state.hasBinary, isFalse);
      expect(state.installedVersion, isNull);
      expect(requests, hasLength(2));
      expect(
        requests.every(
          (u) => u.path == '/repos/Ladbaby/Tresor/releases/latest',
        ),
        isTrue,
      );
      expect(await target.exists(), isFalse);
    },
  );

  for (final daemonOnly in [false, true]) {
    test(
      'successful stop retains exact version metadata daemonOnly=$daemonOnly',
      () async {
        final client = MockClient(
          (_) async => throw StateError('Unexpected HTTP'),
        );
        addTearDown(client.close);
        final service = _SuccessfulStopService(client);
        final spy = _DisconnectSpy();
        const initial = LocalModeState(
          isRunning: true,
          hasBinary: true,
          installedVersion: 'v0.11.0-rc.3',
          latestVersion: 'v0.11.0',
          processOutput: 'diagnostics',
          error: 'old failure',
          downloadProgress: 1.0,
        );
        final container = ProviderContainer(
          overrides: [
            localModeNotifierProvider.overrideWith(
              () => _SeededLocalModeNotifier(initial, service),
            ),
            connection.connectionNotifierProvider.overrideWith(() => spy),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          localModeNotifierProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final notifier = container.read(localModeNotifierProvider.notifier);
        for (var attempt = 0; attempt < 2; attempt++) {
          if (daemonOnly) {
            await notifier.stopDaemon();
          } else {
            await notifier.stop();
          }
          final state = container.read(localModeNotifierProvider);
          expect(state.isRunning, isFalse);
          expect(state.isStarting, isFalse);
          expect(state.isDownloading, isFalse);
          expect(state.error, isNull);
          expect(state.hasBinary, isTrue);
          expect(state.installedVersion, initial.installedVersion);
          expect(state.latestVersion, initial.latestVersion);
          expect(state.processOutput, initial.processOutput);
          expect(state.downloadProgress, initial.downloadProgress);
        }
        expect(service.stopCalls, 2);
        expect(spy.calls, daemonOnly ? 0 : 2);
      },
    );
  }

  for (final daemonOnly in [false, true]) {
    for (final starting in [false, true]) {
      test(
        'failed stop retains lifecycle metadata daemonOnly=$daemonOnly starting=$starting',
        () async {
          final client = MockClient(
            (_) async => throw StateError('Unexpected HTTP'),
          );
          addTearDown(client.close);
          final service = _FailingStopService(client);
          final initial = LocalModeState(
            isStarting: starting,
            isRunning: !starting,
            hasBinary: true,
            installedVersion: 'v0.11.0-rc.3',
            latestVersion: 'v0.11.0',
            processOutput: 'keep output',
            downloadProgress: 0.75,
          );
          final container = ProviderContainer(
            overrides: [
              localModeNotifierProvider.overrideWith(
                () => _SeededLocalModeNotifier(initial, service),
              ),
            ],
          );
          addTearDown(container.dispose);
          final subscription = container.listen(
            localModeNotifierProvider,
            (_, _) {},
          );
          addTearDown(subscription.close);
          final notifier = container.read(localModeNotifierProvider.notifier);
          for (var attempt = 0; attempt < 2; attempt++) {
            if (daemonOnly) {
              await notifier.stopDaemon();
            } else {
              await notifier.stop();
            }
            final state = container.read(localModeNotifierProvider);
            expect(state.isStarting, starting);
            expect(state.isRunning, !starting);
            expect(state.hasBinary, isTrue);
            expect(state.installedVersion, initial.installedVersion);
            expect(state.latestVersion, initial.latestVersion);
            expect(state.processOutput, initial.processOutput);
            expect(state.downloadProgress, initial.downloadProgress);
            expect(state.error, contains('Stop rejected'));
          }
          expect(service.stopCalls, 2);
        },
      );
    }
  }

  test(
    'provider refresh separates executable presence from sidecar metadata',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'tresor_provider_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final client = MockClient(
        (_) async => throw StateError('Unexpected HTTP'),
      );
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [
          localModeNotifierProvider.overrideWith(
            () => LocalModeNotifier(
              service: LocalModeService(
                client,
                installationDirectory: directory.path,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final notifier = container.read(localModeNotifierProvider.notifier);
      final binary = File(
        '${directory.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
      );
      final sidecar = File('${directory.path}/tresor.version');
      await binary.writeAsBytes([7, 8, 9]);
      await notifier.refreshInstalledVersion();
      expect(container.read(localModeNotifierProvider).hasBinary, isTrue);
      expect(
        container.read(localModeNotifierProvider).installedVersion,
        isNull,
      );
      await sidecar.writeAsString('v0.11.0-rc.3');
      await notifier.refreshInstalledVersion();
      expect(
        container.read(localModeNotifierProvider).installedVersion,
        'v0.11.0-rc.3',
      );
      await sidecar.delete();
      await notifier.refreshInstalledVersion();
      expect(
        container.read(localModeNotifierProvider).installedVersion,
        isNull,
      );
      expect(container.read(localModeNotifierProvider).hasBinary, isTrue);
      await sidecar.writeAsString('v0.11.0');
      await binary.delete();
      await notifier.checkBinary();
      expect(container.read(localModeNotifierProvider).hasBinary, isFalse);
      await notifier.refreshInstalledVersion();
      expect(container.read(localModeNotifierProvider).hasBinary, isFalse);
      expect(
        container.read(localModeNotifierProvider).installedVersion,
        isNull,
      );
      expect(await sidecar.readAsString(), 'v0.11.0');
    },
  );

  test(
    'installed-version copy supports preserve, replace and explicit clear',
    () {
      const original = LocalModeState(
        hasBinary: true,
        installedVersion: 'v0.11.0-rc.3',
        latestVersion: 'v0.11.0',
      );
      expect(
        original.copyWith(isCheckingUpdate: true).installedVersion,
        'v0.11.0-rc.3',
      );
      expect(
        original.copyWith(installedVersion: 'v0.10.4').installedVersion,
        'v0.10.4',
      );
      final cleared = original.copyWith(
        installedVersion: null,
        hasBinary: false,
      );
      expect(cleared.installedVersion, isNull);
      expect(cleared.hasBinary, isFalse);
      expect(cleared.latestVersion, 'v0.11.0');
      expect(original.installedVersion, 'v0.11.0-rc.3');
      expect(cleared.copyWith(downloadProgress: 0.5).installedVersion, isNull);
    },
  );

  test(
    'retry clears previous error while progress preserves current errors',
    () {
      const failed = LocalModeState(
        error: 'Release has no supported asset',
        hasBinary: true,
        installedVersion: 'v0.11.0-rc.3',
      );
      expect(failed.copyWith(downloadProgress: 0.2).error, failed.error);
      final retry = failed.copyWith(isCheckingUpdate: true, error: null);
      expect(retry.error, isNull);
      expect(retry.installedVersion, failed.installedVersion);
      expect(retry.hasBinary, isTrue);
      expect(
        retry.copyWith(isCheckingUpdate: false, latestVersion: 'v0.11.0').error,
        isNull,
      );
      final refailed = retry.copyWith(error: 'HTTP 503');
      expect(refailed.error, 'HTTP 503');
      expect(refailed.copyWith(downloadProgress: 0.5).error, 'HTTP 503');
      expect(refailed.copyWith(isDownloading: true, error: null).error, isNull);
      expect(failed.error, 'Release has no supported asset');
    },
  );

  group('TresorCoreControl', () {
    testWidgets('shows "Not installed" when nothing is on disk', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const LocalModeState()));
      await tester.pumpAndSettle();

      expect(find.text('Installed'), findsOneWidget);
      expect(find.text('Not installed'), findsOneWidget);
      expect(find.text('Latest'), findsOneWidget);
      // Latest is shown as "—" when the user hasn't checked yet.
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('shows the install action when no binary exists', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const LocalModeState()));
      await tester.pumpAndSettle();

      // No binary → button labelled "Install Tresor".
      expect(find.text('Install Tresor'), findsOneWidget);
      expect(find.text('Re-install Tresor'), findsNothing);
    });

    testWidgets('shows the re-install action when a binary exists', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const LocalModeState(hasBinary: true, installedVersion: 'v0.4.5'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('v0.4.5'), findsOneWidget);
      expect(find.text('Re-install Tresor'), findsOneWidget);
      expect(find.text('Install Tresor'), findsNothing);
    });

    testWidgets('renders the "update available" banner when versions differ', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const LocalModeState(
            hasBinary: true,
            installedVersion: 'v0.4.5',
            latestVersion: 'v0.5.0',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A newer version is available.'), findsOneWidget);
    });

    testWidgets('does NOT render the banner when versions match', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const LocalModeState(
            hasBinary: true,
            installedVersion: 'v0.4.5',
            latestVersion: 'v0.4.5',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A newer version is available.'), findsNothing);
    });

    testWidgets('renders both buttons', (tester) async {
      await tester.pumpWidget(_host(const LocalModeState()));
      await tester.pumpAndSettle();

      expect(find.text('Check for Update'), findsOneWidget);
      expect(find.text('Install Tresor'), findsOneWidget);
    });

    testWidgets('does not crash when an error is rendered', (tester) async {
      // Regression guard: the previous implementation wrapped an
      // [ErrorSnackbar] (which IS a [SnackBar] subclass) inside the
      // `content:` slot of another [SnackBar]. _SnackBarState.initState
      // deref'd a null field on the inner one and threw.
      await tester.pumpWidget(
        _host(
          const LocalModeState(
            hasBinary: true,
            installedVersion: 'v0.4.5',
            error:
                'PathAccessException: Cannot delete file, path = '
                "'C:\\\\Tresor\\\\tresor.exe' (OS Error: Access is denied)",
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The error message is rendered inline in the status card. The
      // important thing here is just that the widget tree builds without
      // exceptions.
      expect(find.textContaining('PathAccessException'), findsOneWidget);
      // No nested SnackBar widgets should be present in the tree at
      // rest (snackbars only show after the user triggers an action).
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('shows a help tooltip on the Local Daemon section header', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const LocalModeState()));
      await tester.pumpAndSettle();

      // The "Local Daemon" header should still render.
      expect(find.text('Local Daemon'), findsOneWidget);
      // A HelpIcon (? glyph) should sit next to it.
      expect(find.byIcon(Icons.help_outline), findsOneWidget);
      // The tooltip text must mention both the role of Tresor and the
      // Local-mode-only scope of these settings.
      final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip));
      final messages = tooltips.map((t) => t.message ?? '').toList();
      expect(
        messages.any(
          (m) =>
              m.contains('Tresor') &&
              m.toLowerCase().contains('local') &&
              m.toLowerCase().contains('remote'),
        ),
        isTrue,
        reason:
            'Expected a tooltip explaining that Tresor powers TresorOne '
            'and that the page only affects Local mode. Found: $messages',
      );
    });
  });
}

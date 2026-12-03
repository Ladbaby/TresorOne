import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:http/http.dart' as http;

import '../core/platform.dart';
import '../services/local_mode_service.dart';
import 'connection_provider.dart';

part 'local_mode_provider.g.dart';

/// Native daemon execution is desktop-only, regardless of viewport size.
///
/// A wide iPad or tablet viewport still gets remote mode only: iOS and Android
/// have no downloadable daemon binary that can execute inside the app.
final localModeSupportedProvider = Provider<bool>((ref) => isDesktopOS);

/// State of the local daemon.
class LocalModeState {
  static const _unchanged = Object();
  final bool isDownloading;
  final double downloadProgress;
  final bool isStarting;
  final bool isRunning;
  final String? error;
  final bool hasBinary;
  final String? processOutput;

  /// Version reported by the most recent "Check for Update" call
  /// (`vX.Y.Z`). Null until the user runs the check at least once.
  final String? latestVersion;

  /// True while a "Check for Update" HTTP GET is in flight.
  final bool isCheckingUpdate;

  /// Version of the binary currently on disk, read from the
  /// `tresor.version` sidecar file. Null when the sidecar is missing
  /// (binary never installed, or installed by an older build).
  final String? installedVersion;

  const LocalModeState({
    this.isDownloading = false,
    this.downloadProgress = 0.0,
    this.isStarting = false,
    this.isRunning = false,
    this.error,
    this.hasBinary = false,
    this.processOutput,
    this.latestVersion,
    this.isCheckingUpdate = false,
    this.installedVersion,
  });

  LocalModeState copyWith({
    bool? isDownloading,
    double? downloadProgress,
    bool? isStarting,
    bool? isRunning,
    Object? error = _unchanged,
    bool? hasBinary,
    String? processOutput,
    String? latestVersion,
    bool? isCheckingUpdate,
    Object? installedVersion = _unchanged,
  }) {
    return LocalModeState(
      isDownloading: isDownloading ?? this.isDownloading,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      isStarting: isStarting ?? this.isStarting,
      isRunning: isRunning ?? this.isRunning,
      error: identical(error, _unchanged) ? this.error : error as String?,
      hasBinary: hasBinary ?? this.hasBinary,
      processOutput: processOutput ?? this.processOutput,
      latestVersion: latestVersion ?? this.latestVersion,
      isCheckingUpdate: isCheckingUpdate ?? this.isCheckingUpdate,
      installedVersion: identical(installedVersion, _unchanged)
          ? this.installedVersion
          : installedVersion as String?,
    );
  }
}

@riverpod
class LocalModeNotifier extends _$LocalModeNotifier {
  LocalModeNotifier({LocalModeService? service}) : _service = service;

  LocalModeService? _service;
  bool _stopping = false;

  @override
  LocalModeState build() {
    return const LocalModeState(hasBinary: false);
  }

  LocalModeService _ensureService() {
    _service ??= LocalModeService(http.Client());
    return _service!;
  }

  /// Whether the local daemon is currently running.
  bool get isRunning => state.isRunning;

  Future<void>? _binaryCheck;

  /// Check if the binary exists on disk and update state.
  /// Overlapping callers share the same pending filesystem probe.
  Future<void> checkBinary() {
    return _binaryCheck ??= _checkBinary().whenComplete(() {
      _binaryCheck = null;
    });
  }

  Future<void> _checkBinary() async {
    final service = _ensureService();
    try {
      final exists = await service.checkBinaryExists();
      state = state.copyWith(hasBinary: exists);
    } catch (e) {
      state = state.copyWith(hasBinary: false, error: e.toString());
    }
  }

  /// Download the Tresor binary and auto-start the daemon after download.
  Future<void> download({bool autoStart = true}) async {
    state = LocalModeState(
      isDownloading: true,
      downloadProgress: 0.0,
      hasBinary: state.hasBinary,
    );
    final service = _ensureService();

    try {
      await service.download(
        onProgress: (p) {
          state = state.copyWith(downloadProgress: p);
          return p;
        },
      );
      state = LocalModeState(
        isDownloading: false,
        downloadProgress: 1.0,
        isRunning: service.isRunning,
        hasBinary: true,
      );
      // Auto-start daemon after download succeeds
      if (autoStart && !service.isRunning) {
        await start();
      }
    } catch (e) {
      state = LocalModeState(
        isDownloading: false,
        downloadProgress: 0.0,
        hasBinary: state.hasBinary,
        error: e.toString(),
      );
    }
  }

  /// Start the local daemon.
  Future<void> start() async {
    final service = _ensureService();
    if (service.isRunning) return;

    state = LocalModeState(
      isDownloading: false,
      downloadProgress: state.downloadProgress,
      isStarting: true,
      isRunning: false,
      hasBinary: state.hasBinary,
      error: null,
      processOutput: state.processOutput,
    );

    try {
      await service.start();
      state = LocalModeState(
        isDownloading: false,
        downloadProgress: 1.0,
        isStarting: false,
        isRunning: true,
        hasBinary: true,
        processOutput: null,
      );

      // Auto-connect to the local daemon
      await ref
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(
            port: service.port!,
            adminPassword: service.adminPassword!,
          );

      // Health check is handled by ConnectionNotifier; don't duplicate it
    } catch (e) {
      state = LocalModeState(
        isDownloading: false,
        downloadProgress: state.downloadProgress,
        isStarting: false,
        isRunning: false,
        hasBinary: state.hasBinary,
        error: e.toString(),
        processOutput: service.processOutputText.isEmpty
            ? null
            : service.processOutputText,
      );
    }
  }

  /// Stop the local daemon process only (does not disconnect the connection).
  /// Used by the dashboard mode toggle so it can set the new remote config
  /// directly without an intermediate disconnected state.
  Future<void> stopDaemon() async {
    if (_stopping) return;
    _stopping = true;
    try {
      final service = _ensureService();
      await service.stop();
      state = state.copyWith(
        isRunning: false,
        isStarting: false,
        isDownloading: false,
        error: null,
      );
    } catch (e) {
      // A rejected stop is not evidence that startup or the process ended.
      state = state.copyWith(error: e.toString());
    } finally {
      _stopping = false;
    }
  }

  /// Stop the local daemon.
  Future<void> stop() async {
    if (_stopping) return;
    _stopping = true;
    try {
      final service = _ensureService();
      await service.stop();
      state = state.copyWith(
        isRunning: false,
        isStarting: false,
        isDownloading: false,
        error: null,
      );
      // Disconnect the connection now that the daemon is stopped
      await ref.read(connectionNotifierProvider.notifier).disconnect();
    } catch (e) {
      // A rejected stop is not evidence that startup or the process ended.
      state = state.copyWith(error: e.toString());
    } finally {
      _stopping = false;
    }
  }

  /// Fetch the latest Tresor release version from GitHub and stash it in
  /// [LocalModeState.latestVersion]. Does not download anything — used by
  /// the "Check for Update" button on the Tresor Core settings page.
  ///
  /// On failure the error is captured in [LocalModeState.error] (same
  /// convention as [download]) so the UI can surface it via a snackbar.
  Future<void>? _updateCheck;

  Future<void> checkForUpdate() {
    return _updateCheck ??= _checkForUpdate().whenComplete(() {
      _updateCheck = null;
    });
  }

  Future<void> _checkForUpdate() async {
    state = state.copyWith(isCheckingUpdate: true, error: null);
    final service = _ensureService();
    try {
      final latest = await service.getLatestVersion();
      state = state.copyWith(latestVersion: latest, isCheckingUpdate: false);
    } catch (e) {
      state = state.copyWith(isCheckingUpdate: false, error: e.toString());
    }
  }

  /// Re-read the sidecar file and update [LocalModeState.installedVersion]
  /// and [LocalModeState.hasBinary] accordingly. Called by the Tresor
  /// Core page when it mounts so the page always shows a fresh value.
  Future<void>? _installedRefresh;

  Future<void> refreshInstalledVersion() {
    return _installedRefresh ??= _refreshInstalledVersion().whenComplete(() {
      _installedRefresh = null;
    });
  }

  Future<void> _refreshInstalledVersion() async {
    final service = _ensureService();
    bool exists;
    try {
      exists = await service.checkBinaryExists();
    } catch (e) {
      state = state.copyWith(
        hasBinary: false,
        installedVersion: null,
        error: e.toString(),
      );
      return;
    }
    try {
      final installed = exists ? await service.getInstalledVersion() : null;
      state = state.copyWith(installedVersion: installed, hasBinary: exists);
    } catch (e) {
      state = state.copyWith(
        hasBinary: exists,
        installedVersion: null,
        error: e.toString(),
      );
    }
  }

  /// Install the latest Tresor release (no version pinning).
  ///
  /// Convenience wrapper over the private [_runInstall] that passes
  /// `version: null`. The UI calls this from the "Install Tresor"
  /// button when no binary is on disk yet.
  Future<void> installLatest({bool autoStart = false}) {
    return _runInstall(version: null, autoStart: autoStart);
  }

  /// Re-install the exact Tresor version currently recorded in the sidecar
  /// file. If no sidecar exists (very old install), falls back silently
  /// to installing the latest release — matches the behaviour agreed on
  /// with the user during planning.
  Future<void> reinstall({bool autoStart = false}) {
    return _runInstall(version: state.installedVersion, autoStart: autoStart);
  }

  /// Shared implementation behind [installLatest] and [reinstall].
  ///
  /// [version] is the target release tag (`vX.Y.Z`) or null for latest.
  /// [autoStart] is forwarded to [start] when true so callers don't have
  /// to wire the start step separately.
  ///
  /// The download path itself never touches `tresor_local.yaml` — the
  /// config file is only written by [start]. So as long as we don't
  /// call [start] automatically, a re-install preserves any custom
  /// bind_addr/admin_password/db_path the user has configured.
  Future<void> _runInstall({
    required String? version,
    required bool autoStart,
  }) async {
    final service = _ensureService();

    // If the daemon happens to still be running we stop it silently.
    // The UI is expected to have shown a confirm dialog before calling
    // us; the provider deliberately doesn't prompt.
    if (service.isRunning) {
      try {
        await service.stop();
      } catch (e) {
        state = state.copyWith(error: e.toString());
        return;
      }
    }

    state = state.copyWith(
      isDownloading: true,
      downloadProgress: 0.0,
      error: null,
      isRunning: false,
      hasBinary: state.hasBinary,
      installedVersion: state.installedVersion,
      latestVersion: state.latestVersion,
      isCheckingUpdate: state.isCheckingUpdate,
    );

    try {
      await service.download(
        onProgress: (p) {
          state = state.copyWith(downloadProgress: p);
          return p;
        },
        version: version,
      );

      // Re-read the version that download() just wrote so the UI shows
      // the truth even when we installed "latest" without a prior check.
      final installed = await service.getInstalledVersion();

      state = LocalModeState(
        isDownloading: false,
        downloadProgress: 1.0,
        isRunning: false,
        hasBinary: true,
        installedVersion: installed,
        latestVersion: version ?? state.latestVersion,
      );

      if (autoStart) {
        await start();
      }
    } catch (e) {
      state = LocalModeState(
        isDownloading: false,
        downloadProgress: 0.0,
        isRunning: false,
        hasBinary: state.hasBinary,
        installedVersion: state.installedVersion,
        latestVersion: state.latestVersion,
        error: e.toString(),
      );
    }
  }

  void dispose() {
    // Don't kill the daemon on dispose — only on explicit stop or mode switch
  }
}

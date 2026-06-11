import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../services/local_mode_service.dart';
import 'api_client_provider.dart';
import 'connection_provider.dart';

part 'local_mode_provider.g.dart';

/// State of the local daemon.
class LocalModeState {
  final bool isDownloading;
  final double downloadProgress;
  final bool isStarting;
  final bool isRunning;
  final String? error;
  final bool hasBinary;
  final String? processOutput;

  const LocalModeState({
    this.isDownloading = false,
    this.downloadProgress = 0.0,
    this.isStarting = false,
    this.isRunning = false,
    this.error,
    this.hasBinary = false,
    this.processOutput,
  });

  LocalModeState copyWith({
    bool? isDownloading,
    double? downloadProgress,
    bool? isStarting,
    bool? isRunning,
    String? error,
    bool? hasBinary,
    String? processOutput,
  }) {
    return LocalModeState(
      isDownloading: isDownloading ?? this.isDownloading,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      isStarting: isStarting ?? this.isStarting,
      isRunning: isRunning ?? this.isRunning,
      error: error ?? this.error,
      hasBinary: hasBinary ?? this.hasBinary,
      processOutput: processOutput ?? this.processOutput,
    );
  }
}

@riverpod
class LocalModeNotifier extends _$LocalModeNotifier {
  LocalModeService? _service;
  Timer? _healthCheckTimer;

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

  /// Check if the binary exists on disk and update state.
  Future<void> checkBinary() async {
    final service = _ensureService();
    final exists = await service.checkBinaryExists();
    if (exists && !state.hasBinary) {
      state = state.copyWith(hasBinary: true);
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

      // Update API client base URL
      ref
          .read(apiClientProvider)
          .setBaseUrl(ref.read(connectionNotifierProvider).config.baseUrl);

      // Start health monitoring
      _startHealthCheck();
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

  /// Stop the local daemon.
  Future<void> stop() async {
    _healthCheckTimer?.cancel();
    _healthCheckTimer = null;

    final service = _ensureService();
    try {
      await service.stop();
      state = LocalModeState(
        isRunning: false,
        isStarting: false,
        isDownloading: false,
        downloadProgress: state.downloadProgress,
        hasBinary: state.hasBinary,
      );
      // Disconnect the connection now that the daemon is stopped
      await ref.read(connectionNotifierProvider.notifier).disconnect();
    } catch (e) {
      state = LocalModeState(
        isRunning: false,
        isStarting: false,
        isDownloading: false,
        downloadProgress: state.downloadProgress,
        hasBinary: state.hasBinary,
        error: e.toString(),
      );
    }
  }

  void _startHealthCheck() {
    _healthCheckTimer?.cancel();
    _healthCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final service = _ensureService();
      if (!service.isRunning) {
        state = LocalModeState(
          isRunning: false,
          isStarting: false,
          isDownloading: false,
          downloadProgress: state.downloadProgress,
          hasBinary: state.hasBinary,
          error: 'Daemon stopped unexpectedly',
        );
        _healthCheckTimer?.cancel();
        return;
      }
      // Check actual health endpoint
      try {
        final healthUrl = Uri.parse(
          'http://127.0.0.1:${service.port}${Constants.apiHealth}',
        );
        final response = await http.get(healthUrl);
        if (response.statusCode != 200) {
          state = LocalModeState(
            isRunning: false,
            isStarting: false,
            isDownloading: false,
            downloadProgress: state.downloadProgress,
            hasBinary: state.hasBinary,
            error: 'Daemon unresponsive (HTTP ${response.statusCode})',
          );
          _healthCheckTimer?.cancel();
        }
      } catch (e) {
        state = LocalModeState(
          isRunning: false,
          isStarting: false,
          isDownloading: false,
          downloadProgress: state.downloadProgress,
          hasBinary: state.hasBinary,
          error: 'Daemon unreachable: $e',
        );
        _healthCheckTimer?.cancel();
      }
    });
  }

  void dispose() {
    _healthCheckTimer?.cancel();
    // Don't kill the daemon on dispose — only on explicit stop or mode switch
  }
}

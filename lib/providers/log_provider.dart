import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/constants.dart';
import '../core/sse_client.dart';
import '../models/log_entry.dart';
import '../services/log_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'log_provider.g.dart';

/// Log buffer state with SSE subscription.
class LogState {
  final List<LogEntry> entries;
  final bool isStreaming;
  final int newEntryCount;
  final bool autoScroll;

  const LogState({
    this.entries = const [],
    this.isStreaming = false,
    this.newEntryCount = 0,
    this.autoScroll = true,
  });

  LogState copyWith({
    List<LogEntry>? entries,
    bool? isStreaming,
    int? newEntryCount,
    bool? autoScroll,
  }) {
    return LogState(
      entries: entries ?? this.entries,
      isStreaming: isStreaming ?? this.isStreaming,
      newEntryCount: newEntryCount ?? this.newEntryCount,
      autoScroll: autoScroll ?? this.autoScroll,
    );
  }
}

@Riverpod(keepAlive: true)
class LogNotifier extends _$LogNotifier {
  SseClient? _sseClient;
  StreamSubscription<LogEntry>? _subscription;
  bool _isStreaming = false;
  bool _disposed = false;

  @override
  LogState build() {
    final connection = ref.watch(connectionNotifierProvider);
    // If disconnected and the SSE stream is still active, shut it down.
    // This reacts to disconnect from any source (health check, 401, manual).
    // Uses instance field instead of state to avoid uninitialized state error.
    if (!connection.isConnected && _isStreaming) {
      dispose();
      _isStreaming = false;
    }
    return LogState(isStreaming: _isStreaming);
  }

  /// Fetch recent logs.
  Future<void> fetchRecent({int limit = 100}) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = LogService(client);

    try {
      final entries = await service.getRecent(limit: limit);
      // Only update entries, preserve streaming state
      state = state.copyWith(entries: entries);
    } catch (e) {
      // Only update entries on error, preserve streaming state
      state = state.copyWith(entries: []);
    }
  }

  /// Start SSE stream.
  Future<void> startStream() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    // Stop existing stream
    await stopStream();

    final client = ref.read(apiClientProvider);
    final service = LogService(client);
    _sseClient = service.createStream();

    _subscription = _sseClient!.stream.listen((entry) {
      if (_disposed) return;
      final entries = List<LogEntry>.from(state.entries);
      // Drop duplicates — the same entry can arrive via both the
      // REST backfill (most recent N) and the SSE stream on reconnect.
      final dupIdx = entries.indexWhere((e) => e.id == entry.id);
      if (dupIdx >= 0) {
        entries.removeAt(dupIdx);
      }
      // Insert at the sorted descending-id position so out-of-order
      // arrivals (e.g. SSE reconnect after window was unfocused) don't
      // corrupt the display order. Mirrors the upstream web UI fix.
      var lo = 0;
      var hi = entries.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (entries[mid].id > entry.id) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      entries.insert(lo, entry);
      // Ring buffer
      if (entries.length > Constants.logBufferSize) {
        entries.removeRange(Constants.logBufferSize, entries.length);
      }
      if (state.autoScroll) {
        state = LogState(entries: entries, isStreaming: true, autoScroll: true);
      } else {
        state = state.copyWith(
          entries: entries,
          newEntryCount: state.newEntryCount + 1,
        );
      }
    });

    _isStreaming = true;
    state = state.copyWith(isStreaming: true, newEntryCount: 0);
    await _sseClient!.connect();
  }

  /// Stop SSE stream.
  Future<void> stopStream() async {
    _sseClient?.disconnect();
    _sseClient = null;
    await _subscription?.cancel();
    _subscription = null;
    _isStreaming = false;
    _disposed = false;
    state = state.copyWith(isStreaming: false);
  }

  /// Clear the in-memory buffer.
  void clearBuffer() {
    state = LogState(
      entries: const [],
      isStreaming: _isStreaming,
      newEntryCount: 0,
      autoScroll: state.autoScroll,
    );
  }

  /// Scroll to bottom (consume new entries).
  void scrollToBottom() {
    state = state.copyWith(newEntryCount: 0, autoScroll: true);
  }

  /// Toggle auto-scroll on/off.
  void toggleAutoScroll() {
    state = state.copyWith(autoScroll: !state.autoScroll);
    if (state.autoScroll) {
      state = state.copyWith(newEntryCount: 0);
    }
  }

  /// Set auto-scroll to a specific value (idempotent).
  void setAutoScroll(bool value) {
    state = state.copyWith(autoScroll: value);
    if (value) {
      state = state.copyWith(newEntryCount: 0);
    }
  }

  void dispose() {
    // Stop the SSE client first to halt the source of events,
    // then cancel the subscription to prevent late writes to disposed state.
    _disposed = true;
    _sseClient?.disconnect();
    _sseClient = null;
    _subscription?.cancel();
    _subscription = null;
  }
}

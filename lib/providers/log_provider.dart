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
  // True when the user has explicitly paused the feed via the
  // Pause/Resume button. Gates build()'s auto-start microtask so a
  // reconnect (or reactive rebuild) does not silently restart the
  // stream while the user wants it stopped. Reset only by resumeStream().
  bool _userPaused = false;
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
    // If the connection is up and we are not yet streaming, the Logs tab
    // was mounted (or remounted after reconnect) and the user expects
    // live entries to populate on their own. Kick off the stream and a
    // fresh backfill so the tab "refreshes itself" without manual action.
    // The guard uses _isStreaming (which is only cleared via stopStream /
    // the disconnect branch above) so we don't restart on every reactive
    // build pass — only the first time streaming is needed. The
    // _userPaused flag blocks the auto-start when the user has explicitly
    // paused the feed via the Pause/Resume button, so reconnects don't
    // silently resume streaming.
    if (connection.isConnected && !_isStreaming && !_userPaused) {
      // Defer to a microtask so we don't mutate state during build().
      // ref.read is safe inside a Notifier, but the actual fetch/stream
      // startup uses async APIs that should not run synchronously here.
      Future.microtask(() async {
        await fetchRecent(limit: 1000);
        await startStream();
      });
    }
    // Preserve the existing buffer when the provider rebuilds. The
    // build() method runs reactively on every connection state change
    // (health check, reconnect toggle, etc.), and a previous version
    // returned a fresh `LogState(isStreaming: _isStreaming)` here which
    // silently wiped the buffered entries to []. That made it look like
    // the log was "not refreshing" — the stream was emitting entries
    // correctly, but each build pass threw them away.
    //
    // Use [stateOrNull] so the first build (where [state] would throw
    // "Tried to read the state of an uninitialized provider") gets a
    // fresh `LogState` instead. On subsequent rebuilds the existing
    // state is preserved, which keeps the buffered entries intact.
    final current = stateOrNull;
    if (current == null) {
      return LogState(isStreaming: _isStreaming);
    }
    return current.copyWith(isStreaming: _isStreaming);
  }

  /// Fetch recent logs.
  Future<void> fetchRecent({int limit = 100}) async {
    // Guard against writing to state after teardown. If a microtask from
    // a prior build() call is still pending when the notifier is being
    // torn down (e.g. disconnect fires between schedule and run), we
    // must not overwrite state with stale entries.
    if (_disposed) return;

    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = LogService(client);

    try {
      final entries = await service.getRecent(limit: limit);
      // Re-check after the await — the notifier may have been torn down
      // while the request was in flight.
      if (_disposed) return;
      // Only update entries, preserve streaming state
      state = state.copyWith(entries: entries);
    } catch (e) {
      if (_disposed) return;
      // Only update entries on error, preserve streaming state
      state = state.copyWith(entries: []);
    }
  }

  /// Start SSE stream.
  Future<void> startStream() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    // Stop existing stream. stopStream() also clears _disposed (set by
    // the disconnect branch in build()), so the stream listener below
    // is allowed to write entries again.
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

  /// Pause the SSE stream (user-initiated). Stops the SSE client so no
  /// new entries arrive while paused. Sets [_userPaused] so build()'s
  /// auto-start microtask stays blocked across reconnects until the
  /// user calls [resumeStream]. Resets [newEntryCount] since the
  /// stream is no longer producing anything to count.
  Future<void> pauseStream() async {
    _userPaused = true;
    await stopStream();
    state = state.copyWith(newEntryCount: 0);
  }

  /// Resume the SSE stream after a user-initiated pause. Clears
  /// [_userPaused] so build()'s auto-start guard is re-enabled, then
  /// starts a fresh SSE stream. Does NOT call [fetchRecent] — the SSE
  /// stream will deliver any entries that arrived during the pause,
  /// and the listener's id-based deduplication handles overlap with
  /// the existing buffer without wiping the user's scroll position.
  /// No-op if the connection is not currently up; build()'s auto-start
  /// guard will pick up the resume on the next reactive build once
  /// the connection returns.
  Future<void> resumeStream() async {
    _userPaused = false;
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    await startStream();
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

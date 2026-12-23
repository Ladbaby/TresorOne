import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../core/sse_client.dart';
import '../models/log_entry.dart';
import '../services/log_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';
import 'window_visible_provider.dart';

part 'log_provider.g.dart';

/// Whether the Logs destination is actively selected.
///
/// Defaults to `true` so the provider preserves its existing public behavior
/// when it is used outside the dashboard (including provider tests). The
/// dashboard explicitly disables it whenever its retained Logs branch is
/// offstage.
final logStreamEnabledProvider = StateProvider<bool>((ref) => true);

/// Log buffer state with SSE subscription.

/// Log buffer state with SSE subscription.
class LogState {
  final List<LogEntry> entries;
  final bool isStreaming;
  final int newEntryCount;
  final bool autoScroll;

  /// True once the initial REST backfill (or the first live SSE entry) for the
  /// current connection has resolved. While false and the buffer is empty the
  /// Logs tab shows its loading spinner; once true it shows the empty state
  /// instead, so a daemon with no log history does not spin forever.
  final bool backfilled;

  const LogState({
    this.entries = const [],
    this.isStreaming = false,
    this.newEntryCount = 0,
    this.autoScroll = true,
    this.backfilled = false,
  });

  LogState copyWith({
    List<LogEntry>? entries,
    bool? isStreaming,
    int? newEntryCount,
    bool? autoScroll,
    bool? backfilled,
  }) {
    return LogState(
      entries: entries ?? this.entries,
      isStreaming: isStreaming ?? this.isStreaming,
      newEntryCount: newEntryCount ?? this.newEntryCount,
      autoScroll: autoScroll ?? this.autoScroll,
      backfilled: backfilled ?? this.backfilled,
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
  // stream while the user wants it stopped. Cleared on a NEW endpoint
  // (see build()) and by resumeStream().
  bool _userPaused = false;
  // Base URL of the endpoint the current buffer/stream was last
  // populated for. Used to detect "the user switched endpoints" so we
  // can wipe the stale buffer and clear the pause flag. Set in build()
  // (whenever connected) and used by the _beginStream identity guard to
  // drop stale streams during a rapid A→B→C switch. NOT touched on a raw
  // disconnect, so a reactive rebuild that lands on a disconnected/default
  // state never mis-fires.
  String? _streamBaseUrl;
  bool _isWindowVisible = true;
  bool _isStreamEnabled = true;

  bool get _canStream => _isStreamEnabled && _isWindowVisible;

  @override
  LogState build() {
    final connection = ref.watch(connectionNotifierProvider);
    final baseUrl = connection.config.baseUrl;
    final visible = ref.watch(windowVisibleProvider);
    final streamEnabled = ref.watch(logStreamEnabledProvider);
    _isWindowVisible = visible;
    _isStreamEnabled = streamEnabled;

    // Stop the stream when the window is hidden/minimized or the retained Logs
    // route is offstage. Keep streaming when visible but unfocused.
    // The buffer remains available for backfill when returning to Logs.
    ref.listen<bool>(logStreamEnabledProvider, (prev, streamEnabled) {
      if (!streamEnabled && _isStreaming) {
        _sseClient?.disconnect();
        _sseClient = null;
        _subscription?.cancel();
        _subscription = null;
        _isStreaming = false;
        state = state.copyWith(isStreaming: false);
      }
    });

    // Hidden/minimized windows tear down SSE but keep the buffer. Visibility
    // resumes backfill/streaming without requiring window focus.
    ref.listen<bool>(windowVisibleProvider, (prev, visible) {
      if (!visible && _isStreaming) {
        _sseClient?.disconnect();
        _sseClient = null;
        _subscription?.cancel();
        _subscription = null;
        _isStreaming = false;
        state = state.copyWith(isStreaming: false);
      }
    });

    // (1) NEW ENDPOINT: connected, and we have served a different endpoint
    // before. The user switched daemons, so:
    //   - tear down any leftover SSE client (it is still talking to the old
    //     endpoint and would keep appending stale entries),
    //   - wipe the buffered entries (they belong to the previous daemon),
    //   - clear _userPaused (a fresh connection always starts live).
    // We inline the teardown rather than calling stopStream() (which
    // preserves the buffer via copyWith, defeating the wipe) and do NOT
    // mark any "disposed" flag, so the auto-start backfill below still
    // runs and replaces the buffer with the new endpoint's logs.
    if (connection.isConnected &&
        _streamBaseUrl != null &&
        _streamBaseUrl != baseUrl) {
      final prevAutoScroll = stateOrNull?.autoScroll ?? true;
      _sseClient?.disconnect();
      _sseClient = null;
      _subscription?.cancel();
      _subscription = null;
      _isStreaming = false;
      _userPaused = false;
      // Adopt the new endpoint as the one we now serve, so the startStream()
      // identity guard below lets the fresh stream through and a subsequent
      // build() pass doesn't re-trigger this branch.
      _streamBaseUrl = baseUrl;
      state = LogState(isStreaming: false, autoScroll: prevAutoScroll);
    }

    // (2) SAME ENDPOINT, BUT DISCONNECTED: tear down the stream but preserve
    // the buffer so the user can still inspect what was buffered before the
    // drop. Inlined here (not via dispose) so no teardown flag is set.
    if (!connection.isConnected && _isStreaming) {
      _sseClient?.disconnect();
      _sseClient = null;
      _subscription?.cancel();
      _subscription = null;
      _isStreaming = false;
    }

    // (3) AUTO-START: connected, not streaming, not user-paused. Kick off a
    // fresh backfill + stream. Fires on first connect, after a same-endpoint
    // reconnect, and (because branch 1 cleared the flags) after switching
    // endpoints.
    //
    // Capture the ApiClient HERE — inside build(), where ref is valid — and
    // hand it to the deferred work. The deferred _autoStart must NOT call
    // ref.read: build() may schedule the microtask, then a further dependency
    // change marks this element outdated, and a ref.read inside the microtask
    // throws "Cannot use ref functions after the dependency of a provider
    // changed but before the provider rebuilt". Reading ref inside build() and
    // passing the value along is safe.
    if (connection.isConnected &&
        visible &&
        streamEnabled &&
        !_isStreaming &&
        !_userPaused) {
      final client = ref.read(apiClientProvider);
      // Defer to a microtask so we don't mutate state during build().
      Future.microtask(() => _autoStart(client, baseUrl));
    }

    // Record the endpoint we are currently serving. Set here (in build())
    // rather than in _beginStream so that an endpoint switch is detected
    // even if the user pauses before the first stream fully starts.
    if (connection.isConnected) {
      _streamBaseUrl = baseUrl;
    }

    // Preserve the existing buffer when the provider rebuilds. The build()
    // method runs reactively on every connection state change (health
    // check, reconnect toggle, endpoint switch, etc.). Use [stateOrNull] so
    // the first build (where [state] would throw "Tried to read the state
    // of an uninitialized provider") gets a fresh LogState instead.
    final current = stateOrNull;
    if (current == null) {
      return LogState(isStreaming: _isStreaming);
    }
    return current.copyWith(isStreaming: _isStreaming);
  }

  /// Deferred auto-start: backfill the recent logs then start the SSE stream,
  /// using an [ApiClient] captured in build(). Performs no ref reads (see
  /// build() for why). Bails if the endpoint we are serving has since changed
  /// or the user has paused/disconnected.
  Future<void> _autoStart(ApiClient client, String baseUrl) async {
    // Backfill the recent logs first so the buffer is populated immediately.
    final service = LogService(client);
    try {
      final entries = await service.getRecent(limit: 1000);
      // Re-check after the await: the user may have switched endpoints (or
      // disconnected) while the request was in flight. Don't write the old
      // endpoint's results into the new session.
      if (_streamBaseUrl != null && _streamBaseUrl != baseUrl) return;
      if (!_canStream) return;
      state = state.copyWith(entries: entries, backfilled: true);
    } catch (_) {
      if (_streamBaseUrl != null && _streamBaseUrl != baseUrl) return;
      if (!_canStream) return;
      state = state.copyWith(entries: [], backfilled: true);
    }
    if (_userPaused || !_canStream) return;
    await _beginStream(client, baseUrl);
  }

  /// Fetch recent logs against the current connection (public; safe to call
  /// from user-initiated actions such as a manual refresh button).
  Future<void> fetchRecent({int limit = 100}) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    final baseUrl = connection.config.baseUrl;

    final client = ref.read(apiClientProvider);
    final service = LogService(client);
    try {
      final entries = await service.getRecent(limit: limit);
      // Re-check after the await: the user may have switched endpoints (or
      // disconnected) while the request was in flight. Don't write the old
      // endpoint's results into the new session.
      final now = ref.read(connectionNotifierProvider);
      if (!now.isConnected || now.config.baseUrl != baseUrl) return;
      state = state.copyWith(entries: entries, backfilled: true);
    } catch (_) {
      final now = ref.read(connectionNotifierProvider);
      if (!now.isConnected || now.config.baseUrl != baseUrl) return;
      state = state.copyWith(entries: [], backfilled: true);
    }
  }

  /// Start the SSE stream. Public entry point (user-initiated); reads the
  /// current connection state and delegates to [_beginStream].
  Future<void> startStream() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected || !_canStream) {
      return;
    }
    final client = ref.read(apiClientProvider);
    await _beginStream(client, connection.config.baseUrl);
  }

  /// Shared SSE startup used by both the public [startStream] and the
  /// deferred [_autoStart]. [baseUrl] is the endpoint this stream should
  /// serve. Bails if we are no longer serving [baseUrl] (rapid A→B→C switch)
  /// or if the stream is already running.
  Future<void> _beginStream(ApiClient client, String baseUrl) async {
    // Bail if we are already serving a different endpoint (rapid A→B→C
    // switch). A null _streamBaseUrl means first connect — not a mismatch.
    if (_streamBaseUrl != null && _streamBaseUrl != baseUrl) return;
    if (!_canStream) return;

    // Stop existing stream first.
    await stopStream();

    final service = LogService(client);
    _sseClient = service.createStream();

    _subscription = _sseClient!.stream.listen((entry) {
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
        state = state.copyWith(
          entries: entries,
          isStreaming: true,
          autoScroll: true,
          backfilled: true,
        );
      } else {
        state = state.copyWith(
          entries: entries,
          newEntryCount: state.newEntryCount + 1,
          backfilled: true,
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
      // Clearing is deliberate: the resulting empty buffer is the answer, not
      // "still loading", so the empty state shows instead of a spinner.
      backfilled: true,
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
    _sseClient?.disconnect();
    _sseClient = null;
    _subscription?.cancel();
    _subscription = null;
  }
}

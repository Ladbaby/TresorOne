import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/constants.dart';
import '../models/quota.dart';
import '../services/quota_service.dart';
import 'api_client_provider.dart';
import 'connection_provider.dart';

part 'quota_provider.g.dart';

/// Provider allowance readings, keyed by downstream id.
///
/// A provider that is not in this map reports nothing, and must therefore
/// render nothing about its allowance: no chip, no section, no "unavailable"
/// hint. That is the whole contract — the daemon omits the entry for a
/// provider that declares no quota, has never been read, or cannot be read,
/// and the UI simply has nothing to draw.
///
/// Reads are silent on failure: an allowance is a convenience, and a daemon
/// that cannot read one must not produce a banner over the provider list.
/// A failed read keeps whatever is already cached rather than blanking chips.
@Riverpod(keepAlive: true)
class Quotas extends _$Quotas {
  bool _disposed = false;
  bool _listening = false;

  /// The read triggered by opening the provider list, while it is still
  /// running. Opening the tab and loading the list can both ask at once;
  /// sharing the in-flight call keeps one read per open, not two.
  Future<void>? _readNowInFlight;

  @override
  Map<String, QuotaReading> build() {
    if (!_listening) {
      _listening = true;
      ref.onDispose(() => _disposed = true);
      // Readings belong to the daemon session they were read on. A
      // disconnection or reconnect means they describe a daemon (or an
      // account) we can no longer speak for.
      ref.listen(connectionNotifierProvider, (previous, next) {
        if (previous != null &&
            (previous.isConnected != next.isConnected ||
                !identical(previous.config, next.config) ||
                previous.token != next.token)) {
          _readNowInFlight = null;
          state = const {};
        }
      });
    }
    return const {};
  }

  /// Fetch every provider's allowance reading.
  ///
  /// [readNow] re-reads every enabled provider on the daemon first
  /// (`POST /api/quotas`); the plain GET only serves what is cached. Opening
  /// the provider list uses [readNow] so the pane has figures immediately
  /// instead of filling in on a later poll.
  Future<void> load({bool readNow = false}) {
    if (readNow) {
      final inFlight = _readNowInFlight;
      if (inFlight != null) return inFlight;
      final run = _load(readNow: true);
      _readNowInFlight = run;
      return run.whenComplete(() {
        if (identical(_readNowInFlight, run)) _readNowInFlight = null;
      });
    }
    return _load(readNow: false);
  }

  Future<void> _load({required bool readNow}) async {
    if (_disposed) return;
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    try {
      final service = QuotaService(ref.read(apiClientProvider));
      final readings = readNow
          ? await service.refreshAll()
          : await service.list();
      if (_disposed) return;
      final current = ref.read(connectionNotifierProvider);
      // The fetch may have crossed a reconnect; publishing the old daemon's
      // readings into the new session would describe the wrong accounts.
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        return;
      }
      state = readings;
    } catch (_) {
      // Keep whatever is already cached rather than blanking the chips.
    }
  }

  /// Read one provider's allowance now (`POST …/quota/refresh`).
  ///
  /// Silent on failure like [load]: the provider may legitimately report
  /// nothing, which the pane already renders as silence.
  Future<void> refreshOne(String downstreamId) async {
    if (_disposed) return;
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    try {
      final reading = await QuotaService(
        ref.read(apiClientProvider),
      ).refresh(downstreamId);
      if (_disposed) return;
      final current = ref.read(connectionNotifierProvider);
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        return;
      }
      final next = Map<String, QuotaReading>.from(state);
      if (reading.hasContent) {
        next[downstreamId] = reading;
      } else {
        next.remove(downstreamId);
      }
      state = next;
    } catch (_) {
      // A failed single read leaves the cached figure alone.
    }
  }

  /// Drop a provider's cached reading locally, mirroring the daemon's
  /// `forgetQuota` on a declaration change. The next read repopulates it.
  void forget(String downstreamId) {
    if (!state.containsKey(downstreamId)) return;
    final next = Map<String, QuotaReading>.from(state)..remove(downstreamId);
    state = next;
  }

  /// Publish a reading the daemon already resolved — the one that rides on a
  /// discovery response. The discover handler forgets its cache *after*
  /// adopting, so a plain GET would miss the figure until a later read;
  /// showing the response's reading is what makes the balance appear the
  /// moment the endpoint is saved.
  void put(String downstreamId, QuotaReading reading) {
    if (_disposed) return;
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    final next = Map<String, QuotaReading>.from(state);
    if (reading.hasContent) {
      next[downstreamId] = reading;
    } else {
      next.remove(downstreamId);
    }
    state = next;
  }
}

/// Refreshes allowance readings, but only while the providers tab is open:
/// a balance is stale the moment it is read, but nobody is looking at a tab
/// they are not on. The daemon does the poll-side work, so this timer is
/// only a keep-fresh nudge.
///
/// Watched by the dashboard shell with the selected tab; `null` (or any
/// other tab) stops the timer. Entering the providers tab reads now, because
/// a cached figure is either missing or describes a key the user has since
/// replaced.
@riverpod
class QuotaPolling extends _$QuotaPolling {
  Timer? _timer;
  bool _disposed = false;

  @override
  void build(String? tab) {
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      _timer = null;
    });
    if (tab != 'downstreams') return;
    // Read on open; the interval is only the keep-fresh nudge after that.
    Future.microtask(() {
      if (_disposed) return;
      ref.read(quotasProvider.notifier).load(readNow: true);
    });
    _timer = Timer.periodic(Constants.quotaRefreshInterval, (_) {
      if (_disposed) return;
      ref.read(quotasProvider.notifier).load();
    });
  }
}

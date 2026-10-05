import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/usage_stats.dart';
import '../services/stats_service.dart';
import 'api_client_provider.dart';
import 'connection_provider.dart';

part 'stats_provider.g.dart';

/// Aggregated token-usage statistics for the Dashboard tab.
///
/// keepAlive so the loaded stats and the active range survive tab switches.
/// The screen reads [range]/[customFrom]/[customTo] to highlight the active
/// filter chip; these are refreshed together with [state] so a rebuild
/// always reflects the latest selection.
@Riverpod(keepAlive: true)
class Stats extends _$Stats {
  /// The active range preset (`last_7_days`, `custom`, ...).
  String range = 'last_7_days';

  /// Custom range bounds, populated only when [range] is `'custom'`.
  DateTime? customFrom;
  DateTime? customTo;

  @override
  AsyncValue<UsageStats> build() {
    return const AsyncValue.loading();
  }

  /// Reload stats. Pass [preset] for a named range, or both [from] and [to]
  /// for a custom range. Call with no arguments to reload the currently
  /// active range (defaulting to the last-7-days preset on first load).
  /// Only shows a spinner on the initial load; subsequent refreshes keep the
  /// previous data visible.
  Future<void> refresh({String? preset, DateTime? from, DateTime? to}) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    if (preset != null) {
      range = preset;
      customFrom = null;
      customTo = null;
    } else if (from != null && to != null) {
      range = 'custom';
      customFrom = from;
      customTo = to;
    }
    // else: no args — keep the current range (last_7_days by default).

    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    final service = StatsService(ref.read(apiClientProvider));
    try {
      // Rolling windows use the daemon's custom dates while retaining their
      // own UI selection and recalculating on each refresh (including midnight).
      DateTime? queryFrom = customFrom;
      DateTime? queryTo = customTo;
      final rollingDays = switch (range) {
        'last_30_days' => 30,
        'last_365_days' => 365,
        _ => null,
      };
      if (rollingDays != null) {
        final now = DateTime.now().toUtc();
        queryTo = DateTime.utc(now.year, now.month, now.day);
        queryFrom = queryTo.subtract(Duration(days: rollingDays - 1));
      }
      final stats = await service.fetch(
        range: rollingDays == null ? range : 'custom',
        from: queryFrom,
        to: queryTo,
      );
      state = AsyncValue.data(stats);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

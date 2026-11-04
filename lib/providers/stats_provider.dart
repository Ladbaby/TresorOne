import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/usage_stats.dart';
import '../services/stats_service.dart';
import '../utils/stats_bucket.dart';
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
  ///
  /// [chartWidth] is the width the Token Usage plot has to draw in. It decides
  /// how finely the series is bucketed, because only the client knows it: a
  /// week of hourly bars is a wall of hairlines on a phone and a year of daily
  /// ones is worse on a desktop. Omit it and the daemon's per-preset default is
  /// used, which is what the first frame does before layout has measured
  /// anything.
  Future<void> refresh({
    String? preset,
    DateTime? from,
    DateTime? to,
    double? chartWidth,
  }) async {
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
        bucket: chartWidth == null
            ? null
            : bucketForRange(
                days: _rangeDays(from: queryFrom, to: queryTo),
                width: chartWidth,
              ).wire,
      );
      state = AsyncValue.data(stats);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Length of the resolved query window, in days.
  ///
  /// The preset names alone are not enough: the rolling windows are turned into
  /// explicit dates before they are sent, and a custom range has no preset at
  /// all. Falling back to the preset's own length keeps the bucket choice sane
  /// on the first frame, before any data has arrived.
  int _rangeDays({DateTime? from, DateTime? to}) {
    if (from != null && to != null) {
      final days = to.difference(from).inDays + 1;
      if (days > 0) return days;
    }
    return _presetDays;
  }

  /// Length of the currently selected range in days.
  ///
  /// Lets callers that need to reason about the window — the chart, which
  /// buckets by it — do so without waiting for a response to arrive.
  int get windowDays {
    if (customFrom != null && customTo != null) {
      final days = customTo!.difference(customFrom!).inDays + 1;
      if (days > 0) return days;
    }
    return _presetDays;
  }

  int get _presetDays => switch (range) {
    'today' || 'yesterday' => 1,
    'last_7_days' => 8,
    'last_14_days' => 15,
    'last_4_weeks' => 29,
    'this_month' || 'last_month' => 31,
    'last_30_days' => 30,
    'last_365_days' => 365,
    _ => 8,
  };
}

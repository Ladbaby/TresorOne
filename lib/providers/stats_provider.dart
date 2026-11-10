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

  /// Width the Token Usage plot last reported, in logical pixels.
  ///
  /// Remembered rather than passed per call: the granularity depends on how
  /// many bars fit the card, and *every* refresh has to ask for the same one.
  /// When this was a per-call argument, only the layout path sent it — the 60s
  /// auto-refresh, the app-bar button and a reconnect all called `refresh()`
  /// bare, so the daemon fell back to its per-preset default (hour for "today",
  /// day for everything else) and the bars silently changed granularity between
  /// refreshes of the same range.
  double? _chartWidth;

  /// Granularity the series was last fetched (or is being fetched) at.
  ///
  /// Kept so a width that resolves to the granularity already requested does
  /// not trigger another round trip while a window is being dragged. Recorded
  /// before the request goes out, so a width report arriving mid-flight does
  /// not queue a duplicate fetch of the same buckets.
  StatsBucket? _requestedBucket;

  /// Width assumed before the chart has been measured. [bucketForRange] returns
  /// `day` for a week at this width, which is the same answer the daemon's own
  /// default gives — so the first frame matches the refinement that follows
  /// instead of visibly re-bucketing.
  static const double _unmeasuredChartWidth = 600;

  /// The granularity [width] would be bucketed at for the active range.
  StatsBucket bucketForWidth([double? width]) => bucketForRange(
    days: windowDays,
    width: width ?? _chartWidth ?? _unmeasuredChartWidth,
  );

  /// The Token Usage plot reported the width it has to fill.
  ///
  /// Stores the width and re-fetches only when it changes the answer to "how
  /// many bars fit?" — dragging a window edge would otherwise re-request the
  /// same buckets dozens of times.
  Future<void> setChartWidth(double width) async {
    if (_chartWidth != null && (width - _chartWidth!).abs() < 1.0) return;
    _chartWidth = width;
    if (_requestedBucket == bucketForWidth()) return;
    await refresh();
  }

  /// Reload stats. Pass [preset] for a named range, or both [from] and [to]
  /// for a custom range. Call with no arguments to reload the currently
  /// active range (defaulting to the last-7-days preset on first load).
  /// Only shows a spinner on the initial load; subsequent refreshes keep the
  /// previous data visible.
  ///
  /// The series granularity always comes from [bucketForWidth] — the daemon's
  /// per-preset default is never used, so a refresh is never a chance for the
  /// chart to change its bucketing on its own.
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

    // A new range means a different window, so the granularity the last fetch
    // used no longer describes what is about to be on screen.
    if (preset != null || (from != null && to != null)) _requestedBucket = null;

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
      // Always ask for a granularity. Leaving `bucket` off would hand the
      // decision back to the daemon, whose per-preset default is a different
      // answer from the one the chart needs — which is exactly how the same
      // range came back hourly on one refresh and daily on the next.
      final bucket = bucketForWidth();
      _requestedBucket = bucket;
      final stats = await service.fetch(
        range: rollingDays == null ? range : 'custom',
        from: queryFrom,
        to: queryTo,
        bucket: bucket.wire,
      );
      state = AsyncValue.data(stats);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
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

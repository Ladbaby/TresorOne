/// Chooses how finely to bucket the Token Usage chart.
///
/// The daemon can group the series by hour, day, week or month, but only the
/// client knows how wide the chart is — and a bar chart is unreadable at either
/// extreme: a week at hourly resolution is 192 hairlines, a year at daily
/// resolution is 365 slivers. So the client picks the finest granularity whose
/// bars still clear [_minBarWidth].
library;

import 'dart:math' as math;

/// The granularities the daemon can group by, finest first.
enum StatsBucket {
  hour('hour', 1 / 24),
  day('day', 1),
  week('week', 7),
  month('month', 30);

  const StatsBucket(this.wire, this.days);

  /// The value sent as `bucket` on `GET /api/stats`.
  final String wire;

  /// Approximate length of one bucket in days, used to estimate the bar count.
  final double days;
}

/// Narrowest a bar may be before the chart stops reading as a timeline.
///
/// Chosen from what actually renders: at 5px a bar is still distinguishable
/// from its 2px half-gaps, so a week of hourly buckets stays legible on a wide
/// card. Raising this pushes the chart towards a handful of fat bars with half
/// the card empty, which is the very thing the bucket choice exists to avoid.
const double _minBarWidth = 5.0;

/// The widest a bar is allowed to get. Past this the plot stops growing and
/// leaves the rest of the card empty, because a row of four fat blocks says
/// less than a row of twelve slim ones. A short range is expected to have spare
/// room to its right; the alternative is bars that read as tiles.
const double _preferredBarWidth = 48.0;

/// Picks the granularity for a [days]-long range on a chart [width] wide.
///
/// Returns the finest bucket whose bars still clear [_minBarWidth], falling back
/// to the coarsest available when even that is too dense (a year of months is
/// twelve bars, which always fits).
StatsBucket bucketForRange({required int days, required double width}) {
  // Guard against a zero-width first layout: never divide by nothing.
  final usable = width >= _minBarWidth ? width : 0.0;
  for (final bucket in StatsBucket.values) {
    final count = (days / bucket.days).ceil();
    if (count <= 1 || usable / count >= _minBarWidth) return bucket;
  }
  return StatsBucket.month;
}

/// How many bars [bucket] would produce for a [days]-long range.
int barCountForRange({required int days, required StatsBucket bucket}) =>
    days <= 0 ? 1 : math.max(1, (days / bucket.days).ceil());

/// The width the plot should occupy for [count] bars: never wider than
/// [_preferredBarWidth] a bar, so a sparse range does not stretch a handful of
/// blocks across the whole card.
double plotWidthForBars(int count) =>
    count <= 0 ? 0.0 : count * _preferredBarWidth;

/// The narrowest plot that still shows every bar at [_minBarWidth], used by
/// tests and callers that need to reason about the floor without re-deriving it.
double minPlotWidthForBars(int count) => math.max(0, count) * _minBarWidth;

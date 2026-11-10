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

/// The widest a bar is allowed to get. Past this the surplus becomes spacing
/// between columns rather than a fatter block, because a row of four fat tiles
/// says less than a row of twelve slim ones — the chart still spans the card,
/// but the bars keep their proportion.
const double _preferredBarWidth = 48.0;

/// The finest granularity a [days]-long range is allowed to use, whatever the
/// chart's width.
///
/// Width alone is the wrong signal: a wide desktop card happily fits 192 hourly
/// bars, so "7D" used to come back hourly on a large window and daily on a small
/// one. The range is what decides how much resolution any reader wants — a week
/// is a week of days, a year is a year of months — and the width may only
/// *coarsen* that answer when the bars would otherwise be unreadable.
StatsBucket naturalBucketForDays(int days) {
  if (days <= 1) return StatsBucket.hour;
  // Up to a quarter: daily bars still carry a meaningful shape, and even a
  // 120-day custom range fits them at the 5px floor on a normal card.
  if (days <= 120) return StatsBucket.day;
  // Anything longer reads as a calendar of months: 365 daily bars is a wall of
  // slivers at any width, and 12 month columns are what the eye expects.
  return StatsBucket.month;
}

/// Picks the granularity for a [days]-long range on a chart [width] wide.
///
/// Starts from [naturalBucketForDays] and walks coarser only as far as it must:
/// the finest bucket at or below that ceiling whose bars still clear
/// [_minBarWidth]. Falling back to [StatsBucket.month] when even that is too
/// dense is safe, because twelve months always fit.
StatsBucket bucketForRange({required int days, required double width}) {
  // A single day is always hourly, even on a phone. Coarsening it to a day
  // would leave exactly one bar, which says less than 24 skinny ones — the
  // floor exists to keep bars distinguishable, not to erase the whole series.
  if (days <= 1) return StatsBucket.hour;

  // Guard against a zero-width first layout: never divide by nothing.
  final usable = width >= _minBarWidth ? width : 0.0;
  final finest = naturalBucketForDays(days);
  for (final bucket in StatsBucket.values) {
    if (bucket.index < finest.index) continue;
    final count = (days / bucket.days).ceil();
    if (count <= 1 || usable / count >= _minBarWidth) return bucket;
  }
  return StatsBucket.month;
}

/// How many bars [bucket] would produce for a [days]-long range.
int barCountForRange({required int days, required StatsBucket bucket}) =>
    days <= 0 ? 1 : math.max(1, (days / bucket.days).ceil());

/// The natural width for [count] bars: never more than [_preferredBarWidth]
/// each. Only used as the fallback when the chart has no bounded width to
/// measure, since the real plot always fills its parent.
double plotWidthForBars(int count) =>
    count <= 0 ? 0.0 : count * _preferredBarWidth;

/// The narrowest plot that still shows every bar at [_minBarWidth], used by
/// tests and callers that need to reason about the floor without re-deriving it.
double minPlotWidthForBars(int count) => math.max(0, count) * _minBarWidth;

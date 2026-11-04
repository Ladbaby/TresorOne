import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/usage_stats.dart';
import '../utils/stats_bucket.dart';

/// Displays token usage as either a bucket bar chart or a daily heatmap.
class TokenUsageChart extends StatefulWidget {
  final List<TimeSeriesPoint> series;
  final String? bucketSize;
  final StatsRangeInfo range;
  final bool heatmap;

  /// Called with the width available to the plot, so the caller can pick a
  /// granularity that keeps the bars readable. The chart cannot choose it
  /// itself — the bucketing is fixed in the data it is handed.
  final ValueChanged<double>? onPlotWidth;

  const TokenUsageChart({
    super.key,
    required this.series,
    required this.bucketSize,
    required this.range,
    required this.heatmap,
    this.onPlotWidth,
  });

  /// Identifies what is on screen, so a repaint only replays the growth when
  /// the reader would expect it to.
  ///
  /// [UsageStats] has no value equality, so keying off the list identity would
  /// restart the animation on every background poll — the same trap the flow
  /// graph guards against.
  ///
  /// [heatmap] is part of the signature even though the heatmap never animates:
  /// switching back to the bars is a fresh presentation of the data, and without
  /// this the same widget state would hand over a controller that had long
  /// since settled, so the bars would appear at full height with no growth.
  String get signature => [
    heatmap ? 'heatmap' : 'bars',
    bucketSize ?? '',
    for (final point in series)
      '${point.bucket}:${point.inputTokens}:${point.outputTokens}',
  ].join('|');

  @override
  State<TokenUsageChart> createState() => _TokenUsageChartState();
}

class _TokenUsageChartState extends State<TokenUsageChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  /// 0 → 1, one shared progress for every bar.
  ///
  /// All bars grow together rather than in a staggered wave: the chart is read
  /// as one distribution, and a left-to-right ripple would make the first bars
  /// look like they carried more traffic for the length of the animation.
  late final Animation<double> _grow = CurvedAnimation(
    parent: _controller,
    // Decelerating, like the flow graph: fast off the baseline, settling into
    // place. A linear rise reads as mechanical.
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant TokenUsageChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.signature != oldWidget.signature) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.heatmap
      ? _buildHeatmap(context)
      : AnimatedBuilder(
          animation: _grow,
          builder: (context, _) => _buildBars(context, _grow.value),
        );

  // The builders below were written against the widget's own fields; forward
  // them rather than threading `widget.` through every call site.
  List<TimeSeriesPoint> get series => widget.series;
  String? get bucketSize => widget.bucketSize;
  StatsRangeInfo get range => widget.range;
  ValueChanged<double>? get onPlotWidth => widget.onPlotWidth;

  /// Height of the plot. Short on purpose: the shape of the series is what the
  /// chart is for, so it reads as a trend at a glance rather than as something
  /// to take exact values off.
  static const _plotHeight = 200.0;

  /// Gap between bars, and the same gap between their labels, so every label
  /// stays under the bar it names.
  static const _barGap = 3.0;

  /// Width of the value axis, and the gap between it and the plot.
  static const _axisWidth = 40.0;
  static const _axisGap = 6.0;

  /// Half the height of a tick label. The axis box is taller than the plot by
  /// this much at each end, which lets the top and bottom labels straddle the
  /// peak and the baseline instead of hanging below them — so every tick sits on
  /// the same line as the value it names.
  static const _tickGutter = 7.0;

  /// Most intervals the axis may be divided into. Five or six reads as a scale;
  /// more turns the plot into ruled paper and crowds the labels at this height,
  /// which is why the step search walks up until it is under this.
  static const _maxIntervals = 5;

  Widget _buildBars(BuildContext context, double grow) {
    if (series.isEmpty) return _empty(context, 'No token usage in this range.');
    final theme = Theme.of(context);
    // The axis is built from round steps rather than from the peak, so the tick
    // labels are values a reader can read off, and the tallest bar is not
    // necessarily flush against the top gridline.
    final axis = _axisFor(
      series.fold<int>(0, (value, point) => math.max(value, point.totalTokens)),
    );
    final count = series.length;

    // Label only as many buckets as fit: every one up to a week, then every
    // sixth across a month, then every fifth beyond. The last is shown as well
    // whenever it is not crowded against the one before, so the end of the
    // range is legible — a lone "1/8" floating far from the right edge makes a
    // 30-day chart look truncated.
    final every = count <= 8
        ? 1
        : (count <= 31 ? (count / 6).ceil() : (count / 5).ceil());
    bool showsLabel(int i) =>
        i % every == 0 || (i == count - 1 && (count - 1) % every >= every / 2);

    return LayoutBuilder(
      builder: (context, constraints) {
        final total = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : plotWidthForBars(count) + _axisWidth + _axisGap;
        // The value axis is drawn out of the same budget as the bars, so report
        // what is left for them: that is what decides how many bars fit.
        final available = math.max(0.0, total - _axisWidth - _axisGap);
        if (available > 0) onPlotWidth?.call(available);
        // Never stretch the plot past a comfortable bar width: a sparse range
        // would otherwise draw a handful of enormous blocks across the card,
        // which reads as a diagram of nothing. The bars keep their natural width
        // and the plot sits at the start of the space instead.
        final plotWidth = math.min(available, plotWidthForBars(count));

        return Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: plotWidth + _axisWidth + _axisGap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: _axisWidth,
                          height: _plotHeight + _tickGutter * 2,
                          child: _valueAxis(theme, axis.ticks),
                        ),
                        const SizedBox(width: _axisGap),
                        Expanded(
                          child: _plotArea(
                            context,
                            theme,
                            axis,
                            grow,
                            axis.ticks,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Padding(
                      // The date ticks line up with the bars, which start after
                      // the axis, so they have to be inset by the same amount.
                      padding: const EdgeInsets.only(
                        left: _axisWidth + _axisGap,
                      ),
                      child: Row(
                        children: [
                          for (var i = 0; i < count; i++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: _barGap / 2,
                                ),
                                child: Text(
                                  showsLabel(i) ? _axisLabel(series[i]) : '',
                                  maxLines: 1,
                                  softWrap: false,
                                  // Allowed to spill rather than ellipsised: a
                                  // tick that ends in "…" cannot be read, and
                                  // neighbours are far enough apart by
                                  // construction for this to stay tidy.
                                  overflow: TextOverflow.visible,
                                  textAlign: i == count - 1
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                    letterSpacing: 0,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Outside the sized box: the legend describes the whole chart, so
              // it should not be squeezed into the width the bars left over.
              _seriesLegend(theme),
            ],
          ),
        );
      },
    );
  }

  /// The axis labels, one per gridline. The box is taller than the plot by a
  /// gutter at each end so the top and bottom labels straddle their gridlines
  /// instead of hanging off them, which is what keeps every number level with
  /// the line it describes.
  Widget _valueAxis(ThemeData theme, List<_AxisTick> ticks) {
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final tick in ticks)
          Positioned(
            top: _plotHeight * (1 - tick.fraction),
            left: 0,
            right: 0,
            height: _tickGutter * 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                tick.label,
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ),
          ),
      ],
    );
  }

  /// The gridlines and the bars. Both live in one `Stack` so a gridline can pass
  /// behind a bar rather than cutting across it.
  Widget _plotArea(
    BuildContext context,
    ThemeData theme,
    _Axis axis,
    double grow,
    List<_AxisTick> ticks,
  ) {
    final grid = theme.dividerColor.withValues(alpha: 0.35);
    return SizedBox(
      height: _plotHeight + _tickGutter * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final tick in ticks)
            Positioned(
              left: 0,
              right: 0,
              top: _tickGutter + _plotHeight * (1 - tick.fraction),
              child: Container(
                height: 1,
                // The baseline carries more weight than the gridlines above it.
                color: tick.fraction == 0
                    ? theme.dividerColor.withValues(alpha: 0.5)
                    : grid,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: _tickGutter,
            height: _plotHeight,
            child: Row(
              // Stretch, not end-align: every bar then owns the full height, so
              // hovering an empty bucket still explains it.
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final point in series)
                  Expanded(child: _bar(context, point, axis, grow)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What the two shades mean. Without this the bars are two tones of the same
  /// colour with nothing on screen to say which is which.
  Widget _seriesLegend(ThemeData theme) {
    final accent = theme.colorScheme.primary;
    Widget entry(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            letterSpacing: 0,
          ),
        ),
      ],
    );

    // A Wrap, not a Row: the plot is capped at 48px a bar, so a one-bar chart
    // leaves far less width than the two labels need. Wrapping lets the legend
    // sit on its own line rather than overflow the card.
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        // Faded first: it is the base the bars are built up from.
        entry(accent.withValues(alpha: 0.38), 'Input tokens'),
        entry(accent, 'Output tokens'),
      ],
    );
  }

  /// One bucket: output stacked on input, both in the accent so the bar reads
  /// as a single quantity with a visible split.
  Widget _bar(
    BuildContext context,
    TimeSeriesPoint point,
    _Axis axis,
    double grow,
  ) {
    final accent = Theme.of(context).colorScheme.primary;

    // Split the bar's height by share, not by plotting each segment and letting
    // them stack. Giving every segment its own 1.5pt floor to keep it visible
    // used to add up to more than the plot whenever one part was tiny — a bucket
    // of 69.1M in and 0.1M out drew 1.0pt of output and 1.5pt of input, which
    // overflowed the column by more than a point. Normalising first keeps the
    // total exactly [_plotHeight].
    final total = point.inputTokens + point.outputTokens;
    double heightOf(int tokens) =>
        tokens <= 0 || total <= 0 ? 0.0 : _plotHeight * tokens / total;
    final outputHeight = heightOf(point.outputTokens);
    final inputHeight = heightOf(point.inputTokens);

    // The bar as a whole is scaled to the axis' top, so its height can be read
    // off the gridlines instead of only against the tallest bar.
    //
    // The growth is applied to this one figure, not to the two segments: both
    // are laid out as fractions of the bar's final height, so scaling the bar
    // moves the whole stack up from the baseline with the input/output split
    // held intact. Growing the segments separately would let the split drift
    // during the animation, which reads as the data changing rather than
    // arriving.
    final barHeight = axis.max <= 0
        ? 0.0
        : math.max(1.5, _plotHeight * total / axis.max) * grow;
    final scale = total <= 0 ? 0.0 : barHeight / _plotHeight;

    return Tooltip(
      message: _barTooltip(point),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _barGap / 2),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ClipRRect(
            // Only the top is rounded: the bars stand on the baseline.
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The answer sits on top of the prompt. Output is the full
                // accent and the prompt a wash of it, so the part the reader is
                // usually after is the one that carries.
                if (outputHeight * scale > 0)
                  Container(height: outputHeight * scale, color: accent),
                if (inputHeight * scale > 0)
                  Container(
                    height: inputHeight * scale,
                    color: accent.withValues(alpha: 0.38),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _barTooltip(TimeSeriesPoint point) {
    // Split the total instead of only repeating it: the stacked bar shows input
    // and output as separate heights, and the tooltip is the only place those
    // two figures can be read as numbers.
    final breakdown =
        'Total ${_compact(point.totalTokens)} · '
        'In ${_compact(point.inputTokens)} · '
        'Out ${_compact(point.outputTokens)}';
    return point.requestCount > 0
        ? '${_bucketLabel(point.bucket)}\n$breakdown · ${point.requestCount} '
              '${point.requestCount == 1 ? 'request' : 'requests'}'
        : '${_bucketLabel(point.bucket)}\n$breakdown';
  }

  /// The tick under a bar. Short by design: an hour bucket needs only its hour
  /// and a day only its date, because the axis is read as a sequence rather
  /// than as a table of values.
  String _axisLabel(TimeSeriesPoint point) {
    final parsed = DateTime.tryParse(point.bucket);
    if (parsed == null) return point.bucket;
    if (bucketSize == 'hour' || point.bucket.contains('T')) {
      final local = parsed.toLocal();
      return '${local.hour.toString().padLeft(2, '0')}:00';
    }
    return '${parsed.month}/${parsed.day}';
  }

  Widget _buildHeatmap(BuildContext context) {
    final from = DateTime.tryParse(range.from);
    final to = DateTime.tryParse(range.to);
    if (from == null || to == null) {
      return _empty(context, 'Date range is unavailable.');
    }
    // DateTime.parse preserves the encoded wall date; UTC values are not
    // converted to the device timezone when extracting calendar days.
    DateTime dateOnly(DateTime value) =>
        DateTime.utc(value.year, value.month, value.day);
    final first = dateOnly(from);
    // Tresor returns an inclusive end-of-day bound, not an exclusive date.
    final exclusiveEnd = dateOnly(to).add(const Duration(days: 1));
    if (!exclusiveEnd.isAfter(first)) {
      return _empty(context, 'No days in this range.');
    }
    final days = exclusiveEnd.difference(first).inDays;
    final start = first.subtract(Duration(days: first.weekday - 1));
    final columns = ((first.difference(start).inDays + days + 6) ~/ 7);
    final totals = <String, int>{};
    for (final point in series) {
      final parsed = DateTime.tryParse(point.bucket);
      if (parsed == null) continue;
      // Hour buckets are UTC instants, so their calendar day has to be taken
      // after converting to local time — otherwise a late-evening request in a
      // negative-offset zone is filed under the previous day's cell, and a UTC
      // day bucket (already a plain date) is unaffected because `toLocal` on a
      // date-only value parses as local midnight.
      final day = dateOnly(parsed.isUtc ? parsed.toLocal() : parsed);
      final key = _dayKey(day);
      totals.update(
        key,
        (value) => value + point.totalTokens,
        ifAbsent: () => point.totalTokens,
      );
    }
    final maxTokens = totals.values.fold<int>(0, math.max);
    final theme = Theme.of(context);
    final cellSize = 22.0;
    final contentWidth = 38 + columns * (cellSize + 5.0);
    final shades = [
      theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      theme.colorScheme.primary.withValues(alpha: 0.22),
      theme.colorScheme.primary.withValues(alpha: 0.45),
      theme.colorScheme.primary.withValues(alpha: 0.70),
      theme.colorScheme.primary,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: contentWidth,
            child: Column(
              children: [
                for (var weekday = 1; weekday <= 7; weekday++)
                  SizedBox(
                    height: cellSize + 5,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 38,
                          child: Text(
                            const [
                              'Mon',
                              'Tue',
                              'Wed',
                              'Thu',
                              'Fri',
                              'Sat',
                              'Sun',
                            ][weekday - 1],
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                        for (var column = 0; column < columns; column++)
                          _heatCell(
                            context,
                            start.add(Duration(days: column * 7 + weekday - 1)),
                            first,
                            exclusiveEnd,
                            totals,
                            maxTokens,
                            cellSize,
                            shades,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Low', style: theme.textTheme.labelSmall),
            const SizedBox(width: 6),
            for (final color in shades)
              Container(
                width: 13,
                height: 13,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const SizedBox(width: 3),
            Text('High', style: theme.textTheme.labelSmall),
          ],
        ),
      ],
    );
  }

  Widget _heatCell(
    BuildContext context,
    DateTime day,
    DateTime first,
    DateTime exclusiveEnd,
    Map<String, int> totals,
    int maxTokens,
    double size,
    List<Color> shades,
  ) {
    final valid = !day.isBefore(first) && day.isBefore(exclusiveEnd);
    final count = valid ? (totals[_dayKey(day)] ?? 0) : 0;
    final level = maxTokens == 0 || count == 0
        ? 0
        : math.min(4, (count / maxTokens * 4).ceil());
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Tooltip(
        message: valid
            ? '${_formatDate(day)}\n$count tokens'
            : 'Outside selected range',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: valid ? shades[level] : shades[0].withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: Theme.of(context).dividerColor.withValues(alpha: 0.25),
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, String message) => SizedBox(
    height: 200,
    child: Center(
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String _bucketLabel(String bucket) {
    final parsed = DateTime.tryParse(bucket);
    if (parsed == null) return bucket;
    if (bucketSize == 'hour' || bucket.contains('T')) {
      // Hour buckets arrive as UTC ("...T15:00:00Z") but the axis is a clock the
      // user reads, so convert to local time the same way the log viewer does.
      // Printing the raw UTC hour would show the wrong time — and for a "Today"
      // range in a negative-offset zone the bar would sit under the wrong date.
      final local = parsed.toLocal();
      return '${local.month}/${local.day} '
          '${local.hour.toString().padLeft(2, '0')}:00';
    }
    return '${parsed.month}/${parsed.day}';
  }

  /// Builds an axis for [peak], stepping in round numbers (1, 2 or 5 × 10ⁿ).
  ///
  /// A fixed half-and-full axis always drew exactly two gridlines, which is
  /// almost no resolution: the reader could tell a bar sat "between 35M and
  /// 70M" and nothing more. Picking the step from the magnitude instead keeps
  /// the gridline count in a readable band at every scale — a few hundred
  /// tokens and a few hundred million both get four or five intervals, with
  /// labels that are easy to read off.
  static _Axis _axisFor(int peak) {
    if (peak <= 0) {
      return const _Axis(max: 0, ticks: [_AxisTick(fraction: 0, label: '0')]);
    }
    // Smallest round step that does not produce more than [_maxIntervals]
    // intervals. Walking up from the smallest candidate is what stops the
    // axis collapsing to two lines: a step that is merely "big enough" can
    // still be far too coarse for the peak above it.
    var magnitude = 1;
    var step = peak;
    var found = false;
    while (!found) {
      for (final multiple in const [1, 2, 5]) {
        final candidate = magnitude * multiple;
        if ((peak / candidate).ceil() <= _maxIntervals) {
          step = candidate;
          found = true;
          break;
        }
      }
      magnitude *= 10;
    }

    // Round the top up to a whole number of steps, so every label is a
    // multiple of the step rather than an arbitrary fraction of the peak.
    final intervals = math.max(1, (peak / step).ceil());
    return _Axis(
      max: intervals * step,
      ticks: [
        for (var line = 0; line <= intervals; line++)
          _AxisTick(fraction: line / intervals, label: _compact(line * step)),
      ],
    );
  }

  /// Shortens a token count for a label.
  ///
  /// One decimal is only worth its width when it discriminates: an axis tick of
  /// "70M" is cleaner than "70.0M", but "1.5M" must keep its digit or it would
  /// read as a different number. Any unit that would round to 1000 of itself is
  /// promoted to the next one, so a billion never renders as "1000M".
  static String _compact(int value) {
    if (value >= 1000000000) return _shorten(value / 1000000000, 'B');
    if (value >= 1000000) return _shorten(value / 1000000, 'M');
    if (value >= 1000) return _shorten(value / 1000, 'K');
    return '$value';
  }

  static String _shorten(double scaled, String suffix) {
    final text = scaled >= 100
        ? scaled.round().toString()
        : scaled.toStringAsFixed(1);
    return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}'
        '$suffix';
  }
}

/// One labelled gridline.
class _AxisTick {
  /// Position up the plot: 0 at the baseline, 1 at the top.
  final double fraction;
  final String label;

  const _AxisTick({required this.fraction, required this.label});
}

/// The value axis: its top value and every gridline along it.
class _Axis {
  final int max;
  final List<_AxisTick> ticks;

  const _Axis({required this.max, required this.ticks});
}

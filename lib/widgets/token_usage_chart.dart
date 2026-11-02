import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/usage_stats.dart';

/// Displays token usage as either a bucket bar chart or a daily heatmap.
class TokenUsageChart extends StatelessWidget {
  final List<TimeSeriesPoint> series;
  final String? bucketSize;
  final StatsRangeInfo range;
  final bool heatmap;

  const TokenUsageChart({
    super.key,
    required this.series,
    required this.bucketSize,
    required this.range,
    required this.heatmap,
  });

  @override
  Widget build(BuildContext context) =>
      heatmap ? _buildHeatmap(context) : _buildBars(context);

  Widget _buildBars(BuildContext context) {
    if (series.isEmpty) return _empty(context, 'No token usage in this range.');
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, 280.0);
        final maxTokens = series.fold<int>(
          0,
          (v, p) => math.max(v, p.totalTokens),
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                for (final point in series) _bar(context, point, maxTokens),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _bar(BuildContext context, TimeSeriesPoint point, int maxTokens) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Tooltip(
        message: '${_bucketLabel(point.bucket)}\n${point.totalTokens} tokens',
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(
                _bucketLabel(point.bucket),
                style: theme.textTheme.labelSmall,
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 16,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: maxTokens == 0
                          ? 0
                          : point.totalTokens / maxTokens,
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 60,
              child: Text(
                _compact(point.totalTokens),
                textAlign: TextAlign.right,
                style: theme.textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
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

  static String _compact(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    return '$value';
  }
}

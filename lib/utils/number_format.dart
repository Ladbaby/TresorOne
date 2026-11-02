/// Compact number formatting helpers for the Dashboard (token stats) screen.
///
/// Mirrors the reference UI's "2.32M" / "650.5K" / "96.5%" style without
/// pulling in `intl`'s locale machinery.
library;

/// Format a token count compactly: `978`, `650.5K`, `2.32M`, `1.04B`.
///
/// - Below 1,000 → plain integer.
/// - K / M / B → one decimal (trailing ".0" dropped for whole values).
String formatCompactTokenCount(num value) {
  final v = value.toDouble();
  var abs = v.abs();
  if (abs < 1000) return v.round().toString();

  const suffixes = ['K', 'M', 'B', 'T'];
  int i = -1;
  double scaled = v;
  while (abs >= 1000 && i < suffixes.length - 1) {
    scaled /= 1000;
    abs /= 1000;
    i++;
  }
  final text = scaled.truncateToDouble() == scaled
      ? scaled.toStringAsFixed(0)
      : scaled.toStringAsFixed(1);
  return '$text${suffixes[i]}';
}

/// Format a fraction in [0.0, 1.0] as a one-decimal percentage, or "N/A"
/// when [rate] is null.
String formatPercent(double? rate) {
  if (rate == null) return 'N/A';
  final pct = rate * 100;
  final text = pct.truncateToDouble() == pct
      ? pct.toStringAsFixed(0)
      : pct.toStringAsFixed(1);
  return '$text%';
}

/// Format a series bucket for the "over time" chart axis.
///
/// - Day bucket `"2026-08-14"` → `"08-14"`.
/// - Hour bucket `"2026-08-14T15:00:00Z"` → `"08-14 15:00"` in **local** time,
///   matching the log viewer; the daemon emits these keys in UTC.
String formatBucketLabel(String bucket, String? bucketSize) {
  if (bucketSize == 'hour' && bucket.contains('T')) {
    final parsed = DateTime.tryParse(bucket);
    if (parsed != null) {
      final local = parsed.toLocal();
      final date =
          '${local.month.toString().padLeft(2, '0')}-'
          '${local.day.toString().padLeft(2, '0')}';
      final time =
          '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
      return '$date $time';
    }
    // Unparseable and too-short buckets reach here; slicing them blind used to
    // throw a RangeError and take the whole chart down.
    if (bucket.length >= 16) {
      final date = bucket.substring(0, 10);
      final time = bucket.substring(11, 16);
      return '${date.substring(5, 10)} $time';
    }
    return bucket;
  }
  if (bucket.length >= 10) {
    return bucket.substring(5, 10);
  }
  return bucket;
}

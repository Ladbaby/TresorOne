import 'package:json_annotation/json_annotation.dart';

part 'usage_stats.g.dart';

/// Aggregated token-usage statistics returned by the Tresor daemon's
/// `GET /api/stats` endpoint (added in v0.9.0).
///
/// Mirrors the JSON envelope built in `internal/api/stats.go`. All arrays are
/// always present (empty, never null). `total.cache_hit_rate` is nullable —
/// `null` when the range has no cache data.
@JsonSerializable()
class UsageStats {
  @JsonKey(name: 'capture_payloads')
  final bool capturePayloads;

  /// Whether the token counts in this response include the cache-hit part of
  /// the prompt. Defaults to `true` (the daemon's default, and what an older
  /// daemon's totals already do), so a response that omits the field reads as
  /// cache-inclusive.
  @JsonKey(name: 'dashboard_include_cache_tokens')
  final bool includeCacheTokens;

  final StatsRangeInfo range;
  @JsonKey(name: 'bucket_size')
  final String? bucketSize;
  final StatsTotal total;
  final List<ModelStatsRow> models;
  final List<ProviderStatsRow> providers;
  final List<IpStatsRow> ips;
  final List<TimeSeriesPoint> series;

  const UsageStats({
    required this.capturePayloads,
    this.includeCacheTokens = true,
    required this.range,
    this.bucketSize,
    required this.total,
    this.models = const [],
    this.providers = const [],
    this.ips = const [],
    this.series = const [],
  });

  factory UsageStats.fromJson(Map<String, dynamic> json) =>
      _$UsageStatsFromJson(json);

  Map<String, dynamic> toJson() => _$UsageStatsToJson(this);

  /// Grand total of input+output tokens across every model row. Used as the
  /// denominator for per-model distribution percentages.
  int get grandTotalTokens => models.fold(0, (sum, m) => sum + m.totalTokens);
}

/// The resolved date range echoed back by the server.
@JsonSerializable()
class StatsRangeInfo {
  final String from;
  final String to;

  const StatsRangeInfo({required this.from, required this.to});

  factory StatsRangeInfo.fromJson(Map<String, dynamic> json) =>
      _$StatsRangeInfoFromJson(json);

  Map<String, dynamic> toJson() => _$StatsRangeInfoToJson(this);
}

/// Aggregate totals for the selected range.
@JsonSerializable()
class StatsTotal {
  @JsonKey(name: 'input_tokens')
  final int inputTokens;
  @JsonKey(name: 'output_tokens')
  final int outputTokens;
  final int requests;
  @JsonKey(name: 'cache_hit_rate')
  final double? cacheHitRate;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_request_count')
  final int? decodeRequestCount;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;

  const StatsTotal({
    required this.inputTokens,
    required this.outputTokens,
    required this.requests,
    this.cacheHitRate,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeRequestCount,
    this.decodeTokensPerSecond,
  });

  factory StatsTotal.fromJson(Map<String, dynamic> json) =>
      _$StatsTotalFromJson(json);

  Map<String, dynamic> toJson() => _$StatsTotalToJson(this);

  int get totalTokens => inputTokens + outputTokens;
}

/// One row of the per-(downstream, model) aggregate — the "Top Models by
/// Tokens / Cache Hit Rate" table. Ordered by total tokens descending.
@JsonSerializable()
class ModelStatsRow {
  @JsonKey(name: 'downstream_id')
  final String downstreamId;
  final String model;
  @JsonKey(name: 'input_tokens')
  final int inputTokens;
  @JsonKey(name: 'output_tokens')
  final int outputTokens;
  @JsonKey(name: 'cache_creation_tokens')
  final int cacheCreationTokens;
  @JsonKey(name: 'cache_read_tokens')
  final int cacheReadTokens;
  @JsonKey(name: 'request_count')
  final int requestCount;
  @JsonKey(name: 'cache_hit_count')
  final int cacheHitCount;
  @JsonKey(name: 'cache_hit_rate')
  final double? cacheHitRateValue;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_request_count')
  final int? decodeRequestCount;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;

  const ModelStatsRow({
    required this.downstreamId,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheCreationTokens = 0,
    this.cacheReadTokens = 0,
    this.requestCount = 0,
    this.cacheHitCount = 0,
    this.cacheHitRateValue,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeRequestCount,
    this.decodeTokensPerSecond,
  });

  factory ModelStatsRow.fromJson(Map<String, dynamic> json) =>
      _$ModelStatsRowFromJson(json);

  Map<String, dynamic> toJson() => _$ModelStatsRowToJson(this);

  int get totalTokens => inputTokens + outputTokens;

  /// Cache-hit rate as a fraction in [0.0, 1.0], or `null` when the row has no
  /// cache data.
  ///
  /// Taken from the server rather than derived here. The server folds the
  /// cache-hit part of the prompt into [inputTokens] when the Dashboard's
  /// cache-token setting is on, which makes the fraction unrecoverable from
  /// this row's own counts. The local formula stays as the fallback for older
  /// daemons that do not send the field; it mirrors the server's definition,
  /// where cache writes were processed rather than served from cache and so
  /// belong in the denominator.
  double? get cacheHitRate {
    if (cacheHitRateValue != null) return cacheHitRateValue;
    final denom = inputTokens + cacheReadTokens + cacheCreationTokens;
    if (denom <= 0) return null;
    return cacheReadTokens / denom;
  }
}

/// One row of the per-downstream rollup — the "Top Provider" card. Ordered by
/// total tokens descending.
@JsonSerializable()
class ProviderStatsRow {
  @JsonKey(name: 'downstream_id')
  final String downstreamId;
  final String name;

  /// The declared CDN icon slug, absent when the downstream was not installed
  /// from a provider recipe. Carried so the dashboard draws the same glyph as
  /// the provider's own page instead of inferring one from the name.
  final String? icon;
  @JsonKey(name: 'input_tokens')
  final int inputTokens;
  @JsonKey(name: 'output_tokens')
  final int outputTokens;
  @JsonKey(name: 'cache_creation_tokens')
  final int cacheCreationTokens;
  @JsonKey(name: 'cache_read_tokens')
  final int cacheReadTokens;
  @JsonKey(name: 'request_count')
  final int requestCount;
  @JsonKey(name: 'cache_hit_count')
  final int cacheHitCount;

  /// Server-computed cache-hit rate; see [ModelStatsRow.cacheHitRate].
  @JsonKey(name: 'cache_hit_rate')
  final double? cacheHitRateValue;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_request_count')
  final int? decodeRequestCount;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;

  const ProviderStatsRow({
    required this.downstreamId,
    required this.name,
    this.icon,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheCreationTokens = 0,
    this.cacheReadTokens = 0,
    this.requestCount = 0,
    this.cacheHitCount = 0,
    this.cacheHitRateValue,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeRequestCount,
    this.decodeTokensPerSecond,
  });

  factory ProviderStatsRow.fromJson(Map<String, dynamic> json) =>
      _$ProviderStatsRowFromJson(json);

  Map<String, dynamic> toJson() => _$ProviderStatsRowToJson(this);

  int get totalTokens => inputTokens + outputTokens;

  /// Cache-hit rate as a fraction in [0.0, 1.0], or `null` when the row has no
  /// cache data. Prefers the server's value; see [ModelStatsRow.cacheHitRate]
  /// for why it cannot always be derived locally.
  double? get cacheHitRate {
    if (cacheHitRateValue != null) return cacheHitRateValue;
    final denom = inputTokens + cacheReadTokens + cacheCreationTokens;
    if (denom <= 0) return null;
    return cacheReadTokens / denom;
  }
}

/// One row of the per-client-IP aggregate. Ordered by total tokens descending.
@JsonSerializable()
class IpStatsRow {
  @JsonKey(name: 'client_ip')
  final String clientIp;
  @JsonKey(name: 'input_tokens')
  final int inputTokens;
  @JsonKey(name: 'output_tokens')
  final int outputTokens;
  @JsonKey(name: 'cache_creation_tokens')
  final int cacheCreationTokens;
  @JsonKey(name: 'cache_read_tokens')
  final int cacheReadTokens;
  @JsonKey(name: 'request_count')
  final int requestCount;
  @JsonKey(name: 'cache_hit_count')
  final int cacheHitCount;

  /// Server-computed cache-hit rate; see [ModelStatsRow.cacheHitRate].
  @JsonKey(name: 'cache_hit_rate')
  final double? cacheHitRateValue;

  const IpStatsRow({
    required this.clientIp,
    required this.inputTokens,
    required this.outputTokens,
    this.cacheCreationTokens = 0,
    this.cacheReadTokens = 0,
    this.requestCount = 0,
    this.cacheHitCount = 0,
    this.cacheHitRateValue,
  });

  factory IpStatsRow.fromJson(Map<String, dynamic> json) =>
      _$IpStatsRowFromJson(json);

  Map<String, dynamic> toJson() => _$IpStatsRowToJson(this);

  int get totalTokens => inputTokens + outputTokens;

  /// Cache-hit rate as a fraction in [0.0, 1.0], or `null` when the row has no
  /// cache data. Prefers the server's value; see [ModelStatsRow.cacheHitRate]
  /// for why it cannot always be derived locally.
  double? get cacheHitRate {
    if (cacheHitRateValue != null) return cacheHitRateValue;
    final denom = inputTokens + cacheReadTokens + cacheCreationTokens;
    if (denom <= 0) return null;
    return cacheReadTokens / denom;
  }
}

/// One bucket in the "Token Usage Over Time" series. Ordered by bucket
/// ascending. [bucket] is a date ("YYYY-MM-DD") when bucket_size is "day", or
/// an ISO-8601 hour ("YYYY-MM-DDTHH:00:00Z") when bucket_size is "hour".
@JsonSerializable()
class TimeSeriesPoint {
  final String bucket;
  @JsonKey(name: 'input_tokens')
  final int inputTokens;
  @JsonKey(name: 'output_tokens')
  final int outputTokens;
  @JsonKey(name: 'request_count')
  final int requestCount;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_request_count')
  final int? decodeRequestCount;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;

  const TimeSeriesPoint({
    required this.bucket,
    required this.inputTokens,
    required this.outputTokens,
    this.requestCount = 0,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeRequestCount,
    this.decodeTokensPerSecond,
  });

  factory TimeSeriesPoint.fromJson(Map<String, dynamic> json) =>
      _$TimeSeriesPointFromJson(json);

  Map<String, dynamic> toJson() => _$TimeSeriesPointToJson(this);

  int get totalTokens => inputTokens + outputTokens;
}

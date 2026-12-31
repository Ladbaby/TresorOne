// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'usage_stats.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

UsageStats _$UsageStatsFromJson(Map<String, dynamic> json) => UsageStats(
  capturePayloads: json['capture_payloads'] as bool,
  includeCacheTokens: json['dashboard_include_cache_tokens'] as bool? ?? true,
  range: StatsRangeInfo.fromJson(json['range'] as Map<String, dynamic>),
  bucketSize: json['bucket_size'] as String?,
  total: StatsTotal.fromJson(json['total'] as Map<String, dynamic>),
  models:
      (json['models'] as List<dynamic>?)
          ?.map((e) => ModelStatsRow.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  providers:
      (json['providers'] as List<dynamic>?)
          ?.map((e) => ProviderStatsRow.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  ips:
      (json['ips'] as List<dynamic>?)
          ?.map((e) => IpStatsRow.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  series:
      (json['series'] as List<dynamic>?)
          ?.map((e) => TimeSeriesPoint.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$UsageStatsToJson(UsageStats instance) =>
    <String, dynamic>{
      'capture_payloads': instance.capturePayloads,
      'dashboard_include_cache_tokens': instance.includeCacheTokens,
      'range': instance.range,
      'bucket_size': instance.bucketSize,
      'total': instance.total,
      'models': instance.models,
      'providers': instance.providers,
      'ips': instance.ips,
      'series': instance.series,
    };

StatsRangeInfo _$StatsRangeInfoFromJson(Map<String, dynamic> json) =>
    StatsRangeInfo(from: json['from'] as String, to: json['to'] as String);

Map<String, dynamic> _$StatsRangeInfoToJson(StatsRangeInfo instance) =>
    <String, dynamic>{'from': instance.from, 'to': instance.to};

StatsTotal _$StatsTotalFromJson(Map<String, dynamic> json) => StatsTotal(
  inputTokens: (json['input_tokens'] as num).toInt(),
  outputTokens: (json['output_tokens'] as num).toInt(),
  requests: (json['requests'] as num).toInt(),
  cacheHitRate: (json['cache_hit_rate'] as num?)?.toDouble(),
  decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
  decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
  decodeRequestCount: (json['decode_request_count'] as num?)?.toInt(),
  decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)?.toDouble(),
);

Map<String, dynamic> _$StatsTotalToJson(StatsTotal instance) =>
    <String, dynamic>{
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'requests': instance.requests,
      'cache_hit_rate': instance.cacheHitRate,
      'decode_tokens': instance.decodeTokens,
      'decode_duration_ms': instance.decodeDurationMs,
      'decode_request_count': instance.decodeRequestCount,
      'decode_tokens_per_second': instance.decodeTokensPerSecond,
    };

ModelStatsRow _$ModelStatsRowFromJson(
  Map<String, dynamic> json,
) => ModelStatsRow(
  downstreamId: json['downstream_id'] as String,
  model: json['model'] as String,
  inputTokens: (json['input_tokens'] as num).toInt(),
  outputTokens: (json['output_tokens'] as num).toInt(),
  cacheCreationTokens: (json['cache_creation_tokens'] as num?)?.toInt() ?? 0,
  cacheReadTokens: (json['cache_read_tokens'] as num?)?.toInt() ?? 0,
  requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
  cacheHitCount: (json['cache_hit_count'] as num?)?.toInt() ?? 0,
  cacheHitRateValue: (json['cache_hit_rate'] as num?)?.toDouble(),
  decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
  decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
  decodeRequestCount: (json['decode_request_count'] as num?)?.toInt(),
  decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)?.toDouble(),
);

Map<String, dynamic> _$ModelStatsRowToJson(ModelStatsRow instance) =>
    <String, dynamic>{
      'downstream_id': instance.downstreamId,
      'model': instance.model,
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'cache_creation_tokens': instance.cacheCreationTokens,
      'cache_read_tokens': instance.cacheReadTokens,
      'request_count': instance.requestCount,
      'cache_hit_count': instance.cacheHitCount,
      'cache_hit_rate': instance.cacheHitRateValue,
      'decode_tokens': instance.decodeTokens,
      'decode_duration_ms': instance.decodeDurationMs,
      'decode_request_count': instance.decodeRequestCount,
      'decode_tokens_per_second': instance.decodeTokensPerSecond,
    };

ProviderStatsRow _$ProviderStatsRowFromJson(
  Map<String, dynamic> json,
) => ProviderStatsRow(
  downstreamId: json['downstream_id'] as String,
  name: json['name'] as String,
  icon: json['icon'] as String?,
  inputTokens: (json['input_tokens'] as num).toInt(),
  outputTokens: (json['output_tokens'] as num).toInt(),
  cacheCreationTokens: (json['cache_creation_tokens'] as num?)?.toInt() ?? 0,
  cacheReadTokens: (json['cache_read_tokens'] as num?)?.toInt() ?? 0,
  requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
  cacheHitCount: (json['cache_hit_count'] as num?)?.toInt() ?? 0,
  cacheHitRateValue: (json['cache_hit_rate'] as num?)?.toDouble(),
  decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
  decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
  decodeRequestCount: (json['decode_request_count'] as num?)?.toInt(),
  decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)?.toDouble(),
);

Map<String, dynamic> _$ProviderStatsRowToJson(ProviderStatsRow instance) =>
    <String, dynamic>{
      'downstream_id': instance.downstreamId,
      'name': instance.name,
      'icon': instance.icon,
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'cache_creation_tokens': instance.cacheCreationTokens,
      'cache_read_tokens': instance.cacheReadTokens,
      'request_count': instance.requestCount,
      'cache_hit_count': instance.cacheHitCount,
      'cache_hit_rate': instance.cacheHitRateValue,
      'decode_tokens': instance.decodeTokens,
      'decode_duration_ms': instance.decodeDurationMs,
      'decode_request_count': instance.decodeRequestCount,
      'decode_tokens_per_second': instance.decodeTokensPerSecond,
    };

IpStatsRow _$IpStatsRowFromJson(Map<String, dynamic> json) => IpStatsRow(
  clientIp: json['client_ip'] as String,
  inputTokens: (json['input_tokens'] as num).toInt(),
  outputTokens: (json['output_tokens'] as num).toInt(),
  cacheCreationTokens: (json['cache_creation_tokens'] as num?)?.toInt() ?? 0,
  cacheReadTokens: (json['cache_read_tokens'] as num?)?.toInt() ?? 0,
  requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
  cacheHitCount: (json['cache_hit_count'] as num?)?.toInt() ?? 0,
  cacheHitRateValue: (json['cache_hit_rate'] as num?)?.toDouble(),
);

Map<String, dynamic> _$IpStatsRowToJson(IpStatsRow instance) =>
    <String, dynamic>{
      'client_ip': instance.clientIp,
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'cache_creation_tokens': instance.cacheCreationTokens,
      'cache_read_tokens': instance.cacheReadTokens,
      'request_count': instance.requestCount,
      'cache_hit_count': instance.cacheHitCount,
      'cache_hit_rate': instance.cacheHitRateValue,
    };

TimeSeriesPoint _$TimeSeriesPointFromJson(Map<String, dynamic> json) =>
    TimeSeriesPoint(
      bucket: json['bucket'] as String,
      inputTokens: (json['input_tokens'] as num).toInt(),
      outputTokens: (json['output_tokens'] as num).toInt(),
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
      decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
      decodeRequestCount: (json['decode_request_count'] as num?)?.toInt(),
      decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)
          ?.toDouble(),
    );

Map<String, dynamic> _$TimeSeriesPointToJson(TimeSeriesPoint instance) =>
    <String, dynamic>{
      'bucket': instance.bucket,
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'request_count': instance.requestCount,
      'decode_tokens': instance.decodeTokens,
      'decode_duration_ms': instance.decodeDurationMs,
      'decode_request_count': instance.decodeRequestCount,
      'decode_tokens_per_second': instance.decodeTokensPerSecond,
    };

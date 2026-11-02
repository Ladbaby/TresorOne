// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'log_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LogEntry _$LogEntryFromJson(Map<String, dynamic> json) => LogEntry(
  id: _idFromJson(json['id']),
  timestamp: DateTime.parse(json['timestamp'] as String),
  method: json['method'] as String,
  path: json['path'] as String,
  model: json['model'] as String,
  resolvedModel: json['resolved_model'] as String?,
  downstreamId: json['downstream_id'] as String?,
  downstreamName: json['downstream_name'] as String?,
  aliasGroup: json['alias_group'] as String?,
  ruleIds:
      (json['rule_ids'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  status: _intFromJson(json['status']),
  duration: _durationFromJson(json['duration']),
  error: json['error'] as String?,
  level: json['level'] as String?,
  message: json['message'] as String?,
  usage: json['usage'] == null
      ? null
      : UsageBlock.fromJson(json['usage'] as Map<String, dynamic>),
  diagnostic: json['diagnostic'] as String?,
  usageScope: json['usage_scope'] as String?,
  decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
  decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
  decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)?.toDouble(),
  decodeUnavailableReason: json['decode_unavailable_reason'] as String?,
);

Map<String, dynamic> _$LogEntryToJson(LogEntry instance) => <String, dynamic>{
  'id': instance.id,
  'timestamp': instance.timestamp.toIso8601String(),
  'method': instance.method,
  'path': instance.path,
  'model': instance.model,
  'resolved_model': instance.resolvedModel,
  'downstream_id': instance.downstreamId,
  'downstream_name': instance.downstreamName,
  'alias_group': instance.aliasGroup,
  'rule_ids': instance.ruleIds,
  'status': instance.status,
  'duration': _durationToJson(instance.duration),
  'error': instance.error,
  if (instance.level case final value?) 'level': value,
  if (instance.message case final value?) 'message': value,
  if (instance.usage?.toJson() case final value?) 'usage': value,
  if (instance.diagnostic case final value?) 'diagnostic': value,
  if (instance.usageScope case final value?) 'usage_scope': value,
  'decode_tokens': instance.decodeTokens,
  'decode_duration_ms': instance.decodeDurationMs,
  'decode_tokens_per_second': instance.decodeTokensPerSecond,
  'decode_unavailable_reason': instance.decodeUnavailableReason,
};

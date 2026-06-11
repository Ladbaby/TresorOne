// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'log_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LogEntry _$LogEntryFromJson(Map<String, dynamic> json) => LogEntry(
  id: (json['id'] as num).toInt(),
  timestamp: DateTime.parse(json['timestamp'] as String),
  method: json['method'] as String,
  path: json['path'] as String,
  model: json['model'] as String,
  resolvedModel: json['resolvedModel'] as String?,
  downstreamId: json['downstreamId'] as String?,
  downstreamName: json['downstreamName'] as String?,
  aliasGroup: json['aliasGroup'] as String?,
  ruleIds:
      (json['ruleIds'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  status: (json['status'] as num).toInt(),
  duration: (json['duration'] as num).toDouble(),
  error: json['error'] as String?,
);

Map<String, dynamic> _$LogEntryToJson(LogEntry instance) => <String, dynamic>{
  'id': instance.id,
  'timestamp': instance.timestamp.toIso8601String(),
  'method': instance.method,
  'path': instance.path,
  'model': instance.model,
  'resolvedModel': instance.resolvedModel,
  'downstreamId': instance.downstreamId,
  'downstreamName': instance.downstreamName,
  'aliasGroup': instance.aliasGroup,
  'ruleIds': instance.ruleIds,
  'status': instance.status,
  'duration': instance.duration,
  'error': instance.error,
};

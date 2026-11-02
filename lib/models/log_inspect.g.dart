// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'log_inspect.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LogInspect _$LogInspectFromJson(Map<String, dynamic> json) => LogInspect(
  id: (json['id'] as num).toInt(),
  timestamp: json['timestamp'] as String,
  path: json['path'] as String,
  method: json['method'] as String,
  model: json['model'] as String?,
  resolvedModel: json['resolved_model'] as String?,
  downstreamId: json['downstream_id'] as String?,
  downstreamName: json['downstream_name'] as String?,
  clientIp: json['client_ip'] as String?,
  status: (json['status'] as num?)?.toInt(),
  decodeTokens: (json['decode_tokens'] as num?)?.toInt(),
  decodeDurationMs: (json['decode_duration_ms'] as num?)?.toDouble(),
  decodeTokensPerSecond: (json['decode_tokens_per_second'] as num?)?.toDouble(),
  decodeUnavailableReason: json['decode_unavailable_reason'] as String?,
  request: LogInspectBody.fromJson(json['request'] as Map<String, dynamic>),
  response: LogInspectBody.fromJson(json['response'] as Map<String, dynamic>),
  usage: _usageFromJson(json['usage']),
  usageScope: json['usage_scope'] as String?,
  flow: _flowFromJson(json['flow']),
  flowTruncated: json['flow_truncated'] as bool?,
  taskId: json['task_id'] as String?,
  executionId: json['execution_id'] as String?,
  inferenceId: json['inference_id'] as String?,
);

Map<String, dynamic> _$LogInspectToJson(LogInspect instance) =>
    <String, dynamic>{
      'id': instance.id,
      'timestamp': instance.timestamp,
      'path': instance.path,
      'method': instance.method,
      'model': instance.model,
      'resolved_model': instance.resolvedModel,
      'downstream_id': instance.downstreamId,
      'downstream_name': instance.downstreamName,
      'client_ip': instance.clientIp,
      'status': instance.status,
      'decode_tokens': instance.decodeTokens,
      'decode_duration_ms': instance.decodeDurationMs,
      'decode_tokens_per_second': instance.decodeTokensPerSecond,
      'decode_unavailable_reason': instance.decodeUnavailableReason,
      'request': instance.request,
      'response': instance.response,
      if (instance.usageScope case final value?) 'usage_scope': value,
      if (instance.flowTruncated case final value?) 'flow_truncated': value,
      if (instance.taskId case final value?) 'task_id': value,
      if (instance.executionId case final value?) 'execution_id': value,
      if (instance.inferenceId case final value?) 'inference_id': value,
    };

LogInspectBody _$LogInspectBodyFromJson(Map<String, dynamic> json) =>
    LogInspectBody(
      contentType: json['content_type'] as String?,
      body: json['body'] as String?,
      truncated: json['truncated'] as bool?,
    );

Map<String, dynamic> _$LogInspectBodyToJson(LogInspectBody instance) =>
    <String, dynamic>{
      'content_type': instance.contentType,
      'body': instance.body,
      if (instance.truncated case final value?) 'truncated': value,
    };

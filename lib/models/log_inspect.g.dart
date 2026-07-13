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
  request: LogInspectBody.fromJson(json['request'] as Map<String, dynamic>),
  response: LogInspectBody.fromJson(json['response'] as Map<String, dynamic>),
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
      'request': instance.request,
      'response': instance.response,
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

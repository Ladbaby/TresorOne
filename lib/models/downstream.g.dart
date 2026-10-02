// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'downstream.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Downstream _$DownstreamFromJson(Map<String, dynamic> json) => Downstream(
  id: json['id'] as String,
  name: json['name'] as String,
  baseUrl: json['base_url'] as String,
  apiKey: json['api_key'] as String?,
  auth: json['auth'] == null
      ? null
      : DownstreamAuth.fromJson(json['auth'] as Map<String, dynamic>),
  isEnabled: json['is_enabled'] as bool? ?? true,
  apiFormats:
      (json['api_formats'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  outputModelIds:
      (json['output_model_ids'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  formatUrls:
      (json['format_urls'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  formatPaths:
      (json['format_paths'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, e as String),
      ) ??
      const {},
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$DownstreamToJson(Downstream instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'base_url': instance.baseUrl,
      'api_key': instance.apiKey,
      'auth': instance.auth,
      'is_enabled': instance.isEnabled,
      'api_formats': instance.apiFormats,
      'output_model_ids': instance.outputModelIds,
      'format_urls': instance.formatUrls,
      'format_paths': instance.formatPaths,
      'created_at': instance.createdAt.toIso8601String(),
    };

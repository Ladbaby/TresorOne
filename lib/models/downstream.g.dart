// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'downstream.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Downstream _$DownstreamFromJson(Map<String, dynamic> json) => Downstream(
  id: json['id'] as String,
  name: json['name'] as String,
  baseUrl: json['baseUrl'] as String,
  apiKey: json['apiKey'] as String?,
  apiFormats:
      (json['apiFormats'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  outputModelIds:
      (json['outputModelIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  createdAt: DateTime.parse(json['createdAt'] as String),
);

Map<String, dynamic> _$DownstreamToJson(Downstream instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'baseUrl': instance.baseUrl,
      'apiKey': instance.apiKey,
      'apiFormats': instance.apiFormats,
      'outputModelIds': instance.outputModelIds,
      'createdAt': instance.createdAt.toIso8601String(),
    };

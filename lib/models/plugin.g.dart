// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plugin.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Plugin _$PluginFromJson(Map<String, dynamic> json) => Plugin(
  id: json['id'] as String,
  description: json['description'] as String,
  configSchema: json['config_schema'],
);

Map<String, dynamic> _$PluginToJson(Plugin instance) => <String, dynamic>{
  'id': instance.id,
  'description': instance.description,
  'config_schema': instance.configSchema,
};

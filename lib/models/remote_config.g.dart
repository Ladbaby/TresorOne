// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'remote_config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RemoteConfig _$RemoteConfigFromJson(Map<String, dynamic> json) => RemoteConfig(
  endpoint: json['endpoint'] as String,
  adminPassword: json['adminPassword'] as String?,
  label: json['label'] as String?,
  lastConnectedAt: json['last_connected_at'] == null
      ? null
      : DateTime.parse(json['last_connected_at'] as String),
);

Map<String, dynamic> _$RemoteConfigToJson(RemoteConfig instance) =>
    <String, dynamic>{
      'endpoint': instance.endpoint,
      'adminPassword': instance.adminPassword,
      'label': instance.label,
      'last_connected_at': instance.lastConnectedAt?.toIso8601String(),
    };

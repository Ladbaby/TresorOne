// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ConnectionConfig _$ConnectionConfigFromJson(Map<String, dynamic> json) =>
    ConnectionConfig(
      host: json['host'] as String,
      port: (json['port'] as num).toInt(),
      useTls: json['useTls'] as bool? ?? false,
      adminPassword: json['adminPassword'] as String?,
      isLocalMode: json['isLocalMode'] as bool? ?? false,
      endpoint: json['endpoint'] as String?,
    );

Map<String, dynamic> _$ConnectionConfigToJson(ConnectionConfig instance) =>
    <String, dynamic>{
      'host': instance.host,
      'port': instance.port,
      'useTls': instance.useTls,
      'adminPassword': instance.adminPassword,
      'isLocalMode': instance.isLocalMode,
      'endpoint': instance.endpoint,
    };

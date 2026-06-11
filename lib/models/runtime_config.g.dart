// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'runtime_config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RuntimeConfig _$RuntimeConfigFromJson(Map<String, dynamic> json) =>
    RuntimeConfig(
      bindAddr: json['bindAddr'] as String,
      adminPassword: json['adminPassword'] as String?,
      dbPath: json['dbPath'] as String,
      proxyMode: json['proxyMode'] as String,
      logLevel: json['logLevel'] as String,
    );

Map<String, dynamic> _$RuntimeConfigToJson(RuntimeConfig instance) =>
    <String, dynamic>{
      'bindAddr': instance.bindAddr,
      'adminPassword': instance.adminPassword,
      'dbPath': instance.dbPath,
      'proxyMode': instance.proxyMode,
      'logLevel': instance.logLevel,
    };

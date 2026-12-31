// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'runtime_config.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RuntimeConfig _$RuntimeConfigFromJson(Map<String, dynamic> json) =>
    RuntimeConfig(
      proxyMode: json['proxy_mode'] as String,
      bindAddr: json['bind_addr'] as String?,
      proxyApiKeys:
          (json['proxy_api_keys'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      adminPasswordSet: json['admin_password_set'] as bool? ?? false,
      defaultTab: json['default_tab'] as String?,
      logLevel: json['log_level'] as String?,
      capturePayloads: json['capture_payloads'] as bool? ?? false,
      retryOnEmpty: json['retry_on_empty'] as bool? ?? false,
      dashboardIncludeCacheTokens:
          json['dashboard_include_cache_tokens'] as bool? ?? true,
    );

Map<String, dynamic> _$RuntimeConfigToJson(RuntimeConfig instance) =>
    <String, dynamic>{
      'bind_addr': instance.bindAddr,
      'proxy_mode': instance.proxyMode,
      'proxy_api_keys': instance.proxyApiKeys,
      'admin_password_set': instance.adminPasswordSet,
      'default_tab': instance.defaultTab,
      'log_level': instance.logLevel,
      'capture_payloads': instance.capturePayloads,
      'retry_on_empty': instance.retryOnEmpty,
      'dashboard_include_cache_tokens': instance.dashboardIncludeCacheTokens,
    };

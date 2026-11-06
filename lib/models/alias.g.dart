// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'alias.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Alias _$AliasFromJson(Map<String, dynamic> json) => Alias(
  id: json['id'] as String,
  inputModelId: json['input_model_id'] as String,
  downstreamId: json['downstream_id'] as String,
  downstreamName: json['downstream_name'] as String?,
  downstreamIcon: json['downstream_icon'] as String?,
  outputModelId: json['output_model_id'] as String,
  apiFormats:
      (json['api_formats'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
  isActive: json['is_active'] as bool,
  isRegex: json['is_regex'] as bool? ?? false,
  groupOrder: (json['group_order'] as num).toInt(),
  routeMode:
      $enumDecodeNullable(_$AliasRouteModeEnumMap, json['route_mode']) ??
      AliasRouteMode.defaultMode,
  optionOrder: (json['option_order'] as num?)?.toInt() ?? 0,
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$AliasToJson(Alias instance) => <String, dynamic>{
  'id': instance.id,
  'input_model_id': instance.inputModelId,
  'downstream_id': instance.downstreamId,
  'downstream_name': instance.downstreamName,
  'downstream_icon': instance.downstreamIcon,
  'output_model_id': instance.outputModelId,
  'api_formats': instance.apiFormats,
  'is_active': instance.isActive,
  'is_regex': instance.isRegex,
  'group_order': instance.groupOrder,
  'route_mode': _$AliasRouteModeEnumMap[instance.routeMode]!,
  'option_order': instance.optionOrder,
  'created_at': instance.createdAt.toIso8601String(),
};

const _$AliasRouteModeEnumMap = {
  AliasRouteMode.defaultMode: 'default',
  AliasRouteMode.loadBalance: 'load_balance',
  AliasRouteMode.fallback: 'fallback',
};

AliasGroup _$AliasGroupFromJson(Map<String, dynamic> json) => AliasGroup(
  inputModelId: json['input_model_id'] as String,
  activeId: json['active_id'] as String?,
  options: (json['options'] as List<dynamic>)
      .map((e) => Alias.fromJson(e as Map<String, dynamic>))
      .toList(),
  routeMode:
      $enumDecodeNullable(_$AliasRouteModeEnumMap, json['route_mode']) ??
      AliasRouteMode.defaultMode,
  announcedNames:
      (json['announced_names'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
);

Map<String, dynamic> _$AliasGroupToJson(AliasGroup instance) =>
    <String, dynamic>{
      'input_model_id': instance.inputModelId,
      'active_id': instance.activeId,
      'options': instance.options,
      'route_mode': _$AliasRouteModeEnumMap[instance.routeMode]!,
      'announced_names': instance.announcedNames,
    };

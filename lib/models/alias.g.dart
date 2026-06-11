// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'alias.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Alias _$AliasFromJson(Map<String, dynamic> json) => Alias(
  id: json['id'] as String,
  inputModelId: json['inputModelId'] as String,
  downstreamId: json['downstreamId'] as String,
  downstreamName: json['downstreamName'] as String?,
  outputModelId: json['outputModelId'] as String,
  isActive: json['isActive'] as bool,
  isRegex: json['isRegex'] as bool? ?? false,
  groupOrder: (json['groupOrder'] as num).toInt(),
  createdAt: DateTime.parse(json['createdAt'] as String),
);

Map<String, dynamic> _$AliasToJson(Alias instance) => <String, dynamic>{
  'id': instance.id,
  'inputModelId': instance.inputModelId,
  'downstreamId': instance.downstreamId,
  'downstreamName': instance.downstreamName,
  'outputModelId': instance.outputModelId,
  'isActive': instance.isActive,
  'isRegex': instance.isRegex,
  'groupOrder': instance.groupOrder,
  'createdAt': instance.createdAt.toIso8601String(),
};

AliasGroup _$AliasGroupFromJson(Map<String, dynamic> json) => AliasGroup(
  inputModelId: json['inputModelId'] as String,
  activeId: json['activeId'] as String?,
  options: (json['options'] as List<dynamic>)
      .map((e) => Alias.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$AliasGroupToJson(AliasGroup instance) =>
    <String, dynamic>{
      'inputModelId': instance.inputModelId,
      'activeId': instance.activeId,
      'options': instance.options,
    };

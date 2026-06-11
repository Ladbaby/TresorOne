// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rule.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Rule _$RuleFromJson(Map<String, dynamic> json) => Rule(
  id: json['id'] as String,
  name: json['name'] as String,
  patternPath: json['patternPath'] as String,
  patternModel: json['patternModel'] as String?,
  matchFormat:
      (json['matchFormat'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  matchDownstreamFormat:
      (json['matchDownstreamFormat'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  matchDownstreams:
      (json['matchDownstreams'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  pipelineConfig: json['pipelineConfig'] as String,
  isEnabled: json['isEnabled'] as bool,
  createdAt: DateTime.parse(json['createdAt'] as String),
);

Map<String, dynamic> _$RuleToJson(Rule instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'patternPath': instance.patternPath,
  'patternModel': instance.patternModel,
  'matchFormat': instance.matchFormat,
  'matchDownstreamFormat': instance.matchDownstreamFormat,
  'matchDownstreams': instance.matchDownstreams,
  'pipelineConfig': instance.pipelineConfig,
  'isEnabled': instance.isEnabled,
  'createdAt': instance.createdAt.toIso8601String(),
};

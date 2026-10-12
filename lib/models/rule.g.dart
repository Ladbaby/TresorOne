// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rule.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Rule _$RuleFromJson(Map<String, dynamic> json) => Rule(
  id: json['id'] as String,
  name: json['name'] as String,
  patternPath: json['pattern_path'] as String,
  patternModels:
      (json['pattern_models'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      [],
  matchFormat:
      (json['match_format'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  matchDownstreamFormat:
      (json['match_downstream_format'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  matchDownstreams:
      (json['match_downstreams'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  pipelineConfig: json['pipeline_config'] as String,
  ignoredPipelineSteps:
      (json['ignored_pipeline_steps'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList() ??
      [],
  isEnabled: json['is_enabled'] as bool,
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$RuleToJson(Rule instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'pattern_path': instance.patternPath,
  'pattern_models': instance.patternModels,
  'match_format': instance.matchFormat,
  'match_downstream_format': instance.matchDownstreamFormat,
  'match_downstreams': instance.matchDownstreams,
  'pipeline_config': instance.pipelineConfig,
  'is_enabled': instance.isEnabled,
  'created_at': instance.createdAt.toIso8601String(),
};

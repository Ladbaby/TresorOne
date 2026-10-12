import 'package:flutter/foundation.dart';
import 'package:json_annotation/json_annotation.dart';

part 'rule.g.dart';

/// Represents a routing/transformation rule in Tresor.
@JsonSerializable()
class Rule {
  final String id;
  final String name;
  @JsonKey(name: 'pattern_path')
  final String patternPath;

  /// Models the rule applies to. Empty list means "match any model"
  /// (no model filter). The server deprecated the singular
  /// `pattern_model` field; we no longer send it.
  @JsonKey(name: 'pattern_models', defaultValue: <String>[])
  final List<String> patternModels;
  @JsonKey(name: 'match_format')
  final List<String> matchFormat;
  @JsonKey(name: 'match_downstream_format')
  final List<String> matchDownstreamFormat;
  @JsonKey(name: 'match_downstreams')
  final List<String> matchDownstreams;
  @JsonKey(name: 'pipeline_config')
  final String pipelineConfig;

  /// Response-only indexes of legacy converters ignored by the daemon.
  @JsonKey(
    name: 'ignored_pipeline_steps',
    defaultValue: <int>[],
    includeToJson: false,
  )
  final List<int> ignoredPipelineSteps;
  @JsonKey(name: 'is_enabled')
  final bool isEnabled;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Rule({
    required this.id,
    required this.name,
    required this.patternPath,
    this.patternModels = const [],
    this.matchFormat = const [],
    this.matchDownstreamFormat = const [],
    this.matchDownstreams = const [],
    required this.pipelineConfig,
    this.ignoredPipelineSteps = const [],
    required this.isEnabled,
    required this.createdAt,
  });

  factory Rule.fromJson(Map<String, dynamic> json) => _$RuleFromJson(json);

  Map<String, dynamic> toJson() => _$RuleToJson(this);

  Rule copyWith({
    String? id,
    String? name,
    String? patternPath,
    List<String>? patternModels,
    List<String>? matchFormat,
    List<String>? matchDownstreamFormat,
    List<String>? matchDownstreams,
    String? pipelineConfig,
    List<int>? ignoredPipelineSteps,
    bool? isEnabled,
    DateTime? createdAt,
  }) {
    return Rule(
      id: id ?? this.id,
      name: name ?? this.name,
      patternPath: patternPath ?? this.patternPath,
      patternModels: patternModels ?? this.patternModels,
      matchFormat: matchFormat ?? this.matchFormat,
      matchDownstreamFormat:
          matchDownstreamFormat ?? this.matchDownstreamFormat,
      matchDownstreams: matchDownstreams ?? this.matchDownstreams,
      pipelineConfig: pipelineConfig ?? this.pipelineConfig,
      ignoredPipelineSteps: ignoredPipelineSteps ?? this.ignoredPipelineSteps,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Rule &&
        other.id == id &&
        other.name == name &&
        other.patternPath == patternPath &&
        listEquals(other.patternModels, patternModels) &&
        listEquals(other.matchFormat, matchFormat) &&
        listEquals(other.matchDownstreamFormat, matchDownstreamFormat) &&
        listEquals(other.matchDownstreams, matchDownstreams) &&
        other.pipelineConfig == pipelineConfig &&
        listEquals(other.ignoredPipelineSteps, ignoredPipelineSteps) &&
        other.isEnabled == isEnabled &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    patternPath,
    Object.hashAll(patternModels),
    Object.hashAll(matchFormat),
    Object.hashAll(matchDownstreamFormat),
    Object.hashAll(matchDownstreams),
    pipelineConfig,
    Object.hashAll(ignoredPipelineSteps),
    isEnabled,
    createdAt,
  );
}

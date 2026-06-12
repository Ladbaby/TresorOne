import 'package:json_annotation/json_annotation.dart';

part 'rule.g.dart';

/// Represents a routing/transformation rule in Tresor.
@JsonSerializable()
class Rule {
  final String id;
  final String name;
  @JsonKey(name: 'pattern_path')
  final String patternPath;
  @JsonKey(name: 'pattern_model')
  final String? patternModel;
  @JsonKey(name: 'match_format')
  final List<String> matchFormat;
  @JsonKey(name: 'match_downstream_format')
  final List<String> matchDownstreamFormat;
  @JsonKey(name: 'match_downstreams')
  final List<String> matchDownstreams;
  @JsonKey(name: 'pipeline_config')
  final String pipelineConfig;
  @JsonKey(name: 'is_enabled')
  final bool isEnabled;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Rule({
    required this.id,
    required this.name,
    required this.patternPath,
    this.patternModel,
    this.matchFormat = const [],
    this.matchDownstreamFormat = const [],
    this.matchDownstreams = const [],
    required this.pipelineConfig,
    required this.isEnabled,
    required this.createdAt,
  });

  factory Rule.fromJson(Map<String, dynamic> json) => _$RuleFromJson(json);

  Map<String, dynamic> toJson() => _$RuleToJson(this);

  Rule copyWith({
    String? id,
    String? name,
    String? patternPath,
    String? patternModel,
    List<String>? matchFormat,
    List<String>? matchDownstreamFormat,
    List<String>? matchDownstreams,
    String? pipelineConfig,
    bool? isEnabled,
    DateTime? createdAt,
  }) {
    return Rule(
      id: id ?? this.id,
      name: name ?? this.name,
      patternPath: patternPath ?? this.patternPath,
      patternModel: patternModel ?? this.patternModel,
      matchFormat: matchFormat ?? this.matchFormat,
      matchDownstreamFormat:
          matchDownstreamFormat ?? this.matchDownstreamFormat,
      matchDownstreams: matchDownstreams ?? this.matchDownstreams,
      pipelineConfig: pipelineConfig ?? this.pipelineConfig,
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
        other.patternModel == patternModel &&
        other.isEnabled == isEnabled &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, name, patternPath);
}

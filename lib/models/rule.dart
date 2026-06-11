import 'package:json_annotation/json_annotation.dart';

part 'rule.g.dart';

/// Represents a routing/transformation rule in Tresor.
@JsonSerializable()
class Rule {
  final String id;
  final String name;
  final String patternPath;
  final String? patternModel;
  final List<String> matchFormat;
  final List<String> matchDownstreamFormat;
  final List<String> matchDownstreams;
  final String pipelineConfig;
  final bool isEnabled;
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
      matchDownstreamFormat: matchDownstreamFormat ?? this.matchDownstreamFormat,
      matchDownstreams: matchDownstreams ?? this.matchDownstreams,
      pipelineConfig: pipelineConfig ?? this.pipelineConfig,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

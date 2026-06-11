import 'package:json_annotation/json_annotation.dart';

part 'alias.g.dart';

/// Represents an alias mapping an input model ID to a downstream + output model.
@JsonSerializable()
class Alias {
  final String id;
  final String inputModelId;
  final String downstreamId;
  final String? downstreamName;
  final String outputModelId;
  final bool isActive;
  final bool isRegex;
  final int groupOrder;
  final DateTime createdAt;

  const Alias({
    required this.id,
    required this.inputModelId,
    required this.downstreamId,
    this.downstreamName,
    required this.outputModelId,
    required this.isActive,
    this.isRegex = false,
    required this.groupOrder,
    required this.createdAt,
  });

  factory Alias.fromJson(Map<String, dynamic> json) => _$AliasFromJson(json);

  Map<String, dynamic> toJson() => _$AliasToJson(this);

  Alias copyWith({
    String? id,
    String? inputModelId,
    String? downstreamId,
    String? downstreamName,
    String? outputModelId,
    bool? isActive,
    bool? isRegex,
    int? groupOrder,
    DateTime? createdAt,
  }) {
    return Alias(
      id: id ?? this.id,
      inputModelId: inputModelId ?? this.inputModelId,
      downstreamId: downstreamId ?? this.downstreamId,
      downstreamName: downstreamName ?? this.downstreamName,
      outputModelId: outputModelId ?? this.outputModelId,
      isActive: isActive ?? this.isActive,
      isRegex: isRegex ?? this.isRegex,
      groupOrder: groupOrder ?? this.groupOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Groups aliases by their input model ID.
@JsonSerializable()
class AliasGroup {
  final String inputModelId;
  final String? activeId;
  final List<Alias> options;

  const AliasGroup({
    required this.inputModelId,
    this.activeId,
    required this.options,
  });

  factory AliasGroup.fromJson(Map<String, dynamic> json) =>
      _$AliasGroupFromJson(json);

  Map<String, dynamic> toJson() => _$AliasGroupToJson(this);
}

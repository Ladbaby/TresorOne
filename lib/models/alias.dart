import 'package:json_annotation/json_annotation.dart';

part 'alias.g.dart';

/// Represents an alias mapping an input model ID to a downstream + output model.
@JsonSerializable()
class Alias {
  final String id;
  @JsonKey(name: 'input_model_id')
  final String inputModelId;
  @JsonKey(name: 'downstream_id')
  final String downstreamId;
  @JsonKey(name: 'downstream_name')
  final String? downstreamName;
  @JsonKey(name: 'output_model_id')
  final String outputModelId;
  @JsonKey(name: 'api_formats', defaultValue: <String>[])
  final List<String> apiFormats;
  @JsonKey(name: 'is_active')
  final bool isActive;
  @JsonKey(name: 'is_regex')
  final bool isRegex;
  @JsonKey(name: 'group_order')
  final int groupOrder;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Alias({
    required this.id,
    required this.inputModelId,
    required this.downstreamId,
    this.downstreamName,
    required this.outputModelId,
    this.apiFormats = const [],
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
    List<String>? apiFormats,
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
      apiFormats: apiFormats ?? this.apiFormats,
      isActive: isActive ?? this.isActive,
      isRegex: isRegex ?? this.isRegex,
      groupOrder: groupOrder ?? this.groupOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Alias &&
        other.id == id &&
        other.inputModelId == inputModelId &&
        other.downstreamId == downstreamId &&
        other.downstreamName == downstreamName &&
        other.outputModelId == outputModelId &&
        other.apiFormats == apiFormats &&
        other.isActive == isActive &&
        other.isRegex == isRegex &&
        other.groupOrder == groupOrder &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, inputModelId, outputModelId);
}

/// Groups aliases by their input model ID.
@JsonSerializable()
class AliasGroup {
  @JsonKey(name: 'input_model_id')
  final String inputModelId;
  @JsonKey(name: 'active_id')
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

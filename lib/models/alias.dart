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

  /// Defensive JSON decoder. The generated [_$AliasFromJson] is strict:
  /// it crashes on date strings the platform can't parse
  /// (e.g. RFC3339 with a non-`Z` timezone offset or no offset at all).
  /// This wrapper:
  ///   - drops null array elements from `api_formats` instead of crashing
  ///   - parses `created_at` with [DateTime.tryParse] and falls back to
  ///     [DateTime.now] when the server's timestamp is malformed
  ///   - falls back to empty lists when the fields are missing entirely
  factory Alias.fromJson(Map<String, dynamic> json) {
    final apiFormatsRaw = json['api_formats'] as List<dynamic>?;
    final apiFormats =
        apiFormatsRaw?.whereType<String>().toList(growable: false) ??
        const <String>[];
    final createdAtRaw = json['created_at'];
    final createdAt = createdAtRaw is String
        ? (DateTime.tryParse(createdAtRaw) ?? DateTime.now())
        : DateTime.now();
    return Alias(
      id: (json['id'] as String?) ?? '',
      inputModelId: (json['input_model_id'] as String?) ?? '',
      downstreamId: (json['downstream_id'] as String?) ?? '',
      downstreamName: json['downstream_name'] as String?,
      outputModelId: (json['output_model_id'] as String?) ?? '',
      apiFormats: apiFormats,
      isActive: (json['is_active'] as bool?) ?? false,
      isRegex: (json['is_regex'] as bool?) ?? false,
      groupOrder: (json['group_order'] as num?)?.toInt() ?? 0,
      createdAt: createdAt,
    );
  }

  /// Reference to the generated strict decoder so it isn't flagged as
  /// unused. We use the lenient [Alias.fromJson] above by default;
  /// the generated helper stays available for callers that want the
  /// strict behavior.
  // ignore: unused_element
  static Alias _strictDecoder(Map<String, dynamic> json) =>
      _$AliasFromJson(json);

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

  /// Defensive JSON decoder. Handles null [options] arrays and null
  /// elements gracefully. Uses the lenient [Alias.fromJson] for each option.
  factory AliasGroup.fromJson(Map<String, dynamic> json) {
    final optionsRaw = json['options'] as List<dynamic>?;
    final options = optionsRaw
            ?.whereType<Map<String, dynamic>>()
            .map((e) => Alias.fromJson(e))
            .toList()
        ?? const <Alias>[];
    return AliasGroup(
      inputModelId: (json['input_model_id'] as String?) ?? '',
      activeId: json['active_id'] as String?,
      options: options,
    );
  }

  /// Reference to the generated strict decoder so it isn't flagged as
  /// unused. We use the lenient [AliasGroup.fromJson] above by default;
  /// the generated helper stays available for callers that want the
  /// strict behavior.
  // ignore: unused_element
  static AliasGroup _strictDecoder(Map<String, dynamic> json) =>
      _$AliasGroupFromJson(json);

  Map<String, dynamic> toJson() => _$AliasGroupToJson(this);
}

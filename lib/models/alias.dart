import 'package:json_annotation/json_annotation.dart';

part 'alias.g.dart';

/// Routing policy shared by every option in an alias group.
enum AliasRouteMode {
  @JsonValue('default')
  defaultMode('Default'),
  @JsonValue('load_balance')
  loadBalance('Load Balance'),
  @JsonValue('fallback')
  fallback('Fallback');

  const AliasRouteMode(this.label);
  final String label;

  String get apiValue => switch (this) {
    defaultMode => 'default',
    loadBalance => 'load_balance',
    fallback => 'fallback',
  };

  static AliasRouteMode fromApi(Object? value) => values.firstWhere(
    (mode) => mode.apiValue == value,
    orElse: () => defaultMode,
  );
}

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

  /// The CDN icon slug the option's downstream provider declared, when that
  /// downstream came from a provider recipe. Empty for a hand-made downstream,
  /// whose icon is inferred from [downstreamName] instead.
  @JsonKey(name: 'downstream_icon')
  final String? downstreamIcon;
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
  @JsonKey(name: 'route_mode')
  final AliasRouteMode routeMode;
  @JsonKey(name: 'option_order')
  final int optionOrder;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Alias({
    required this.id,
    required this.inputModelId,
    required this.downstreamId,
    this.downstreamName,
    this.downstreamIcon,
    required this.outputModelId,
    this.apiFormats = const [],
    required this.isActive,
    this.isRegex = false,
    required this.groupOrder,
    this.routeMode = AliasRouteMode.defaultMode,
    this.optionOrder = 0,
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
      downstreamIcon: json['downstream_icon'] as String?,
      outputModelId: (json['output_model_id'] as String?) ?? '',
      apiFormats: apiFormats,
      isActive: (json['is_active'] as bool?) ?? false,
      isRegex: (json['is_regex'] as bool?) ?? false,
      groupOrder: (json['group_order'] as num?)?.toInt() ?? 0,
      routeMode: AliasRouteMode.fromApi(json['route_mode']),
      optionOrder: (json['option_order'] as num?)?.toInt() ?? 0,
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
    String? downstreamIcon,
    String? outputModelId,
    List<String>? apiFormats,
    bool? isActive,
    bool? isRegex,
    int? groupOrder,
    AliasRouteMode? routeMode,
    int? optionOrder,
    DateTime? createdAt,
  }) {
    return Alias(
      id: id ?? this.id,
      inputModelId: inputModelId ?? this.inputModelId,
      downstreamId: downstreamId ?? this.downstreamId,
      downstreamName: downstreamName ?? this.downstreamName,
      downstreamIcon: downstreamIcon ?? this.downstreamIcon,
      outputModelId: outputModelId ?? this.outputModelId,
      apiFormats: apiFormats ?? this.apiFormats,
      isActive: isActive ?? this.isActive,
      isRegex: isRegex ?? this.isRegex,
      groupOrder: groupOrder ?? this.groupOrder,
      routeMode: routeMode ?? this.routeMode,
      optionOrder: optionOrder ?? this.optionOrder,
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
        other.downstreamIcon == downstreamIcon &&
        other.outputModelId == outputModelId &&
        other.apiFormats == apiFormats &&
        other.isActive == isActive &&
        other.isRegex == isRegex &&
        other.groupOrder == groupOrder &&
        other.routeMode == routeMode &&
        other.optionOrder == optionOrder &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, inputModelId, outputModelId);
}

/// Groups aliases by their input model ID.
///
/// [announcedNames] is the group-level set of extra input model IDs that
/// the daemon will route to whichever option is currently active in the
/// group. Only meaningful for regex groups (where [Alias.isRegex] is true
/// on each option); the daemon rejects this field on non-regex groups.
///
/// The field is stored on every sibling row in the database (the daemon
/// syncs it on create/update); the client only needs to round-trip it
/// once at the group level.
@JsonSerializable()
class AliasGroup {
  @JsonKey(name: 'input_model_id')
  final String inputModelId;
  @JsonKey(name: 'active_id')
  final String? activeId;
  final List<Alias> options;
  @JsonKey(name: 'route_mode')
  final AliasRouteMode routeMode;

  bool get supportsActivation => routeMode == AliasRouteMode.defaultMode;
  @JsonKey(name: 'announced_names', defaultValue: <String>[])
  final List<String> announcedNames;

  const AliasGroup({
    required this.inputModelId,
    this.activeId,
    required this.options,
    this.routeMode = AliasRouteMode.defaultMode,
    this.announcedNames = const <String>[],
  });

  /// Defensive JSON decoder. Handles null [options] arrays and null
  /// elements gracefully. Uses the lenient [Alias.fromJson] for each option.
  factory AliasGroup.fromJson(Map<String, dynamic> json) {
    final optionsRaw = json['options'] as List<dynamic>?;
    final options =
        optionsRaw
            ?.whereType<Map<String, dynamic>>()
            .map((e) => Alias.fromJson(e))
            .toList() ??
        const <Alias>[];
    final announcedRaw = json['announced_names'] as List<dynamic>?;
    final announcedNames =
        announcedRaw?.whereType<String>().toList(growable: false) ??
        const <String>[];
    return AliasGroup(
      inputModelId: (json['input_model_id'] as String?) ?? '',
      activeId: json['active_id'] as String?,
      options: options,
      routeMode: AliasRouteMode.fromApi(json['route_mode']),
      announcedNames: announcedNames,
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

  AliasGroup copyWith({
    String? inputModelId,
    Object? activeId = _sentinel,
    List<Alias>? options,
    AliasRouteMode? routeMode,
    List<String>? announcedNames,
  }) {
    return AliasGroup(
      inputModelId: inputModelId ?? this.inputModelId,
      activeId: identical(activeId, _sentinel)
          ? this.activeId
          : activeId as String?,
      options: options ?? this.options,
      routeMode: routeMode ?? this.routeMode,
      announcedNames: announcedNames ?? this.announcedNames,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AliasGroup &&
        other.inputModelId == inputModelId &&
        other.activeId == activeId &&
        other.options == options &&
        other.routeMode == routeMode &&
        other.announcedNames == announcedNames;
  }

  @override
  int get hashCode => Object.hash(
    inputModelId,
    activeId,
    Object.hashAll(options),
    routeMode,
    Object.hashAll(announcedNames),
  );
}

// Sentinel used by [AliasGroup.copyWith] so callers can explicitly clear
// `activeId` (passing `null`) without colliding with the default
// "don't change" sentinel used by `??`.
const Object _sentinel = Object();

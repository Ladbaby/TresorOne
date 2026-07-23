import 'package:json_annotation/json_annotation.dart';

part 'downstream.g.dart';

/// Represents a downstream LLM provider configured in Tresor.
@JsonSerializable()
class Downstream {
  final String id;
  final String name;
  @JsonKey(name: 'base_url')
  final String baseUrl;
  @JsonKey(name: 'api_key')
  final String? apiKey;
  @JsonKey(name: 'api_formats')
  final List<String> apiFormats;
  @JsonKey(name: 'output_model_ids')
  final List<String> outputModelIds;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Downstream({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey,
    this.apiFormats = const [],
    this.outputModelIds = const [],
    required this.createdAt,
  });

  /// Defensive JSON decoder. The generated [_$DownstreamFromJson] is
  /// strict: it crashes on null array elements and on date strings the
  /// platform can't parse (e.g. RFC3339 with a non-`Z` timezone offset).
  /// This wrapper:
  ///   - drops null array elements from `api_formats` /
  ///     `output_model_ids` instead of crashing on the cast
  ///   - parses `created_at` with [DateTime.tryParse] and falls back to
  ///     [DateTime.now] when the server's timestamp is malformed
  ///   - falls back to empty lists when the fields are missing entirely
  factory Downstream.fromJson(Map<String, dynamic> json) {
    final apiFormatsRaw = json['api_formats'] as List<dynamic>?;
    final apiFormats =
        apiFormatsRaw?.whereType<String>().toList(growable: false) ??
        const <String>[];
    final modelIdsRaw = json['output_model_ids'] as List<dynamic>?;
    final outputModelIds =
        modelIdsRaw?.whereType<String>().toList(growable: false) ??
        const <String>[];
    final createdAtRaw = json['created_at'];
    final createdAt = createdAtRaw is String
        ? (DateTime.tryParse(createdAtRaw) ?? DateTime.now())
        : DateTime.now();
    return Downstream(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      baseUrl: (json['base_url'] as String?) ?? '',
      apiKey: json['api_key'] as String?,
      apiFormats: apiFormats,
      outputModelIds: outputModelIds,
      createdAt: createdAt,
    );
  }

  /// Like [Downstream.fromJson] but returns `null` when the payload is
  /// malformed (e.g. unexpected nulls in arrays, unparseable dates) so
  /// the caller can skip just the bad row instead of crashing the whole
  /// list. Defensive helper for list endpoints where partial server
  /// state should not nuke the UI.
  static Downstream? fromJsonSafe(Map<String, dynamic> json) {
    try {
      return Downstream.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// Reference to the generated strict decoder so it isn't flagged as
  /// unused. We use the lenient [Downstream.fromJson] above by default;
  /// the generated helper stays available for callers that want the
  /// strict behavior.
  // ignore: unused_element
  static Downstream _strictDecoder(Map<String, dynamic> json) =>
      _$DownstreamFromJson(json);

  Map<String, dynamic> toJson() => _$DownstreamToJson(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Downstream &&
        other.id == id &&
        other.name == name &&
        other.baseUrl == baseUrl &&
        other.apiKey == apiKey &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, name, baseUrl);

  Downstream copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    List<String>? apiFormats,
    List<String>? outputModelIds,
    DateTime? createdAt,
  }) {
    return Downstream(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      apiFormats: apiFormats ?? this.apiFormats,
      outputModelIds: outputModelIds ?? this.outputModelIds,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

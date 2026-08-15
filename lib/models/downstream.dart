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

  /// Per-API-format base URL overrides (Snake-case wire key:
  /// `format_urls`). Maps API format ids (`openai`, `anthropic`, etc.)
  /// to a base URL to use INSTEAD OF [baseUrl] for that format only.
  /// Formats with no entry fall back to [baseUrl]. Empty map (the
  /// default) means "use baseUrl for every format" — the historical
  /// single-URL behavior. Pre-feature daemons simply omit the field;
  /// the lenient [Downstream.fromJson] factory coerces it to an empty
  /// map.
  @JsonKey(name: 'format_urls')
  final Map<String, String> formatUrls;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Downstream({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey,
    this.apiFormats = const [],
    this.outputModelIds = const [],
    this.formatUrls = const {},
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
    // Defensive decode of format_urls: pre-feature daemons omit the
    // field (Go `omitempty`), the field can be malformed (null values,
    // non-string keys/values) when the server is mid-migration, and
    // any single bad row shouldn't poison the rest of the list. We
    // keep only entries whose key is a String and whose value is a
    // non-empty String — everything else is dropped silently.
    final formatUrlsRaw = json['format_urls'] as Map<dynamic, dynamic>?;
    final formatUrls = formatUrlsRaw == null
        ? const <String, String>{}
        : Map<String, String>.fromEntries(
            formatUrlsRaw.entries
                .where(
                  (e) =>
                      e.key is String &&
                      e.value is String &&
                      (e.value as String).isNotEmpty,
                )
                .map((e) => MapEntry(e.key as String, e.value as String)),
          );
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
      formatUrls: formatUrls,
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

  Map<String, dynamic> toJson() {
    final base = _$DownstreamToJson(this);
    // Match the Go `omitempty` semantics on the wire: if there are no
    // per-format URL overrides, drop the key entirely so payloads to
    // pre-feature daemons stay byte-identical to what they always saw
    // — keeping an empty map would let an old daemon try to coerce it
    // and potentially clobber future state.
    if (formatUrls.isEmpty) {
      base.remove('format_urls');
    }
    return base;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Downstream &&
        other.id == id &&
        other.name == name &&
        other.baseUrl == baseUrl &&
        other.apiKey == apiKey &&
        other.createdAt == createdAt &&
        _mapEq(other.formatUrls, formatUrls);
  }

  @override
  int get hashCode =>
      Object.hash(id, name, baseUrl, apiKey, createdAt, formatUrls);

  Downstream copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    List<String>? apiFormats,
    List<String>? outputModelIds,
    Map<String, String>? formatUrls,
    DateTime? createdAt,
  }) {
    return Downstream(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      apiFormats: apiFormats ?? this.apiFormats,
      outputModelIds: outputModelIds ?? this.outputModelIds,
      formatUrls: formatUrls ?? this.formatUrls,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Order-independent map equality helper. Used by [Downstream.operator==]
/// so two downstreams with semantically-identical format override maps
/// (built in different orders, e.g. one rebuilt from a UI edit and one
/// freshly fetched from the server) compare equal.
bool _mapEq(Map<String, String> a, Map<String, String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

import 'dart:convert';

import 'package:json_annotation/json_annotation.dart';

part 'downstream.g.dart';

/// Immutable authentication wire object. Unknown OAuth recipe fields survive
/// round trips; secret masks are preserved verbatim, not interpreted as edits.
class DownstreamAuth {
  final String _json;

  DownstreamAuth.fromJson(Map<String, dynamic> json)
    : _json = jsonEncode(_canonicalJson(json));

  DownstreamAuth.apiKey(String key)
    : this.fromJson({'type': 'api_key', 'api_key': key});

  Map<String, dynamic> toJson() => jsonDecode(_json) as Map<String, dynamic>;

  String get type => toJson()['type'] as String? ?? '';
  String? get apiKey =>
      type == 'api_key' ? toJson()['api_key'] as String? : null;
  bool get isOAuth => type == 'oauth';

  @override
  bool operator ==(Object other) =>
      other is DownstreamAuth && other._json == _json;

  @override
  int get hashCode => _json.hashCode;
}

Object? _canonicalJson(Object? value) {
  if (value is Map<String, dynamic>) {
    final keys = value.keys.toList()..sort();
    return {for (final key in keys) key: _canonicalJson(value[key])};
  }
  if (value is List) return value.map(_canonicalJson).toList();
  return value;
}

/// Represents a downstream LLM provider configured in Tresor.
@JsonSerializable()
class Downstream {
  final String id;
  final String name;
  @JsonKey(name: 'base_url')
  final String baseUrl;
  final String? _legacyApiKey;
  @JsonKey(name: 'api_key')
  String? get apiKey => auth != null ? auth!.apiKey : _legacyApiKey;
  final DownstreamAuth? auth;
  @JsonKey(name: 'is_enabled')
  final bool isEnabled;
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

  /// Per-format request path replacements, distinct from base URL overrides.
  /// Mutation payloads must express explicit clear separately from omission.
  @JsonKey(name: 'format_paths')
  final Map<String, String> formatPaths;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Downstream({
    required this.id,
    required this.name,
    required this.baseUrl,
    String? apiKey,
    this.auth,
    this.isEnabled = true,
    this.apiFormats = const [],
    this.outputModelIds = const [],
    this.formatUrls = const {},
    this.formatPaths = const {},
    required this.createdAt,
  }) : _legacyApiKey = apiKey;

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
    final pathsRaw = json['format_paths'];
    final formatPaths = pathsRaw is Map
        ? Map<String, String>.fromEntries(
            pathsRaw.entries
                .where((e) => e.key is String && e.value is String)
                .map((e) => MapEntry(e.key as String, e.value as String)),
          )
        : const <String, String>{};
    final createdAtRaw = json['created_at'];
    final createdAt = createdAtRaw is String
        ? (DateTime.tryParse(createdAtRaw) ?? DateTime.now())
        : DateTime.now();
    final authRaw = json['auth'];
    // Legacy responses may omit auth or report null. A present malformed
    // nested object is a protocol error, not permission to trust a stale
    // top-level key or guess the daemon's credential write contract.
    if (authRaw != null && authRaw is! Map) {
      throw const FormatException('Downstream auth must be an object or null.');
    }
    final auth = authRaw is Map
        ? DownstreamAuth.fromJson(Map<String, dynamic>.from(authRaw))
        : null;
    return Downstream(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      baseUrl: (json['base_url'] as String?) ?? '',
      apiKey: auth != null ? auth.apiKey : json['api_key'] as String?,
      auth: auth,
      isEnabled: (json['is_enabled'] as bool?) ?? true,
      apiFormats: apiFormats,
      outputModelIds: outputModelIds,
      formatUrls: formatUrls,
      formatPaths: formatPaths,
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
    if (auth != null) {
      base['auth'] = auth!.toJson();
      base.remove('api_key');
    } else {
      base.remove('auth');
    }
    // Match the Go `omitempty` semantics on the wire: if there are no
    // per-format URL overrides, drop the key entirely so payloads to
    // pre-feature daemons stay byte-identical to what they always saw
    // — keeping an empty map would let an old daemon try to coerce it
    // and potentially clobber future state.
    if (formatUrls.isEmpty) {
      base.remove('format_urls');
    }
    if (formatPaths.isEmpty) base.remove('format_paths');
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
        other.auth == auth &&
        other.isEnabled == isEnabled &&
        jsonEncode(other.apiFormats) == jsonEncode(apiFormats) &&
        jsonEncode(other.outputModelIds) == jsonEncode(outputModelIds) &&
        other.createdAt == createdAt &&
        _mapEq(other.formatUrls, formatUrls) &&
        _mapEq(other.formatPaths, formatPaths);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    baseUrl,
    apiKey,
    auth,
    isEnabled,
    Object.hashAll(apiFormats),
    Object.hashAll(outputModelIds),
    createdAt,
    Object.hashAll(
      (formatPaths.keys.toList()..sort()).map(
        (k) => Object.hash(k, formatPaths[k]),
      ),
    ),
    Object.hashAll(formatUrls.keys.toList()..sort()),
    Object.hashAll(
      (formatUrls.keys.toList()..sort()).map((k) => formatUrls[k]),
    ),
  );

  Downstream copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    DownstreamAuth? auth,
    bool clearAuth = false,
    bool? isEnabled,
    List<String>? apiFormats,
    List<String>? outputModelIds,
    Map<String, String>? formatUrls,
    Map<String, String>? formatPaths,
    DateTime? createdAt,
  }) {
    return Downstream(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: clearAuth
          ? apiKey
          : apiKey ?? (auth ?? this.auth)?.apiKey ?? this.apiKey,
      auth: clearAuth
          ? null
          : auth ??
                (apiKey != null && this.auth != null
                    ? DownstreamAuth.apiKey(apiKey)
                    : this.auth),
      isEnabled: isEnabled ?? this.isEnabled,
      apiFormats: apiFormats ?? this.apiFormats,
      outputModelIds: outputModelIds ?? this.outputModelIds,
      formatUrls: formatUrls ?? this.formatUrls,
      formatPaths: formatPaths ?? this.formatPaths,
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

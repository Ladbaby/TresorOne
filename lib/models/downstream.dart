import 'dart:convert';

import 'package:json_annotation/json_annotation.dart';

import 'quota.dart';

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

/// One plugin bound to a downstream rather than to a rule, as Tresor stores it:
/// `{id, plugin_id, config, failure_policy?}`.
///
/// Provider-installed downstreams carry their request-shaping plugins here. The
/// daemon runs them after automatic format translation and before matched
/// rules, and deliberately does not resolve `plugin_id` on save: a downstream
/// may be saved before its plugin package is installed, and an unloadable
/// binding degrades to a per-request warning rather than a failed save.
///
/// Treat this as read-mostly. [Downstream.toJson] deliberately omits it, because
/// `PUT /api/downstreams/{id}` treats `plugins` as a pointer: sending `[]`
/// clears the provider's bindings. Write it only through an explicit payload.
class DownstreamPlugin {
  /// Stable step identity. Preserved verbatim; the daemon generates one when a
  /// binding arrives without it.
  final String? id;
  final String pluginId;

  /// Plugin configuration, validated against the package's `config_schema`.
  final Map<String, dynamic> config;

  /// `fail_closed`, or `null` for the daemon default.
  final String? failurePolicy;

  const DownstreamPlugin({
    this.id,
    required this.pluginId,
    this.config = const {},
    this.failurePolicy,
  });

  /// Lenient decode: a binding that cannot be represented is dropped rather
  /// than poisoning the rest of the downstream.
  static DownstreamPlugin? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final pluginId = raw['plugin_id'];
    if (pluginId is! String || pluginId.isEmpty) return null;
    final id = raw['id'];
    final config = raw['config'];
    final policy = raw['failure_policy'];
    return DownstreamPlugin(
      id: id is String && id.isNotEmpty ? id : null,
      pluginId: pluginId,
      config: config is Map
          ? config.map((key, value) => MapEntry(key.toString(), value))
          : const {},
      failurePolicy: policy == 'fail_closed' ? 'fail_closed' : null,
    );
  }

  /// Wire form, exactly what the daemon accepts.
  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'plugin_id': pluginId,
    'config': config,
    if (failurePolicy != null) 'failure_policy': failurePolicy,
  };

  @override
  bool operator ==(Object other) =>
      other is DownstreamPlugin &&
      other.id == id &&
      other.pluginId == pluginId &&
      other.failurePolicy == failurePolicy &&
      _canonicalEncode(other.config) == _canonicalEncode(config);

  @override
  int get hashCode =>
      Object.hash(id, pluginId, failurePolicy, _canonicalEncode(config));
}

/// Key-order-independent JSON, so a config rebuilt from the daemon compares
/// equal to the same config authored elsewhere.
String _canonicalEncode(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${_canonicalEncode(value[key])}').join(',')}}';
  }
  if (value is List) return '[${value.map(_canonicalEncode).join(',')}]';
  return jsonEncode(value);
}

/// Represents a downstream LLM provider configured in Tresor.
@JsonSerializable()
class Downstream {
  final String id;
  final String name;
  @JsonKey(name: 'base_url')
  final String baseUrl;
  @JsonKey(includeFromJson: false, includeToJson: false)
  String? get apiKey => auth?.apiKey;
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

  /// Plugins bound to this downstream (provider profiles use them to shape a
  /// provider's requests). Excluded from the generated JSON on purpose: the
  /// daemon treats an absent `plugins` key as "keep existing" and an explicit
  /// `[]` as "clear", so only a deliberate payload may write it.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final List<DownstreamPlugin> plugins;

  /// The CDN icon slug the provider recipe declared, when this downstream came
  /// from one ("qwen-color", "ai302-color"). Read-back only: it is set by an
  /// install and follows the recipe on update, never edited in the provider
  /// form, so it is not part of a CRUD payload.
  ///
  /// Empty for a hand-made downstream, whose icon is inferred from its name.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? icon;

  /// The provider's account-management URL ("console"), taken from the recipe
  /// it was installed from: where a user tops up or rotates a key. Read-back
  /// only — the daemon owns it and a profile update follows the recipe, so it
  /// is not part of a CRUD payload. Null for a provider that declares none,
  /// which must show no link rather than a dead one.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final String? console;

  /// Declares how to read this provider's remaining allowance. Read-back only
  /// here: writes go through an explicit `{'quota': …}` patch, because the
  /// daemon treats a non-nil declaration as replace-wholesale and `{}` as
  /// clear. Null means the provider reports no allowance and the UI shows
  /// nothing about it.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final QuotaCfg? quota;

  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  Downstream({
    required this.id,
    required this.name,
    required this.baseUrl,
    String? apiKey,
    DownstreamAuth? auth,
    this.isEnabled = true,
    this.apiFormats = const [],
    this.outputModelIds = const [],
    this.formatUrls = const {},
    this.formatPaths = const {},
    this.plugins = const [],
    this.icon,
    this.console,
    this.quota,
    required this.createdAt,
  }) : auth = auth ?? (apiKey == null ? null : DownstreamAuth.apiKey(apiKey));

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
    // A malformed auth object is a protocol error.
    if (authRaw != null && authRaw is! Map) {
      throw const FormatException('Downstream auth must be an object or null.');
    }
    final auth = authRaw is Map
        ? DownstreamAuth.fromJson(Map<String, dynamic>.from(authRaw))
        : null;
    final pluginsRaw = json['plugins'];
    final plugins = pluginsRaw is List
        ? [for (final item in pluginsRaw) ?DownstreamPlugin.fromJson(item)]
        : const <DownstreamPlugin>[];
    // Pre-icon daemons omit the key (Go `omitempty`), so an absent or blank
    // value is "no declared icon", not an error.
    final iconRaw = json['icon'];
    final icon = iconRaw is String && iconRaw.trim().isNotEmpty
        ? iconRaw.trim()
        : null;
    // Pre-quota daemons omit both keys (Go `omitempty`). A malformed quota
    // block degrades to "no declaration" rather than making the row
    // unreadable — an unreadable allowance must look like an absent one.
    final consoleRaw = json['console'];
    final console = consoleRaw is String && consoleRaw.trim().isNotEmpty
        ? consoleRaw.trim()
        : null;
    final quota = QuotaCfg.fromJsonNullable(json['quota']);
    return Downstream(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      baseUrl: (json['base_url'] as String?) ?? '',
      auth: auth,
      isEnabled: (json['is_enabled'] as bool?) ?? true,
      apiFormats: apiFormats,
      outputModelIds: outputModelIds,
      formatUrls: formatUrls,
      formatPaths: formatPaths,
      plugins: plugins,
      icon: icon,
      console: console,
      quota: quota,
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
    // Match Go omitempty semantics for empty override maps.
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
        other.icon == icon &&
        other.console == console &&
        other.quota == quota &&
        _mapEq(other.formatUrls, formatUrls) &&
        _mapEq(other.formatPaths, formatPaths) &&
        _listEq(other.plugins, plugins);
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
    Object.hashAll(plugins),
    icon,
    console,
    quota,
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
    List<DownstreamPlugin>? plugins,
    String? icon,
    String? console,
    QuotaCfg? quota,
    DateTime? createdAt,
  }) {
    return Downstream(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: clearAuth ? apiKey : apiKey,
      auth: clearAuth
          ? null
          : auth ??
                (apiKey != null ? DownstreamAuth.apiKey(apiKey) : this.auth),
      isEnabled: isEnabled ?? this.isEnabled,
      apiFormats: apiFormats ?? this.apiFormats,
      outputModelIds: outputModelIds ?? this.outputModelIds,
      formatUrls: formatUrls ?? this.formatUrls,
      formatPaths: formatPaths ?? this.formatPaths,
      plugins: plugins ?? this.plugins,
      icon: icon ?? this.icon,
      console: console ?? this.console,
      quota: quota ?? this.quota,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Index-wise list equality for value-typed entries. Order matters: plugin
/// bindings run in sequence, so the same bindings in a different order are a
/// different downstream.
bool _listEq<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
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

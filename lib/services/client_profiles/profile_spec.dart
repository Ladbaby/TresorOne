/// Declarative description of how one client's config files are rewritten.
///
/// A profile used to be ~120 lines of `computeAudit`: resolve files, read each
/// one, pull the current values, build patches, assemble an audit. Every adapter
/// repeated that skeleton and only differed in a table of field writes, so the
/// skeleton lives here once and a client becomes a [ClientProfileSpec] literal.
///
/// What stays out of the spec — and is why [SpecAdapter] is a class rather than a
/// pure data record — are the three things that genuinely differ in control flow:
/// candidate-directory search, refusing to retarget a provider the user already
/// owns, and clients whose files must change together. Those are [resolveFiles],
/// [ProfileGuard] and [CustomAdapter].
library;

import 'dart:convert';
import 'dart:io';

import '../../models/client_profile.dart';
import '../config_edit/env_edit.dart';
import '../config_edit/json_edit.dart';
import '../config_edit/json_splice.dart';
import '../config_edit/toml_edit.dart';
import '../config_edit/yaml_top_edit.dart';
import 'client_adapter.dart';

/// One candidate directory for a client's config.
///
/// Declarative so a spec can be a `const` value: a closure would make every spec
/// non-const, and then `const ClaudeCodeAdapter()` would stop compiling for no
/// benefit. The set of probes here covers every client shipped today.
sealed class DirProbe {
  const DirProbe();

  /// The directory this probe names, or null when the environment does not
  /// provide it (an unset variable, no `%APPDATA%` off Windows).
  String? resolve(HostPaths host);

  /// True when the directory is shared with unrelated software.
  ///
  /// The "this directory has files, so the tool is installed" heuristic only
  /// holds for a dedicated directory. A config that lives straight in `$HOME`
  /// makes that check meaningless — every machine has files there — so a shared
  /// directory must be judged by the config file itself.
  bool get isShared => false;
}

/// `$<name>` relocates the whole config directory.
final class EnvDirProbe extends DirProbe {
  final String name;
  const EnvDirProbe(this.name);

  @override
  String? resolve(HostPaths host) => host.envDir(name);
}

/// `<home>/<sub>` — `sub` may be empty for tools that write into the home
/// directory itself.
final class HomeProbe extends DirProbe {
  final String sub;
  const HomeProbe(this.sub);

  /// An empty [sub] means the config sits in `$HOME` among unrelated files.
  @override
  bool get isShared => sub.isEmpty;

  @override
  String? resolve(HostPaths host) =>
      ClientProfileAdapter.joinConfigPath(host.home, sub);
}

/// `<%APPDATA%>/<sub>`, only meaningful on Windows.
final class AppDataProbe extends DirProbe {
  final String sub;
  const AppDataProbe(this.sub);

  @override
  String? resolve(HostPaths host) {
    final appData = host.appData;
    if (appData == null) return null;
    return ClientProfileAdapter.joinConfigPath(appData, sub);
  }
}

/// `<$XDG_CONFIG_HOME or ~/.config>/<sub>`.
final class ConfigHomeProbe extends DirProbe {
  final String sub;
  const ConfigHomeProbe(this.sub);

  @override
  String? resolve(HostPaths host) =>
      ClientProfileAdapter.joinConfigPath(host.configHome, sub);
}

/// One file inside the resolved directory.
class FileSpec {
  /// Path relative to the client's config directory.
  final String name;
  final ConfigFileFormat format;
  final String role;

  /// True when a revert may delete the file because we created it.
  final bool mayBeCreated;

  const FileSpec(
    this.name,
    this.format,
    this.role, {
    this.mayBeCreated = false,
  });
}

/// The gateway value a field receives.
///
/// The point of this type: `baseUrl` vs `v1Url` becomes a visible choice at the
/// definition site instead of an implicit one buried in an adapter body.
sealed class FieldValue {
  const FieldValue();

  /// The value to write, or null when [target] cannot supply it.
  String? resolve(ClientTarget target, String providerId);
}

/// A literal that never depends on the gateway.
final class Literal extends FieldValue {
  final String value;
  const Literal(this.value);

  @override
  String? resolve(ClientTarget target, String providerId) => value;
}

/// The gateway root, e.g. `http://127.0.0.1:11510` (no trailing `/v1`).
final class BaseUrl extends FieldValue {
  const BaseUrl();

  @override
  String? resolve(ClientTarget target, String providerId) => target.baseUrl;
}

/// The OpenAI-compatible root, e.g. `http://127.0.0.1:11510/v1`.
final class V1Url extends FieldValue {
  const V1Url();

  @override
  String? resolve(ClientTarget target, String providerId) => target.v1Url;
}

/// A `proxy_api_keys` entry.
final class ApiKey extends FieldValue {
  const ApiKey();

  @override
  String? resolve(ClientTarget target, String providerId) => target.apiKey;
}

/// The bare aliased model name.
final class ModelName extends FieldValue {
  const ModelName();

  @override
  String? resolve(ClientTarget target, String providerId) => target.model;
}

/// `<provider>/<model>`, the form most tools use to name a custom provider's
/// model.
final class ProviderModelId extends FieldValue {
  const ProviderModelId();

  @override
  String? resolve(ClientTarget target, String providerId) =>
      '$providerId/${target.model}';
}

/// Just the provider key, for a field that names which provider to use.
///
/// Resolves through [providerId] rather than a literal so a spec can adopt a
/// provider entry the user already has (see
/// `ClientProfileSpec.adoptProviderEndpoint`).
final class ProviderKey extends FieldValue {
  const ProviderKey();

  @override
  String? resolve(ClientTarget target, String providerId) => providerId;
}

/// The absence of a value: a field described by this is removed on apply.
///
/// Distinct from a `FieldValue` that happens to resolve null for one target: a
/// `NoValue` field is an eviction, so its patch always carries a null desired
/// value and the writer deletes the key.
final class NoValue extends FieldValue {
  const NoValue();

  @override
  String? resolve(ClientTarget target, String providerId) => null;
}

/// Claude Code's `opus` and `sonnet` tiers, which run the main model.
final class ClaudeMainTier extends FieldValue {
  const ClaudeMainTier();

  @override
  String? resolve(ClientTarget target, String providerId) => target.model;
}

/// Claude Code's `haiku` tier.
///
/// Follows the newest Haiku served beside the chosen model, so small tasks stay
/// on the same vendor instead of being answered by the main model. Null — the
/// variable left unset — when the chosen model is no Claude model, is a Haiku
/// already, or no Haiku is known. Mirrors magpie's `claudeLight`.
final class ClaudeHaikuTier extends FieldValue {
  const ClaudeHaikuTier();

  @override
  String? resolve(ClientTarget target, String providerId) =>
      claudeLight(target.model, target.catalog);
}

/// Claude Code's `fable` tier.
///
/// Null unless the chosen model is itself a Fable model. Writing the main model
/// here makes Claude Code treat it *as* Fable, which demands usage credits on a
/// Pro sign-in and refuses to run another vendor's model at all. Mirrors
/// magpie's `follow`.
final class ClaudeFableTier extends FieldValue {
  const ClaudeFableTier();

  @override
  String? resolve(ClientTarget target, String providerId) {
    final name = _claudeName(target.model);
    return name.startsWith('claude-fable-') ? target.model : null;
  }
}

/// The newest Haiku served beside [main], or null.
///
/// "Beside" means the same provider prefix (`openrouter/anthropic/claude-…`) or
/// the same vendor infix (`group-auto-claude-…`), so the light tier never
/// crosses vendors. Of several names, an undated id wins, then the shorter one.
String? claudeLight(String main, List<String> catalog) {
  final ref = main.endsWith('[1m]') ? main.substring(0, main.length - 4) : main;
  var i = ref.indexOf('/claude-');
  final infix = ref.indexOf('-claude-');
  if (i < 0 || (infix >= 0 && infix < i)) i = infix;
  if (i < 0 || ref.substring(i).contains('haiku')) return null;
  if (catalog.isEmpty) return null;

  final prefix = '${ref.substring(0, i + 1)}claude-haiku-';
  String best = '';
  for (final id in catalog) {
    if (!id.startsWith(prefix)) continue;
    final u = _undated(id);
    final b = _undated(best);
    if (best.isEmpty ||
        u.compareTo(b) > 0 ||
        (u == b && id.length < best.length)) {
      best = id;
    }
  }
  return best.isEmpty ? null : best;
}

/// [id] without a trailing `-YYYYMMDD` date.
String _undated(String id) {
  final k = id.lastIndexOf('-');
  if (k < 0 || id.length - k != 9) return id;
  final tail = id.substring(k + 1);
  if (tail.isEmpty || tail.replaceAll(RegExp(r'[0-9]'), '').isNotEmpty) {
    return id;
  }
  return id.substring(0, k);
}

/// The catalog name of [model], dropping an effort suffix (`:high`) and a
/// `[1m]` marker.
String _claudeName(String model) {
  var name = model;
  final bracket = name.indexOf('[');
  if (bracket > 0) name = name.substring(0, bracket);
  final colon = name.indexOf(':');
  if (colon > 0) name = name.substring(0, colon);
  return name;
}

/// `<prefix>/<model>` for a prefix that is not the provider id (Aider's
/// `openai/`, Cursor's display id).
final class PrefixedValue extends FieldValue {
  final String prefix;
  const PrefixedValue(this.prefix);

  @override
  String? resolve(ClientTarget target, String providerId) =>
      '$prefix${target.model}';
}

/// A field whose document uses a shape the editor refuses to rewrite.
///
/// Reading it as "absent" would be a lie with consequences: the field would look
/// unset and the writer would then splice into a file whose structure we did not
/// understand. Throwing forces the audit to block instead.
class FieldRejected implements Exception {
  final ClientIssueKind kind;
  final String? detail;
  const FieldRejected(this.kind, {this.detail});

  @override
  String toString() =>
      'FieldRejected($kind${detail == null ? '' : ': $detail'})';
}

/// One writable location in one of the client's files.
sealed class ProfileField {
  /// [ClientFile.role] this field belongs to.
  final String role;

  const ProfileField(this.role);

  /// Stash key, minus the `"<clientId>."` prefix.
  String get fieldKeySuffix;

  /// The value currently on disk, in the form used for display, drift detection
  /// and the "already in sync" comparison. Null when absent.
  String? read(String text);

  /// The patch that moves [current] to this field's gateway value, or null when
  /// nothing would change.
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  });

  /// A process environment variable this field's value is normally read from.
  ///
  /// Claude Code honours `ANTHROPIC_BASE_URL` and friends from its own
  /// environment, so a user can be fully wired on Tresor without a single line
  /// in `settings.json`. When the variable already holds this field's value,
  /// writing the file changes nothing about where the tool connects, and
  /// reporting it as pending would be misleading.
  String? get envVar => null;
}

/// A JSON object we own at a path whose segments may depend on the model.
///
/// Cline keys its provider entry by the model id (`providers.tresor-<model>`)
/// and writes several nested values inside it, so the field owns the whole
/// subtree: [build] returns the object to write, and a revert restores whatever
/// was there or removes the key when it was absent.
///
/// Unlike [JsonField] (one scalar per field), this is the shape for a block of
/// config that must arrive together — writing half of it would leave the tool
/// pointing at a provider with no model.
final class JsonObjectField extends ProfileField {
  /// Static path segments.
  final List<String> path;

  /// Path segments resolved from the target, appended after [path].
  final List<FieldValue> pathFrom;

  /// Builds the object to write, keys in insertion order.
  final Map<String, Object?> Function(ClientTarget target, String providerId)
  build;

  const JsonObjectField(
    super.role, {
    required this.path,
    required this.build,
    this.pathFrom = const [],
  });

  /// Full path for [target].
  List<String> pathFor(ClientTarget target, String providerId) => [
    ...path,
    for (final segment in pathFrom) segment.resolve(target, providerId) ?? '',
  ];

  @override
  String get fieldKeySuffix => path.join('.');

  /// A one-line summary of the object at [path], or null when absent.
  ///
  /// The value itself is rebuilt from the target in [patch], which is what
  /// decides whether a write is needed; this only feeds the "current" column.
  @override
  String? read(String text) {
    // Nothing of ours is in an empty file yet.
    if (ClientProfileAdapter.isBlankConfig(text)) return null;
    try {
      final raw = readJsonPath(text, path);
      if (raw is! Map) return null;
      return _describe({
        for (final e in raw.entries) e.key.toString(): e.value,
      });
    } on JsonParseException {
      throw FieldRejected(
        ClientIssueKind.fileUnparseable,
        detail: 'unreadable JSON at ${path.join('.')}',
      );
    }
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final full = pathFor(target, providerId);
    final desired = build(target, providerId);
    final onDisk = _readObjectAt(sourceText, full);
    if (onDisk != null && _sameJson(onDisk, desired)) return null;

    return JsonObjectPatch(
      path: full,
      value: desired,
      fieldKey: '$clientId.${full.join('.')}',
      currentValue: current,
      desiredValue: _describe(desired),
      createdParent: onDisk == null && !_parentExists(sourceText, full),
      fileRole: role,
    );
  }

  /// The object at [path] in [text], or null when absent or not an object.
  Map<String, Object?>? _readObjectAt(String text, List<String> path) {
    if (ClientProfileAdapter.isBlankConfig(text)) return null;
    try {
      final raw = readJsonPath(text, path);
      if (raw is! Map) return null;
      return {for (final e in raw.entries) e.key.toString(): e.value};
    } on JsonParseException {
      throw FieldRejected(
        ClientIssueKind.fileUnparseable,
        detail: 'unreadable JSON at ${path.join('.')}',
      );
    }
  }

  /// True when [path]'s parent object already exists, so a revert may keep it.
  bool _parentExists(String text, List<String> path) {
    if (path.length < 2) return true;
    try {
      return readJsonPath(text, path.sublist(0, path.length - 1)) is Map;
    } on JsonParseException {
      return false;
    }
  }

  /// True when [a] and [b] carry the same JSON structurally.
  static bool _sameJson(Object? a, Object? b) {
    try {
      return jsonEncode(_sortKeys(a)) == jsonEncode(_sortKeys(b));
    } on JsonUnsupportedObjectError {
      return false;
    }
  }

  /// Deep copy with map keys sorted, so key order alone is not a difference.
  static Object? _sortKeys(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return {for (final k in keys) k: _sortKeys(value[k])};
    }
    if (value is List) return [for (final e in value) _sortKeys(e)];
    return value;
  }

  /// One-line summary for the diff header.
  static String _describe(Map<String, Object?> value) => value.entries
      .map(
        (e) => '${e.key}=${e.value is Map || e.value is List ? '…' : e.value}',
      )
      .join(' ');
}

/// A scalar at a dotted path in a JSON/JSONC document.
final class JsonField extends ProfileField {
  final List<String> path;
  final FieldValue value;

  @override
  final String? envVar;

  const JsonField(super.role, this.path, this.value, {this.envVar});

  @override
  String get fieldKeySuffix => path.join('.');

  @override
  String? read(String text) {
    final raw = readJsonPath(text, path);
    if (raw == null) return null;
    if (raw is List) return raw.map((e) => '$e').join(',');
    return '$raw';
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final desired = value.resolve(target, providerId);
    if (current == desired) return null;
    return JsonValuePatch(
      path: path,
      fieldKey: '$clientId.${path.join('.')}',
      currentValue: current,
      desiredValue: desired,
      createdParent: !jsonParentExists(sourceText, path),
      jsonValue: desired,
      fileRole: role,
    );
  }
}

/// A JSON array we append one element to, keeping the user's other entries.
///
/// Zed's `available_models` is a list. Writing it as a string silently does
/// nothing, and replacing the whole list would drop the user's own models, so the
/// patch splices an element in and stashes the original list.
final class JsonListInsertField extends ProfileField {
  final List<String> path;

  /// Insert `"<provider>/<model>"` instead of the bare model name.
  final bool prefixed;

  const JsonListInsertField(super.role, this.path, {this.prefixed = false});

  @override
  String get fieldKeySuffix => path.join('.');

  @override
  String? read(String text) {
    final raw = readJsonPath(text, path);
    if (raw == null) return null;
    if (raw is List) return raw.map((e) => '$e').join(',');
    return '$raw';
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final entry = prefixed ? '$providerId/${target.model}' : target.model;
    final existing = (current == null || current.isEmpty)
        ? const <String>[]
        : current.split(',').where((e) => e.isNotEmpty).toList();
    if (existing.contains(entry)) return null;
    // Drop a stale plain provider-id entry so the list settles after one apply
    // instead of growing every time the model changes.
    final kept = existing.where((e) => e != providerId).toList();
    final desired = [...kept, entry];
    return JsonValuePatch(
      path: path,
      fieldKey: '$clientId.${path.join('.')}',
      currentValue: current,
      desiredValue: desired.join(','),
      createdParent: !jsonParentExists(sourceText, path),
      jsonValue: desired,
      fileRole: role,
    );
  }
}

/// A TOML `table.key` scalar. Empty [table] means top level.
final class TomlField extends ProfileField {
  final String table;
  final String key;
  final FieldValue value;

  const TomlField(super.role, this.table, this.key, this.value);

  @override
  String get fieldKeySuffix => '$table.$key';

  @override
  String? read(String text) {
    try {
      final raw = readTomlValue(text, table, key);
      if (raw == null) return null;
      return tomlUnquote(raw) ?? raw;
    } on TomlEditException catch (e) {
      throw FieldRejected(
        ClientIssueKind.fileUnparseable,
        detail: 'config.toml: $e',
      );
    }
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final desired = value.resolve(target, providerId);
    if (current == desired) return null;
    return TomlValuePatch(
      table: table,
      key: key,
      fieldKey: '$clientId.$table.$key',
      currentValue: current,
      desiredValue: desired,
      desiredLiteral: desired == null ? null : tomlString(desired),
      createdParent: tableCreatedByUs(sourceText, table),
      fileRole: role,
    );
  }
}

/// The target a read uses before any model is known.
const _emptyTarget = ClientTarget(baseUrl: '', apiKey: '', model: '');

/// One element of a JSON array that we own, identified by [identityKey].
///
/// Copilot's `providers[]` and Cline's `apiConfigs[]` name a provider as an
/// object in a list. [baseUrlKey] and [apiKeyKey] receive the gateway's values;
/// the rest come from [literalEntries], string-valued.
final class JsonArrayItemField extends ProfileField {
  /// Path to the array, e.g. `['providers']`.
  final List<String> path;

  /// Member that marks the element as ours, and its value.
  final String identityKey;
  final String identityValue;

  /// True when the identity is the target's model id rather than a fixed name.
  ///
  /// Droid keys one element per model on the model id itself, so the element we
  /// own moves when the user picks a different model.
  final bool identityFromModel;

  /// Key receiving `target.model` as the display name, when the tool shows one.
  final String? displayNameKey;

  /// String-valued body keys, written as JSON strings.
  final List<(String, String)> literalEntries;

  /// Key receiving `target.v1Url`.
  final String? baseUrlKey;

  /// Key receiving `target.apiKey`.
  final String? apiKeyKey;

  const JsonArrayItemField(
    super.role, {
    required this.path,
    required this.identityKey,
    required this.identityValue,
    this.identityFromModel = false,
    this.displayNameKey,
    this.literalEntries = const [],
    this.baseUrlKey,
    this.apiKeyKey,
  });

  @override
  String get fieldKeySuffix => path.join('.');

  /// The identity value for [target].
  String identityFor(ClientTarget target) =>
      identityFromModel ? target.model : identityValue;

  Map<String, Object?> itemFor(ClientTarget target) => {
    identityKey: identityFor(target),
    for (final (k, v) in literalEntries)
      if (k != baseUrlKey && k != apiKeyKey && k != identityKey) k: v,
    ?baseUrlKey: target.v1Url,
    ?apiKeyKey: target.apiKey,
    ?displayNameKey: target.model,
  };

  @override
  String? read(String text) {
    // An empty file is editable, not corrupt: nothing of ours is in it yet.
    if (ClientProfileAdapter.isBlankConfig(text)) return null;
    try {
      final span = jsonArrayItemSpan(
        text,
        path,
        identityKey,
        identityFor(_emptyTarget),
      );
      return span == null ? null : identityValue;
    } on JsonParseException catch (e) {
      throw FieldRejected(ClientIssueKind.fileUnparseable, detail: e.message);
    }
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final item = itemFor(target);
    final identity = identityFor(target);
    final existing = ClientProfileAdapter.isBlankConfig(sourceText)
        ? null
        : jsonArrayItemSpan(sourceText, path, identityKey, identity);
    // Compare the element's own text so a stale baseUrl or key still rewrites.
    final literal = jsonEncode(item);
    if (existing != null &&
        _normalize(sourceText.substring(existing.start, existing.end)) ==
            _normalize(literal)) {
      return null;
    }
    final display = '${item[identityKey]} ${item[baseUrlKey] ?? ''}'.trim();
    return JsonArrayItemPatch(
      path: path,
      identityKey: identityKey,
      identityValue: identity,
      item: item,
      fieldKey: '$clientId.${path.join('.')}',
      currentValue: current,
      desiredValue: display,
      fileRole: role,
    );
  }

  /// Whitespace-insensitive comparison of two JSON literals, so a reformatted
  /// but equivalent element does not trigger a pointless rewrite.
  static String _normalize(String text) {
    try {
      return jsonEncode(jsonDecode(text));
    } on FormatException {
      return text;
    }
  }
}

/// A whole TOML block we own, identified by [identityKey] taking [identity].
///
/// Used for clients that describe a provider as a block — Vibe's
/// `[[providers]]`, Kimi's `[providers.tresor]` and `[models."tresor/<m>"]` —
/// rather than as scattered scalars. The block is rewritten as a unit.
///
/// Model-specific parts are [FieldValue]s resolved against the target at apply
/// time, which is what keeps a spec a `const` literal even though the model id
/// is only known when the user applies.
final class TomlBlockField extends ProfileField {
  /// Static header segments, e.g. `['providers', 'tresor']`.
  final List<String> segments;

  /// One more segment, appended after [segments], resolved from the target
  /// (Kimi's `models."tresor/<m>"`). Null for none.
  final FieldValue? modelSegment;

  /// True for `[[...]]`, false for `[...]`.
  final bool isArray;

  /// The key whose value marks the block as ours.
  final String identityKey;

  /// Value of [identityKey] on the block we own.
  final FieldValue identity;

  /// Static body entries as plain strings, quoted with [tomlString] on write.
  ///
  /// Plain strings keep the spec `const`: [tomlString] is a function, so a
  /// pre-quoted literal could not be written in a `const` list.
  final List<(String, String)> literalEntries;

  /// Entry receiving `target.v1Url`.
  final String? baseUrlKey;

  /// Entry receiving `target.apiKey` as a string.
  final String? apiKeyKey;

  /// Entry receiving `Bearer <target.apiKey>` in an inline table, the shape
  /// Vibe uses for `extra_headers = { Authorization = "Bearer …" }`.
  final String? bearerHeaderKey;

  /// Entry receiving `target.model`.
  final String? modelKey;

  /// Entry receiving `<providerId>/<target.model>`.
  final String? aliasKey;

  const TomlBlockField(
    super.role, {
    required this.segments,
    required this.identityKey,
    required this.identity,
    this.modelSegment,
    this.literalEntries = const [],
    this.baseUrlKey,
    this.apiKeyKey,
    this.bearerHeaderKey,
    this.modelKey,
    this.aliasKey,
    this.isArray = false,
  });

  /// Header segments with the model-specific one appended, resolved.
  List<String> segmentsFor(ClientTarget target, String providerId) => [
    ...segments,
    if (modelSegment != null) modelSegment!.resolve(target, providerId) ?? '',
  ];

  /// Header as [scanToml] normalizes it.
  String keyFor(ClientTarget target, String providerId) =>
      segmentsFor(target, providerId).join('.');

  /// Identity value for [target].
  String identityFor(ClientTarget target, String providerId) =>
      identity.resolve(target, providerId) ?? '';

  /// Body entries for [target], in write order.
  List<(String, String)> entriesFor(ClientTarget target, String providerId) => [
    for (final (k, v) in literalEntries) (k, tomlString(v)),
    if (baseUrlKey != null) (baseUrlKey!, tomlString(target.v1Url)),
    if (apiKeyKey != null) (apiKeyKey!, tomlString(target.apiKey)),
    if (bearerHeaderKey != null)
      (
        bearerHeaderKey!,
        tomlInlineTable({
          'Authorization': tomlString('Bearer ${target.apiKey}'),
        }),
      ),
    if (modelKey != null) (modelKey!, tomlString(target.model)),
    if (aliasKey != null)
      (aliasKey!, tomlString('$providerId/${target.model}')),
    // The identity entry is written last so a caller cannot accidentally
    // override it with a literal above.
    (identityKey, tomlString(identityFor(target, providerId))),
  ];

  /// Body entries of the block for [target] in [text], keyed.
  Map<String, String> _readBody(
    String text,
    ClientTarget target,
    String providerId,
  ) {
    final key = keyFor(target, providerId);
    final scanned = scanToml(text);
    for (final block in scanned.blocks) {
      if (block.key != key || block.isArray != isArray) continue;
      final body = <String, String>{};
      for (final e in scanned.entries) {
        if (e.table != key) continue;
        if (e.lineStart < block.headerStart || e.lineStart >= block.bodyEnd) {
          continue;
        }
        body[e.key] = text.substring(e.valueStart, e.valueEnd).trim();
      }
      return body;
    }
    return const {};
  }

  @override
  String get fieldKeySuffix => segments.join('.');

  /// The identity value already on disk, or null.
  ///
  /// Returns null without a target, because the block's header can depend on
  /// the model. That only affects the "current value" shown in the UI: whether a
  /// write is needed is decided by [patch], which does have a target.
  @override
  String? read(String text) {
    try {
      for (final block in scanToml(text).blocks) {
        if (block.key != segments.join('.') || block.isArray != isArray) {
          continue;
        }
        for (final e in blockEntries(text, block)) {
          if (e.$1 != identityKey) continue;
          return e.$2;
        }
      }
      return null;
    } on TomlEditException catch (e) {
      throw FieldRejected(
        ClientIssueKind.fileUnparseable,
        detail: 'config.toml: $e',
      );
    }
  }

  /// The `(key, unquoted value)` pairs of one scanned block.
  List<(String, String)> blockEntries(String text, TomlBlock block) {
    final scanned = scanToml(text);
    return [
      for (final e in scanned.entries)
        if (e.table == block.key &&
            e.lineStart >= block.headerStart &&
            e.lineStart < block.bodyEnd)
          (
            e.key,
            tomlUnquote(text.substring(e.valueStart, e.valueEnd)) ??
                text.substring(e.valueStart, e.valueEnd).trim(),
          ),
    ];
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final entries = entriesFor(target, providerId);
    final wanted = {for (final (k, v) in entries) k: v};
    final onDisk = _readBody(sourceText, target, providerId);
    final identityNow = tomlString(identityFor(target, providerId));
    final inSync =
        onDisk.length == wanted.length &&
        wanted.entries.every((kv) => onDisk[kv.key] == kv.value);
    if (inSync) return null;

    // Show gateway values in the diff; the identity is implied by the header.
    final display = entries
        .map((e) => '${e.$1}=${tomlUnquote(e.$2) ?? e.$2}')
        .join(' ');
    return TomlBlockPatch(
      segments: segmentsFor(target, providerId),
      isArray: isArray,
      identityKey: identityKey,
      identityValue: tomlUnquote(identityNow) ?? identityNow,
      entries: entries,
      fieldKey: '$clientId.${keyFor(target, providerId)}',
      currentValue: current,
      desiredValue: display,
      fileRole: role,
    );
  }
}

/// A top-level YAML scalar.
final class YamlField extends ProfileField {
  final String key;
  final FieldValue value;

  const YamlField(super.role, this.key, this.value);

  @override
  String get fieldKeySuffix => key;

  @override
  String? read(String text) {
    try {
      return readYamlTop(text, key);
    } on YamlEditException {
      // A nested block under a key we must replace as a scalar: flattening it
      // would destroy the user's structure.
      throw FieldRejected(ClientIssueKind.nestedYamlBlock, detail: key);
    }
  }

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final desired = value.resolve(target, providerId);
    if (current == desired) return null;
    return YamlValuePatch(
      key: key,
      fieldKey: '$clientId.$key',
      currentValue: current,
      desiredValue: desired,
      fileRole: role,
    );
  }
}

/// A dotenv `KEY=value` line.
final class EnvField extends ProfileField {
  final String key;
  final FieldValue value;

  const EnvField(super.role, this.key, this.value);

  @override
  String get fieldKeySuffix => key;

  @override
  String? read(String text) => readEnvValue(text, key);

  @override
  ConfigPatch? patch({
    required String? current,
    required ClientTarget target,
    required String providerId,
    required String sourceText,
    required String clientId,
  }) {
    final desired = value.resolve(target, providerId);
    if (current == desired) return null;
    return EnvValuePatch(
      key: key,
      fieldKey: '$clientId.$key',
      currentValue: current,
      desiredValue: desired,
      fileRole: role,
    );
  }
}

/// Where a guard reads the user's current provider selection.
class ProfileGuard {
  final ProfileGuardKind kind;

  /// The file carrying the evidence.
  final String role;

  /// Path to the selection: a JSON path, or `[table, key]` for TOML.
  final List<String> path;

  /// The value that means "this is ours".
  final String ours;

  /// Format the evidence lives in.
  final ConfigFileFormat format;

  const ProfileGuard({
    required this.kind,
    required this.role,
    required this.path,
    required this.ours,
    this.format = ConfigFileFormat.json,
  });
}

enum ProfileGuardKind {
  /// The tool's provider selection already points somewhere else: Codex binds
  /// saved threads to their creating provider, so retargeting one silently
  /// breaks resuming them.
  foreignSelection,

  /// The provider block exists but no stash proves we created it, so it is the
  /// user's own endpoint (Zed).
  unownedProviderBlock,
}

/// One client, described declaratively.
class ClientProfileSpec {
  /// Stable wire id; also the stash key prefix.
  final String id;

  /// Product name shown in the UI. Never localized.
  final String displayName;

  /// Executables probed on PATH and in the Windows GUI install dirs.
  final List<String> binNames;

  /// When true, a PATH hit whose binary belongs to a code editor does not
  /// count — the editor ships a launcher under the tool's name but is not the
  /// tool. See `isEditorLauncher`.
  final bool binNotEditorLauncher;

  /// Directory entries that do not prove installation (sign-in state, caches).
  final Set<String> credentialOnlyFiles;

  /// False when the endpoint cannot be configured by writing a file.
  final bool supportsEndpoint;

  /// Bundled glyph a row shows when no brand icon resolves.
  final IconKind icon;

  /// Simple Icons slug for the brand mark (`claude`, `googlegemini`), or null
  /// when the project has no entry. The row fetches it at runtime and falls back
  /// to [icon] — a slug is only a request, never an assumption.
  final String? iconSlug;

  /// Provider identifier written into paths and model ids.
  final String providerId;

  /// Candidate config directories in priority order.
  final List<DirProbe> dirs;

  /// Files inside the chosen directory. Most clients have one; Gemini CLI has
  /// two, which is why this lives on the spec rather than being hardcoded.
  final List<FileSpec> files;

  /// Every location this client needs written, in write order.
  final List<ProfileField> fields;

  /// Optional refusal rule.
  final ProfileGuard? guard;

  /// When true, an existing provider entry already pointing at this gateway is
  /// adopted instead of a second one being added.
  ///
  /// Pi's `models.json` keys providers by name, and a user's may say `Tresor`
  /// rather than `tresor`. Writing a fresh `tresor` beside it would leave two
  /// providers on one endpoint and move the user off their own model catalog;
  /// adopting the name updates the entry they already have.
  final bool adoptProviderEndpoint;

  const ClientProfileSpec({
    required this.id,
    required this.displayName,
    required this.binNames,
    required this.dirs,
    required this.files,
    required this.fields,
    this.credentialOnlyFiles = const {'auth.json', '.credentials.json'},
    this.binNotEditorLauncher = false,
    this.adoptProviderEndpoint = false,
    this.supportsEndpoint = true,
    this.icon = IconKind.code,
    this.iconSlug,
    this.providerId = 'tresor',
    this.guard,
  });

  /// The role used for stash entries written before `fileRole` existed.
  String get primaryRole => fields.isEmpty ? 'config' : fields.first.role;
}

/// A [ClientProfileAdapter] driven entirely by a [ClientProfileSpec].
///
/// The generic `computeAudit` lives here, once. A client whose control flow does
/// not fit the field table (Gemini CLI's two files that must change together)
/// extends [CustomAdapter] instead.
class SpecAdapter extends ClientProfileAdapter {
  final ClientProfileSpec spec;

  const SpecAdapter(this.spec);

  @override
  String get id => spec.id;

  @override
  String get displayName => spec.displayName;

  @override
  List<String> get binNames => spec.binNames;

  @override
  bool get binNotEditorLauncher => spec.binNotEditorLauncher;

  @override
  Set<String> get credentialOnlyFiles => spec.credentialOnlyFiles;

  @override
  bool get supportsEndpoint => spec.supportsEndpoint;

  @override
  IconKind get icon => spec.icon;

  @override
  String? get iconSlug => spec.iconSlug;

  @override
  String get auditPrimaryRole => spec.primaryRole;

  /// Resolves the config directory, then the files inside it.
  ///
  /// The first candidate that already holds one of our files wins; when none
  /// does, the first candidate is the create target. Config directories are never
  /// invented for a tool the user has not run — `main.dart`/apply already gate on
  /// installation, and `mayBeCreated` marks the files we are allowed to add.
  @override
  List<ClientFile> resolveFiles(HostPaths host) {
    // Keep probe and directory paired: skipping an unresolved probe must not
    // shift the index, or the shared-directory flag lands on the wrong file.
    final resolved = <(DirProbe, String)>[
      for (final probe in spec.dirs)
        if (probe.resolve(host) case final dir?) (probe, dir),
    ];
    var chosenIndex = resolved.indexWhere(
      (pair) => spec.files.any(
        (f) => ClientProfileAdapter.readText(
          ClientProfileAdapter.joinConfigPath(pair.$2, f.name),
        ).isNotEmpty,
      ),
    );
    if (chosenIndex < 0) chosenIndex = resolved.isEmpty ? -1 : 0;
    final chosen = chosenIndex < 0 ? '' : resolved[chosenIndex].$2;
    final shared = chosenIndex >= 0 && resolved[chosenIndex].$1.isShared;
    return [
      for (final file in spec.files)
        ClientFile(
          path: ClientProfileAdapter.joinConfigPath(chosen, file.name),
          format: file.format,
          role: file.role,
          mayBeCreated: file.mayBeCreated,
          sharedDir: shared,
        ),
    ];
  }

  @override
  ClientAudit computeAudit({
    required HostPaths host,
    required ClientTarget? target,
    required ClientApplyRecord? applied,
    required Map<String, StashEntry> stash,
  }) {
    final files = resolveFiles(host);
    final installed = isInstalled(host);

    // Read each file once: the same text feeds both the current-value read and
    // the `createdParent` derivation, so the two cannot disagree.
    final texts = <String, String>{
      for (final file in files)
        file.role: ClientProfileAdapter.readText(file.path),
    };
    // The provider key to write. Normally the spec's, but a client whose entry
    // already points at this gateway under another name keeps that name, so the
    // audit updates one block instead of adding a second.
    final providerId = spec.adoptProviderEndpoint && target != null
        ? _adoptProvider(texts, target) ?? spec.providerId
        : spec.providerId;
    // A file present but empty still counts as existing: it is ours to fill.
    final exists = files.any(
      (f) =>
          ClientProfileAdapter.readText(f.path).isNotEmpty ||
          File(f.path).existsSync(),
    );
    // YAML-top and dotenv have no whole-document parse: their editors work line
    // by line and report trouble through exceptions at read time instead.
    final parseOk = files
        .where(
          (f) =>
              f.format != ConfigFileFormat.yamlTop &&
              f.format != ConfigFileFormat.dotenv,
        )
        .every(
          (f) =>
              ClientProfileAdapter.isBlankConfig(texts[f.role] ?? '') ||
              ClientProfileAdapter.parses(f.path, f.format),
        );

    final current = <String, String>{};
    ClientIssue? rejected;
    if (parseOk) {
      for (final field in spec.fields) {
        try {
          final value = field.read(texts[field.role] ?? '');
          if (value != null) current[field.fieldKeySuffix] = value;
        } on FieldRejected catch (e) {
          // One unreadable field blocks the whole client: its patches would be
          // spliced into a document we just admitted we do not understand.
          rejected = ClientIssue(e.kind, detail: e.detail);
          break;
        }
      }
    }

    final issues = <ClientIssue>[
      ...baseIssues(installed: installed, parseOk: parseOk, target: target),
      ?rejected,
      ?_guardIssue(stash, texts, target),
    ];

    final patches = <ConfigPatch>[];
    if (target != null &&
        parseOk &&
        (installed || exists) &&
        !issues.any((i) => i.isBlocking)) {
      for (final field in spec.fields) {
        final patch = field.patch(
          current: current[field.fieldKeySuffix],
          target: target,
          providerId: providerId,
          sourceText: texts[field.role] ?? '',
          clientId: id,
        );
        if (patch == null) continue;
        // A tool already pointed at this gateway through its environment is not
        // waiting on a file write, even though the file is empty. Reporting
        // "pending" there would push a user to duplicate wiring they have.
        if (_envAlreadyPoints(field, target, providerId, host)) continue;
        patches.add(patch);
      }
    }

    return buildAudit(
      files: files,
      installed: installed,
      fileExists: exists,
      parseOk: parseOk,
      issues: issues,
      currentValues: current,
      patches: patches,
      target: target,
      applied: applied,
    );
  }

  /// The key of an existing provider entry that already points at [target].
  ///
  /// Matched case-insensitively on the key first (a user's `Tresor` for our
  /// `tresor`), then on the endpoint alone. Null when there is none.
  String? _adoptProvider(Map<String, String> texts, ClientTarget target) {
    for (final role in texts.keys) {
      final Object? providers;
      try {
        providers = readJsonPath(texts[role] ?? '', const ['providers']);
      } on JsonParseException {
        continue;
      }
      if (providers is! Map) continue;
      // An exact key match wins: it is unambiguous which entry the user means.
      for (final entry in providers.entries) {
        final key = '${entry.key}';
        if (key.toLowerCase() != spec.providerId.toLowerCase()) continue;
        if (_entryPointsAt(entry.value, target)) return key;
      }
      for (final entry in providers.entries) {
        if (_entryPointsAt(entry.value, target)) return '${entry.key}';
      }
    }
    return null;
  }

  /// True when a provider entry's own `baseUrl`/`base_url` is [target]'s.
  bool _entryPointsAt(Object? entry, ClientTarget target) {
    if (entry is! Map) return false;
    for (final key in const ['baseUrl', 'base_url', 'api_base']) {
      final value = entry[key];
      if (value is String && sameEndpoint(value, target.baseUrl)) return true;
    }
    return false;
  }

  /// True when [field]'s environment variable already holds its gateway value.
  ///
  /// Only URL fields are compared loosely: a URL and a key are both exact
  /// strings, but an endpoint written `localhost` in one place and `127.0.0.1`
  /// in another is the same gateway, so it uses [sameEndpoint].
  bool _envAlreadyPoints(
    ProfileField field,
    ClientTarget target,
    String providerId,
    HostPaths host,
  ) {
    final name = field.envVar;
    if (name == null) return false;
    final onDisk = host.env[name];
    if (onDisk == null || onDisk.trim().isEmpty) return false;
    final desired = (field as dynamic).value;
    if (desired is! FieldValue) return false;
    final want = desired.resolve(target, providerId);
    if (want == null || want.isEmpty) return false;
    return desired is BaseUrl || desired is V1Url
        ? sameEndpoint(onDisk, want)
        : onDisk == want;
  }

  /// The refusal [ClientIssue] for this client, when its guard trips.
  ClientIssue? _guardIssue(
    Map<String, StashEntry> stash,
    Map<String, String> texts,
    ClientTarget? target,
  ) {
    final guard = spec.guard;
    if (guard == null) return null;
    final text = texts[guard.role] ?? '';

    switch (guard.kind) {
      case ProfileGuardKind.foreignSelection:
        final selected = guard.format == ConfigFileFormat.toml
            ? _readTomlSelection(text, guard.path)
            : _readJsonSelection(text, guard.path);
        if (selected == null || selected.isEmpty || selected == guard.ours) {
          return null;
        }
        // A different id is not proof of a different provider: the user may
        // have named their own entry `custom` while pointing it at this very
        // gateway. Retargeting it would change nothing, so there is nothing to
        // refuse.
        if (_selectsOurEndpoint(guard, text, selected, target)) return null;
        return ClientIssue(ClientIssueKind.foreignProvider, detail: selected);
      case ProfileGuardKind.unownedProviderBlock:
        if (readJsonPath(text, guard.path) is! Map) return null;
        // A block we wrote is proven by its stash entries; anything else is the
        // user's own endpoint and must not be retargeted.
        final ours = stash.keys.any((k) => k.startsWith('$id.'));
        if (ours) return null;
        return ClientIssue(ClientIssueKind.foreignProvider, detail: guard.ours);
    }
  }

  String? _readJsonSelection(String text, List<String> path) {
    final raw = readJsonPath(text, path);
    return raw == null ? null : '$raw';
  }

  String? _readTomlSelection(String text, List<String> path) {
    if (path.length < 2) return null;
    final table = path.sublist(0, path.length - 1).join('.');
    try {
      final raw = readTomlValue(text, table, path.last);
      return raw == null ? null : (tomlUnquote(raw) ?? raw);
    } on TomlEditException {
      return null;
    }
  }

  /// True when the provider [selected] names already points at [target].
  ///
  /// The guard's purpose is to protect a provider the user configured
  /// elsewhere. An entry under a different id that already carries this
  /// gateway's endpoint is not elsewhere — renaming it would be the only
  /// change, so nothing needs refusing.
  bool _selectsOurEndpoint(
    ProfileGuard guard,
    String text,
    String selected,
    ClientTarget? target,
  ) {
    if (target == null || guard.format != ConfigFileFormat.toml) return false;
    // Codex's path is `['', model_provider]`: the selection key is the last
    // segment and the provider holds a table named after its value.
    final url = _readTomlBaseUrl(text, selected);
    if (url == null) return false;
    return sameEndpoint(url, target.baseUrl);
  }

  String? _readTomlBaseUrl(String text, String providerId) {
    for (final key in const ['base_url', 'baseUrl']) {
      try {
        final raw = readTomlValue(text, 'model_providers.$providerId', key);
        if (raw == null) continue;
        final value = tomlUnquote(raw) ?? raw;
        if (value.isNotEmpty) return value;
      } on TomlEditException {
        // A table the scanner cannot read is not evidence either way.
        return null;
      }
    }
    return null;
  }
}

/// True when two endpoint URLs name the same gateway.
///
/// Compared after dropping the scheme, any `/v1` suffix and trailing slashes,
/// and with the host lowercased: the same gateway is spelled `http://localhost:
/// 11510/v1` in one file and `http://127.0.0.1:11510` in another.
bool sameEndpoint(String a, String b) {
  String norm(String value) {
    var s = value.trim().toLowerCase();
    final scheme = s.indexOf('://');
    if (scheme >= 0) s = s.substring(scheme + 3);
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('/v1')) s = s.substring(0, s.length - 3);
    // `localhost` and `127.0.0.1` are the same machine, and a gateway config
    // freely mixes them.
    s = s
        .replaceFirst(RegExp(r'^localhost(?=[:/]|$)'), '127.0.0.1')
        .replaceFirst(RegExp(r'^\[::1\](?=[:/]|$)'), '127.0.0.1');
    return s;
  }

  final left = norm(a);
  final right = norm(b);
  return left.isNotEmpty && left == right;
}

/// A client whose audit does not fit the field table.
///
/// Gemini CLI is the only one today: its `settings.json` and `.env` must change
/// together, so "settings.json did not parse" has to suppress patches in *both*
/// files, which a per-field table cannot express.
abstract class CustomAdapter extends ClientProfileAdapter {
  const CustomAdapter();
}

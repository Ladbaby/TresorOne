import 'dart:io';

/// Everything a client adapter needs from the host to find and rewrite config
/// files.
///
/// Injected rather than read from the ambient environment so tests can point a
/// whole adapter suite at a temp directory — the same injection style
/// `LocalModeService(installationDirectory:)` already uses.
class HostPaths {
  /// User home: `%USERPROFILE%` on Windows, `$HOME` elsewhere.
  final String home;

  final Map<String, String> env;

  /// `%APPDATA%` on Windows; null elsewhere.
  final String? appData;

  /// `$XDG_CONFIG_HOME`, falling back to `<home>/.config`.
  final String configHome;

  /// Directories scanned for executables (the PATH equivalent).
  final List<String> pathDirs;

  const HostPaths({
    required this.home,
    required this.env,
    required this.configHome,
    this.appData,
    this.pathDirs = const [],
  });

  /// An empty host, used only to resolve an adapter's file roles without
  /// touching the filesystem.
  static const empty = HostPaths(home: '', env: {}, configHome: '');

  /// Reads the real machine.
  factory HostPaths.fromEnvironment() {
    final env = Platform.environment;
    final home = (Platform.isWindows ? env['USERPROFILE'] : env['HOME']) ?? '';
    final appData = env['APPDATA'];
    final xdg = env['XDG_CONFIG_HOME'];
    final configHome = (xdg != null && xdg.isNotEmpty) ? xdg : '$home/.config';
    final pathSeparator = Platform.isWindows ? ';' : ':';
    final pathDirs = (env['PATH'] ?? '')
        .split(pathSeparator)
        .where((p) => p.trim().isNotEmpty)
        .toList();
    return HostPaths(
      home: home,
      env: env,
      appData: appData,
      configHome: configHome,
      pathDirs: pathDirs,
    );
  }

  /// An environment-variable override (e.g. `CODEX_HOME`), or null.
  String? envDir(String name) {
    final value = env[name];
    if (value == null || value.trim().isEmpty) return null;
    return value;
  }

  /// True when a file named [bin] (plus the platform's executable suffixes) is
  /// present in any PATH directory.
  bool binOnPath(String bin) => binPathOnPath(bin) != null;

  /// The path of the first [bin] found on PATH, or null.
  ///
  /// Detection sometimes has to look past the name: an editor can ship a
  /// launcher called `copilot`. Callers that care use the path to check.
  String? binPathOnPath(String bin) {
    final names = Platform.isWindows
        ? ['$bin.exe', '$bin.cmd', '$bin.bat', bin]
        : [bin];
    for (final dir in pathDirs) {
      for (final name in names) {
        final path = _join(dir, name);
        if (File(path).existsSync()) return path;
      }
    }
    return null;
  }

  /// True when any of the Windows GUI install locations for [bin] exists.
  ///
  /// A double-click install never touches PATH, so checking only PATH would
  /// report the tool as absent on most Windows machines.
  bool binInWindowsAppDirs(String bin, {List<String> subdirs = const []}) {
    final localAppData = env['LOCALAPPDATA'];
    final roots = <String>[?appData, ?localAppData];
    for (final root in roots) {
      for (final sub in subdirs) {
        if (File(_join(root, sub)).existsSync()) return true;
        if (File(_join(root, '$sub.exe')).existsSync()) return true;
      }
      if (Directory(_join(_join(root, 'Programs'), bin)).existsSync()) {
        return true;
      }
    }
    return false;
  }

  /// Directory exists and contains at least one entry that is not one of
  /// [credentialOnly].
  ///
  /// A directory holding only a sign-in file is not an installed tool — it is
  /// leftover state, and rewriting it would point a user's credentials at a
  /// gateway they never asked to use.
  bool dirHasInstalledContent(
    String dir, {
    Set<String> credentialOnly = const {},
  }) {
    final d = Directory(dir);
    if (!d.existsSync()) return false;
    for (final entity in d.listSync(followLinks: false)) {
      final name = entity.uri.pathSegments.lastWhere(
        (s) => s.isNotEmpty,
        orElse: () => '',
      );
      if (name.isEmpty) continue;
      if (credentialOnly.contains(name)) continue;
      return true;
    }
    return false;
  }
}

String _join(String a, String b) {
  final sep = Platform.isWindows ? '\\' : '/';
  if (a.endsWith('/') || a.endsWith('\\')) return '$a$b';
  return '$a$sep$b';
}

/// One physical config file an adapter reads and writes.
class ClientFile {
  /// Absolute path.
  final String path;

  /// What kind of editor this file needs.
  final ConfigFileFormat format;

  /// Human label for the diff dialog and for error messages. Not a path
  /// fragment — Gemini CLI has two files under one directory.
  final String role;

  /// True when a revert may delete the file because we created it.
  final bool mayBeCreated;

  /// True when the file sits in a directory shared with unrelated software
  /// (Aider's config lives straight in `$HOME`). Detection must then rely on the
  /// file itself: "the directory has files" is true on every machine.
  final bool sharedDir;

  const ClientFile({
    required this.path,
    required this.format,
    required this.role,
    this.mayBeCreated = false,
    this.sharedDir = false,
  });

  @override
  String toString() => 'ClientFile($path, ${format.name})';
}

/// Which editor operates on a file.
enum ConfigFileFormat { json, jsonc, toml, yamlTop, dotenv }

/// What the profile should say after applying.
class ClientTarget {
  /// Gateway root, no trailing slash, no `/v1` (e.g. `http://127.0.0.1:11510`
  /// or `https://tresor.example.com`). Comes straight from
  /// `ConnectionConfig.baseUrl`, so remote mode needs no extra wiring.
  final String baseUrl;

  /// One of the daemon's `proxy_api_keys`.
  final String apiKey;

  /// Model ID a client should request. Alias input IDs and regex group
  /// announced names are both valid here.
  final String model;

  /// Every model id the gateway serves, when known.
  ///
  /// Claude Code's haiku tier follows the newest Haiku that lives beside the
  /// chosen model rather than the model itself, which needs the catalog. Empty
  /// when the caller has none, in which case a tier falls back to [model].
  final List<String> catalog;

  const ClientTarget({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.catalog = const [],
  });

  /// `[baseUrl]/v1` — what OpenAI-compatible clients want.
  String get v1Url => '${_trimmed(baseUrl)}/v1';

  static String _trimmed(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  @override
  String toString() => 'ClientTarget($baseUrl, model=$model)';
}

/// One pending change to one field of one file.
sealed class ConfigPatch {
  /// Stash key: `<clientId>.<field>` — stable across renames of the file path.
  final String fieldKey;

  /// Value as it currently reads, for the diff/preview and drift checks.
  final String? currentValue;

  /// Value the patch writes. Null means "remove the field".
  final String? desiredValue;

  /// True when the parent object/table exists only because we created it.
  final bool createdParent;

  /// Which [ClientFile.role] this patch belongs to. Null means "the adapter's
  /// single file"; set it only for clients that own more than one file.
  final String? fileRole;

  const ConfigPatch({
    required this.fieldKey,
    required this.currentValue,
    required this.desiredValue,
    this.createdParent = false,
    this.fileRole,
  });

  bool get isRemoval => desiredValue == null;
}

/// A JSON / JSONC field at [path].
final class JsonValuePatch extends ConfigPatch {
  final List<String> path;

  /// The value to write as JSON, when it is not the plain string in
  /// [ConfigPatch.desiredValue].
  ///
  /// List-valued fields (Zed's `available_models`) need this: their
  /// `desiredValue` is the display/drift form (comma-joined) while the document
  /// must receive a real array.
  final Object? jsonValue;

  /// On revert, the provider id to delete from a list-valued field. A list field
  /// that had no entry before us cannot be restored by writing the old value,
  /// because the entry we appended is already there.
  final String? restoreProviderId;

  const JsonValuePatch({
    required this.path,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    super.createdParent,
    super.fileRole,
    this.jsonValue,
    this.restoreProviderId,
  });
}

/// A TOML `table.key` scalar. Empty [table] means top level.
final class TomlValuePatch extends ConfigPatch {
  final String table;
  final String key;

  /// The TOML literal to write (`"x"`, `true`, `5`). Derived from
  /// [desiredValue] as a string when null.
  final String? desiredLiteral;

  const TomlValuePatch({
    required this.table,
    required this.key,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    this.desiredLiteral,
    super.createdParent,
    super.fileRole,
  });
}

/// A JSON object we own whole, at a path that may depend on the model.
///
/// Cline keys its provider entry by the model id and writes several nested
/// values inside it, so the patch carries the finished object.
final class JsonObjectPatch extends ConfigPatch {
  /// Absolute path to the object.
  final List<String> path;

  /// The object to write.
  final Map<String, Object?> value;

  const JsonObjectPatch({
    required this.path,
    required this.value,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    super.createdParent,
    super.fileRole,
  });
}

/// One element of a JSON array, identified by an identity member.
///
/// Copilot's `providers[]` and Cline's `apiConfigs[]` describe a provider that
/// way, so the patch carries the whole element rather than a scattered path.
final class JsonArrayItemPatch extends ConfigPatch {
  /// Path to the array itself.
  final List<String> path;

  /// Member whose value marks the element as ours (`name`, `id`).
  final String identityKey;

  /// Value of [identityKey] for the element we own.
  final String identityValue;

  /// The element to write.
  final Map<String, Object?> item;

  const JsonArrayItemPatch({
    required this.path,
    required this.identityKey,
    required this.identityValue,
    required this.item,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    super.fileRole,
  });
}

/// A whole TOML block: a `[table]` or one `[[array-of-tables]]` element.
///
/// Vibe and Kimi write provider *blocks* rather than scattered scalars, so the
/// patch carries the rendered block and the identity pair that makes it ours.
final class TomlBlockPatch extends ConfigPatch {
  /// Header segments, e.g. `['providers']` or `['models', 'tresor/gpt-4o']`.
  final List<String> segments;

  /// True for `[[...]]`, false for `[...]`.
  final bool isArray;

  /// The key whose value identifies this block (`name`, `provider`).
  final String identityKey;

  /// The value of [identityKey] that marks the block as ours.
  final String identityValue;

  /// Key/value pairs in write order, values already TOML literals.
  final List<(String, String)> entries;

  const TomlBlockPatch({
    required this.segments,
    required this.identityKey,
    required this.identityValue,
    required this.entries,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    this.isArray = false,
    super.fileRole,
  });

  /// Header segments joined the way [scanToml] normalizes a header.
  String get key => segments.join('.');
}

/// A top-level YAML scalar.
final class YamlValuePatch extends ConfigPatch {
  final String key;

  const YamlValuePatch({
    required this.key,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    super.createdParent,
    super.fileRole,
  });
}

/// A dotenv `KEY=value`.
final class EnvValuePatch extends ConfigPatch {
  final String key;

  const EnvValuePatch({
    required this.key,
    required super.fieldKey,
    required super.currentValue,
    required super.desiredValue,
    super.createdParent,
    super.fileRole,
  });
}

/// The result of a read-only audit.
class ClientAudit {
  final String clientId;

  /// Display name; never localized.
  final String displayName;

  /// True when the adapter found the tool installed.
  final bool installed;

  /// Files the adapter would read/write, in priority order.
  final List<ClientFile> files;

  /// True when at least one of [files] exists.
  final bool fileExists;

  /// False when a file could not be parsed — the row refuses to touch it.
  final bool parseOk;

  /// Reasons the profile cannot be applied (already localized by the widget).
  final List<ClientIssue> issues;

  /// Current values by field key, for display.
  final Map<String, String> currentValues;

  /// Patches that would be applied. Empty means "already in sync".
  final List<ConfigPatch> patches;

  /// True when the state store records an apply for this client.
  final bool applied;

  /// True when [applied] but the file no longer matches what we wrote.
  final bool drifted;

  /// True when applied but for a different gateway base URL (local-mode port
  /// changed). Distinct from [drifted] because the fix is "re-apply", not
  /// "investigate".
  final bool staleEndpoint;

  /// False for clients whose endpoint cannot be written (Cursor CLI).
  final bool supportsEndpoint;

  /// The endpoint recorded by the last apply, when [applied].
  final String? appliedEndpoint;

  /// The gateway URL a profile would point at if applied now.
  final String? targetEndpoint;

  const ClientAudit({
    required this.clientId,
    required this.displayName,
    required this.installed,
    required this.files,
    required this.fileExists,
    this.parseOk = true,
    this.issues = const [],
    this.currentValues = const {},
    this.patches = const [],
    this.applied = false,
    this.drifted = false,
    this.staleEndpoint = false,
    this.supportsEndpoint = true,
    this.appliedEndpoint,
    this.targetEndpoint,
  });

  bool get hasChanges => patches.isNotEmpty;
  bool get isBlocked => issues.any((i) => i.isBlocking);
  bool get canApply => installed && parseOk && !isBlocked && hasChanges;
  bool get canRevert => applied || patchMayRemoveSomething;

  /// Even when no patches are pending, a revert must run if we previously
  /// applied (the file may need fields removed, not rewritten).
  bool get patchMayRemoveSomething => applied;

  /// Primary path shown under the row title.
  String? get primaryPath => files.isEmpty ? null : files.first.path;
}

/// Why a client cannot (or should not) be applied.
class ClientIssue {
  /// Which client-side reason this is; the widget maps it to a localized
  /// string so the model layer stays free of `AppLocalizations`.
  final ClientIssueKind kind;

  /// Optional detail, e.g. the offending value or path.
  final String? detail;

  const ClientIssue(this.kind, {this.detail});

  /// True when this prevents applying at all.
  bool get isBlocking => switch (kind) {
    ClientIssueKind.foreignProvider => true,
    ClientIssueKind.multiLineToml => true,
    ClientIssueKind.nestedYamlBlock => true,
    ClientIssueKind.fileUnparseable => true,
    ClientIssueKind.fileLocked => true,
    ClientIssueKind.noProxyKey => true,
    ClientIssueKind.notInstalled => false,
    ClientIssueKind.modelOnlyEndpoint => false,
    ClientIssueKind.verifyFailed => true,
  };
}

enum ClientIssueKind {
  /// The user already points this tool at a different provider.
  foreignProvider,

  /// The config uses TOML constructs the line scanner cannot edit safely.
  multiLineToml,

  /// The YAML key we want holds a nested block.
  nestedYamlBlock,

  /// A config file failed to parse.
  fileUnparseable,

  /// A config file is held open by another process.
  fileLocked,

  /// The daemon has no `proxy_api_keys` to write.
  noProxyKey,

  /// The tool is not installed (informational).
  notInstalled,

  /// The adapter cannot write an endpoint, only a model name.
  modelOnlyEndpoint,

  /// The chosen key was rejected by the gateway.
  verifyFailed,
}

/// What we recorded the last time a client was applied.
class ClientApplyRecord {
  final String clientId;

  /// When the apply happened.
  final DateTime appliedAt;

  /// Gateway base URL we wrote.
  final String endpoint;

  final String model;

  /// fieldKey → value we set.
  final Map<String, String> values;

  const ClientApplyRecord({
    required this.clientId,
    required this.appliedAt,
    required this.endpoint,
    required this.model,
    required this.values,
  });

  Map<String, Object?> toJson() => {
    'at': appliedAt.toUtc().toIso8601String(),
    'endpoint': endpoint,
    'model': model,
    'values': values,
  };

  static ClientApplyRecord? fromJson(String clientId, Object? raw) {
    if (raw is! Map) return null;
    final values = <String, String>{};
    final rawValues = raw['values'];
    if (rawValues is Map) {
      for (final entry in rawValues.entries) {
        values['${entry.key}'] = '${entry.value}';
      }
    }
    final at = DateTime.tryParse('${raw['at']}');
    if (at == null) return null;
    return ClientApplyRecord(
      clientId: clientId,
      appliedAt: at,
      endpoint: '${raw['endpoint'] ?? ''}',
      model: '${raw['model'] ?? ''}',
      values: values,
    );
  }
}

/// One stashed original value.
///
/// Carries enough identity to be restored on its own: a revert must work even
/// when the gateway has no key selected any more (the user deleted it), and the
/// adapter is then unable to produce a patch from a target.
class StashEntry {
  /// The value before our first write, or null when the field was absent.
  final String? original;

  /// True when [original] is a real value (false means "was absent", so a
  /// revert must delete the field rather than set it to a default).
  final bool hadKey;

  /// True when the parent object/table did not exist before our write.
  final bool createdParent;

  /// Which of the client's files this belongs to ([ClientFile.role]).
  final String fileRole;

  /// Where the field lives, per format. Exactly the fields relevant to the
  /// patch type are populated.
  final List<String> jsonPath;

  /// TOML: `table` ('' for top level) and `key`.
  final String tomlTable;
  final String tomlKey;

  /// YAML / dotenv: the key name.
  final String scalarKey;

  /// True when the field held a JSON array, so a revert must write an array.
  final bool jsonList;

  const StashEntry({
    required this.original,
    required this.hadKey,
    this.createdParent = false,
    this.fileRole = '',
    this.jsonPath = const [],
    this.tomlTable = '',
    this.tomlKey = '',
    this.scalarKey = '',
    this.jsonList = false,
  });

  Map<String, Object?> toJson() => {
    'original': original,
    'hadKey': hadKey,
    'createdParent': createdParent,
    'fileRole': fileRole,
    if (jsonList) 'jsonList': true,
    if (jsonPath.isNotEmpty) 'jsonPath': jsonPath,
    if (tomlKey.isNotEmpty) 'tomlTable': tomlTable,
    if (tomlKey.isNotEmpty) 'tomlKey': tomlKey,
    if (scalarKey.isNotEmpty) 'scalarKey': scalarKey,
  };

  static StashEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawPath = raw['jsonPath'];
    return StashEntry(
      original: raw['original'] == null ? null : '${raw['original']}',
      hadKey: raw['hadKey'] == true,
      createdParent: raw['createdParent'] == true,
      fileRole: '${raw['fileRole'] ?? ''}',
      jsonList: raw['jsonList'] == true,
      jsonPath: rawPath is List ? rawPath.map((e) => '$e').toList() : const [],
      tomlTable: '${raw['tomlTable'] ?? ''}',
      tomlKey: '${raw['tomlKey'] ?? ''}',
      scalarKey: '${raw['scalarKey'] ?? ''}',
    );
  }
}

/// Everything persisted between sessions.
class ClientProfilesSnapshot {
  static const int currentVersion = 1;

  /// Chosen gateway key. Validated against the daemon's live `proxy_api_keys`.
  final String? selectedKey;

  /// Chosen model.
  final String? selectedModel;

  /// fieldKey → original value.
  final Map<String, StashEntry> stash;

  /// clientId → last apply.
  final Map<String, ClientApplyRecord> applied;

  const ClientProfilesSnapshot({
    this.selectedKey,
    this.selectedModel,
    this.stash = const {},
    this.applied = const {},
  });

  static const empty = ClientProfilesSnapshot();

  ClientProfilesSnapshot copyWith({
    String? selectedKey,
    String? selectedModel,
    Map<String, StashEntry>? stash,
    Map<String, ClientApplyRecord>? applied,
    bool clearKey = false,
    bool clearModel = false,
  }) => ClientProfilesSnapshot(
    selectedKey: clearKey ? null : (selectedKey ?? this.selectedKey),
    selectedModel: clearModel ? null : (selectedModel ?? this.selectedModel),
    stash: stash ?? this.stash,
    applied: applied ?? this.applied,
  );

  Map<String, Object?> toJson() => {
    'version': currentVersion,
    'selections': {'key': selectedKey, 'model': selectedModel},
    'stash': {for (final e in stash.entries) e.key: e.value.toJson()},
    'applied': {for (final e in applied.entries) e.key: e.value.toJson()},
  };

  static ClientProfilesSnapshot fromJson(Map<String, Object?> json) {
    final selections = json['selections'];
    String? key;
    String? model;
    if (selections is Map) {
      key = selections['key'] == null ? null : '${selections['key']}';
      model = selections['model'] == null ? null : '${selections['model']}';
    }
    final stash = <String, StashEntry>{};
    final rawStash = json['stash'];
    if (rawStash is Map) {
      for (final entry in rawStash.entries) {
        final parsed = StashEntry.fromJson(entry.value);
        if (parsed != null) stash['${entry.key}'] = parsed;
      }
    }
    final applied = <String, ClientApplyRecord>{};
    final rawApplied = json['applied'];
    if (rawApplied is Map) {
      for (final entry in rawApplied.entries) {
        final parsed = ClientApplyRecord.fromJson('${entry.key}', entry.value);
        if (parsed != null) applied['${entry.key}'] = parsed;
      }
    }
    return ClientProfilesSnapshot(
      selectedKey: key != null && key.isNotEmpty ? key : null,
      selectedModel: model != null && model.isNotEmpty ? model : null,
      stash: stash,
      applied: applied,
    );
  }
}

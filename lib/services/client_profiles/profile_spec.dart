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

import '../../models/client_profile.dart';
import '../config_edit/env_edit.dart';
import '../config_edit/json_edit.dart';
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
}

/// A scalar at a dotted path in a JSON/JSONC document.
final class JsonField extends ProfileField {
  final List<String> path;
  final FieldValue value;

  const JsonField(super.role, this.path, this.value);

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

  const ClientProfileSpec({
    required this.id,
    required this.displayName,
    required this.binNames,
    required this.dirs,
    required this.files,
    required this.fields,
    this.credentialOnlyFiles = const {'auth.json', '.credentials.json'},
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
    final exists = texts.values.any((t) => t.isNotEmpty);
    // YAML-top and dotenv have no whole-document parse: their editors work line
    // by line and report trouble through exceptions at read time instead.
    final parseOk = files
        .where(
          (f) =>
              f.format != ConfigFileFormat.yamlTop &&
              f.format != ConfigFileFormat.dotenv,
        )
        .every((f) => ClientProfileAdapter.parses(f.path, f.format));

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
      ?_guardIssue(stash, texts),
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
          providerId: spec.providerId,
          sourceText: texts[field.role] ?? '',
          clientId: id,
        );
        if (patch != null) patches.add(patch);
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

  /// The refusal [ClientIssue] for this client, when its guard trips.
  ClientIssue? _guardIssue(
    Map<String, StashEntry> stash,
    Map<String, String> texts,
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
}

/// A client whose audit does not fit the field table.
///
/// Gemini CLI is the only one today: its `settings.json` and `.env` must change
/// together, so "settings.json did not parse" has to suppress patches in *both*
/// files, which a per-field table cannot express.
abstract class CustomAdapter extends ClientProfileAdapter {
  const CustomAdapter();
}

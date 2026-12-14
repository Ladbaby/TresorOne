import 'dart:io';

import '../../models/client_profile.dart';
import '../config_edit/atomic_file.dart';
import '../config_edit/env_edit.dart';
import '../config_edit/json_edit.dart';
import '../config_edit/json_splice.dart';
import '../config_edit/toml_edit.dart';
import '../config_edit/yaml_top_edit.dart';
import 'editor_launcher.dart';

/// One file's before/after text, for the confirmation dialog.
class FilePreview {
  final ClientFile file;

  /// Current on-disk text, or '' when the file does not exist yet.
  final String before;

  /// Text the apply would write.
  final String after;

  /// True when the file does not exist and the apply would create it.
  final bool creates;

  const FilePreview({
    required this.file,
    required this.before,
    required this.after,
    this.creates = false,
  });

  bool get hasChanges => before != after;
}

/// Base class for one auditable client.
///
/// Subclasses supply paths, detection metadata and [computeAudit]. The shared
/// machinery here does the risky part exactly once: read → splice → atomic
/// write → stash. Adding a client later (Cline, VS Code, Copilot BYOK, Roo) means
/// one subclass plus a registry entry, not another writer.
abstract class ClientProfileAdapter {
  const ClientProfileAdapter();

  /// Stable wire id; also the prefix of every stash key.
  String get id;

  /// Product name shown in the UI. Never localized.
  String get displayName;

  /// Executables probed on PATH and in the Windows GUI install dirs.
  List<String> get binNames;

  /// When true, a PATH hit inside a code editor's install tree does not count.
  ///
  /// VS Code ships a `copilot` launcher of its own that only prompts to install
  /// the CLI, so the name alone is not evidence.
  bool get binNotEditorLauncher => false;

  /// Directory entries whose presence alone does NOT prove installation
  /// (sign-in state, caches).
  Set<String> get credentialOnlyFiles => const {
    'auth.json',
    '.credentials.json',
  };

  /// False when the tool's endpoint cannot be configured by writing a file
  /// (Cursor CLI today).
  bool get supportsEndpoint => true;

  /// Bundled glyph a row shows when no brand icon resolves.
  IconKind get icon;

  /// Simple Icons slug for the brand mark, or null when the project has no
  /// entry there. Kept as data so the widget owns fetching and caching.
  String? get iconSlug => null;

  /// Resolve candidate config files in priority order.
  ///
  /// The first existing file wins. When none exists the first candidate is the
  /// create target, but only if its directory already exists — we never invent a
  /// config directory for a tool the user has not run.
  List<ClientFile> resolveFiles(HostPaths host);

  /// True when the tool appears installed.
  bool isInstalled(HostPaths host) {
    for (final bin in binNames) {
      final found = host.binPathOnPath(bin);
      // An editor ships a launcher under the tool's name; a hit inside its
      // install tree is not the tool.
      if (found != null && !(binNotEditorLauncher && isEditorLauncher(found))) {
        return true;
      }
      if (host.binInWindowsAppDirs(bin)) return true;
    }
    for (final file in resolveFiles(host)) {
      // A shared directory proves nothing: `$HOME` always has files in it, so
      // asking would report every home-directory client as installed.
      if (file.sharedDir) {
        if (ClientProfileAdapter.readText(file.path).isNotEmpty) return true;
        continue;
      }
      final parent = parentDirectoryOf(file.path);
      if (parent == null) continue;
      if (host.dirHasInstalledContent(
        parent,
        credentialOnly: credentialOnlyFiles,
      )) {
        return true;
      }
    }
    return false;
  }

  /// Read-only audit. Must never write anything.
  ClientAudit computeAudit({
    required HostPaths host,
    required ClientTarget? target,
    required ClientApplyRecord? applied,
    required Map<String, StashEntry> stash,
  });

  /// The exact before/after text per file. Never writes.
  Future<List<FilePreview>> preview(ClientAudit audit) async {
    final out = <FilePreview>[];
    for (final file in audit.files) {
      final relevant = audit.patches
          .where((p) => patchesFile(p, file))
          .toList();
      if (relevant.isEmpty) continue;
      final doc = await readConfigDocument(file.path);
      if (!doc.exists && !file.mayBeCreated) continue;
      out.add(
        FilePreview(
          file: file,
          before: doc.text,
          after: renderPatches(doc.text, relevant),
          creates: !doc.exists,
        ),
      );
    }
    return out;
  }

  /// The exact before/after text a revert would produce. Never writes.
  ///
  /// Mirrors [revert] but stops at rendering, so the UI can show what would come
  /// back — including the empty-body case where the file would be deleted of the
  /// fields we added.
  Future<List<FilePreview>> previewRevert(
    ClientAudit audit,
    Map<String, StashEntry> stash,
  ) async {
    final out = <FilePreview>[];
    for (final file in audit.files) {
      final keys = stash.keys
          .where((k) => k.startsWith('$id.'))
          .where((k) => _stashMatchesFile(stash[k]!, file))
          .toList();
      if (keys.isEmpty) continue;
      final doc = await readConfigDocument(file.path);
      if (!doc.exists) continue;
      var body = doc.text;
      for (final key in keys) {
        body = renderStashRestore(body, stash[key]!);
      }
      out.add(
        FilePreview(file: file, before: doc.text, after: body, creates: false),
      );
    }
    return out;
  }

  /// Applies [audit]'s patches, stashing each original before the first write.
  ///
  /// Every replacement body is computed before anything is written, so a locked
  /// or unparseable file aborts the client without leaving it half-rewritten.
  Future<void> apply({
    required ClientAudit audit,
    required Map<String, StashEntry> stash,
    required void Function(Map<String, StashEntry>) onStash,
  }) async {
    final planned = <_PlannedWrite>[];
    for (final file in audit.files) {
      final relevant = audit.patches
          .where((p) => patchesFile(p, file))
          .toList();
      if (relevant.isEmpty) continue;
      final doc = await readConfigDocument(file.path);
      if (!doc.exists && !file.mayBeCreated) continue;
      final body = renderPatches(doc.text, relevant);
      if (body == doc.text) continue;
      planned.add(_PlannedWrite(document: doc, body: body));
    }
    if (planned.isEmpty) return;

    // Stash before writing: a crash mid-batch must still be revertible.
    final updated = Map<String, StashEntry>.of(stash);
    for (final patch in audit.patches) {
      // Re-applying must not re-stash, or a later revert would restore our own
      // value instead of the user's original.
      if (updated.containsKey(patch.fieldKey)) continue;
      updated[patch.fieldKey] = stashEntryFor(patch);
    }
    onStash(updated);

    for (final write in planned) {
      await createBeforeTresorCopy(write.document);
      await writeConfigDocumentAtomic(write.document, write.body);
    }
  }

  /// Restores the stashed originals for [audit]'s files.
  ///
  /// Driven entirely by [stash] rather than by the current [ClientTarget]: a
  /// revert must still work after the user deleted the gateway key we applied
  /// with, which removes every patch from the audit. Entries are consumed only
  /// once their write succeeds, so a locked file leaves the rest of the stash for
  /// a retry.
  Future<void> revert({
    required ClientAudit audit,
    required Map<String, StashEntry> stash,
    required void Function(Map<String, StashEntry>) onStash,
  }) async {
    final remaining = Map<String, StashEntry>.of(stash);
    for (final file in audit.files) {
      final keys = remaining.keys
          .where((k) => k.startsWith('$id.'))
          .where((k) => _stashMatchesFile(remaining[k]!, file))
          .toList();
      if (keys.isEmpty) continue;

      final doc = await readConfigDocument(file.path);
      if (!doc.exists) {
        // The user deleted the file; drop the stale stash rather than recreate it.
        for (final key in keys) {
          remaining.remove(key);
        }
        continue;
      }

      var body = doc.text;
      for (final key in keys) {
        body = renderStashRestore(body, remaining[key]!);
      }
      if (body != doc.text) {
        await createBeforeTresorCopy(doc);
        await writeConfigDocumentAtomic(doc, body);
      }
      for (final key in keys) {
        remaining.remove(key);
      }
    }
    onStash(remaining);
  }

  /// True when [entry] belongs to [file].
  ///
  /// Old snapshots predate `fileRole`; an empty role means "the adapter's only
  /// file", which keeps those stashes revertible.
  bool _stashMatchesFile(StashEntry entry, ClientFile file) {
    if (entry.fileRole.isEmpty) {
      return file.role == auditPrimaryRole;
    }
    return entry.fileRole == file.role;
  }

  /// The role used when an adapter has a single file.
  String get auditPrimaryRole => resolveFiles(HostPaths.empty).first.role;

  /// Renders [entry]'s original value back into [text].
  String renderStashRestore(String text, StashEntry entry) {
    final desired = entry.hadKey ? entry.original : null;

    if (entry.jsonPath.isNotEmpty) {
      return renderPatch(
        text,
        copyPatch(
          JsonValuePatch(
            path: entry.jsonPath,
            fieldKey: '',
            currentValue: null,
            desiredValue: desired,
            createdParent: entry.createdParent,
            // A list field must be restored as a list, and the entry we appended
            // has to be dropped even when the user had no list before us.
            jsonValue: entry.jsonList ? jsonListOf(desired) : desired,
            restoreProviderId: entry.jsonList ? id.split('.').first : null,
          ),
          desired: desired,
        ),
      );
    }
    if (entry.tomlKey.isNotEmpty) {
      return renderPatch(
        text,
        copyPatch(
          TomlValuePatch(
            table: entry.tomlTable,
            key: entry.tomlKey,
            fieldKey: '',
            currentValue: null,
            desiredValue: desired,
            createdParent: entry.createdParent,
          ),
          desired: desired,
        ),
      );
    }
    // YAML and dotenv stashes are indistinguishable by shape; the file the entry
    // belongs to decides which editor runs.
    if (entry.fileRole.endsWith('env')) {
      return renderPatch(
        text,
        copyPatch(
          EnvValuePatch(
            key: entry.scalarKey,
            fieldKey: '',
            currentValue: null,
            desiredValue: desired,
          ),
          desired: desired,
        ),
      );
    }
    return renderPatch(
      text,
      copyPatch(
        YamlValuePatch(
          key: entry.scalarKey,
          fieldKey: '',
          currentValue: null,
          desiredValue: desired,
        ),
        desired: desired,
      ),
    );
  }

  /// The stash record for [patch], capturing enough to restore it later.
  StashEntry stashEntryFor(ConfigPatch patch) {
    return StashEntry(
      original: patch.currentValue,
      hadKey: patch.currentValue != null,
      createdParent: patch.createdParent,
      fileRole: patch.fileRole ?? auditPrimaryRole,
      jsonPath: switch (patch) {
        JsonValuePatch() => patch.path,
        JsonArrayItemPatch() => patch.path,
        JsonObjectPatch() => patch.path,
        _ => const [],
      },
      tomlTable: switch (patch) {
        TomlValuePatch() => patch.table,
        TomlBlockPatch() => patch.key,
        _ => '',
      },
      tomlKey: switch (patch) {
        TomlValuePatch() => patch.key,
        TomlBlockPatch() => patch.identityKey,
        _ => '',
      },
      scalarKey: switch (patch) {
        YamlValuePatch() => patch.key,
        EnvValuePatch() => patch.key,
        _ => '',
      },
      jsonList: patch is JsonValuePatch && patch.jsonValue is List,
    );
  }

  /// True when [patch] targets [file].
  bool patchesFile(ConfigPatch patch, ClientFile file) =>
      patch.fileRole == null || patch.fileRole == file.role;

  /// Assembles a [ClientAudit], deriving drift / stale-endpoint flags.
  ///
  /// Shared so every adapter reports those states identically: a local daemon
  /// restart that changes the port must flip every applied row to "stale", and
  /// that is easy to forget when each adapter builds its own record.
  ClientAudit buildAudit({
    required List<ClientFile> files,
    required bool installed,
    required bool fileExists,
    required bool parseOk,
    required List<ClientIssue> issues,
    required Map<String, String> currentValues,
    required List<ConfigPatch> patches,
    required ClientTarget? target,
    required ClientApplyRecord? applied,
  }) {
    final drifted = applied != null && currentValues.isNotEmpty
        ? applied.values.entries.any((e) => currentValues[e.key] != e.value)
        : false;
    return ClientAudit(
      clientId: id,
      displayName: displayName,
      installed: installed,
      files: files,
      fileExists: fileExists,
      parseOk: parseOk,
      issues: issues,
      currentValues: currentValues,
      patches: patches,
      applied: applied != null,
      drifted: drifted,
      staleEndpoint:
          applied != null &&
          target != null &&
          applied.endpoint != target.baseUrl,
      appliedEndpoint: applied?.endpoint,
      targetEndpoint: target?.baseUrl,
      supportsEndpoint: supportsEndpoint,
    );
  }

  /// Standard issue list for a client.
  List<ClientIssue> baseIssues({
    required bool installed,
    required bool parseOk,
    required ClientTarget? target,
  }) => [
    if (!installed) const ClientIssue(ClientIssueKind.notInstalled),
    if (!parseOk) const ClientIssue(ClientIssueKind.fileUnparseable),
    if (target == null) const ClientIssue(ClientIssueKind.noProxyKey),
    if (!supportsEndpoint) const ClientIssue(ClientIssueKind.modelOnlyEndpoint),
  ];

  /// Adds a JSON patch when it would change something.
  ///

  /// Adds a TOML patch when it would change something.
  ///

  /// Renders [patches] into [text], in order.
  String renderPatches(String text, List<ConfigPatch> patches) {
    var out = text;
    for (final patch in patches) {
      out = renderPatch(out, patch);
    }
    return out;
  }

  /// Renders one patch into [text].
  String renderPatch(String text, ConfigPatch patch) {
    final value = patch.desiredValue;
    switch (patch) {
      case JsonValuePatch():
        if (value == null) {
          return removeJsonPath(
            text,
            patch.path,
            dropEmptyParent: patch.createdParent,
          );
        }
        // `jsonValue` is set for list inserts, whose `desiredValue` is only the
        // display form; writing that form would store a string where the tool
        // expects an array.
        return setJsonPath(text, patch.path, patch.jsonValue ?? value);
      case JsonObjectPatch():
        if (value == null) {
          return removeJsonPath(
            text,
            patch.path,
            dropEmptyParent: patch.createdParent,
          );
        }
        return setJsonPath(text, patch.path, patch.value);
      case JsonArrayItemPatch():
        if (value == null) {
          return removeJsonArrayItem(
            text,
            patch.path,
            patch.identityKey,
            patch.identityValue,
          );
        }
        return upsertJsonArrayItem(
          text,
          patch.path,
          patch.identityKey,
          patch.identityValue,
          patch.item,
        );
      case TomlBlockPatch():
        if (value == null) {
          return removeTomlBlock(
            text,
            patch.key,
            patch.identityKey,
            patch.identityValue,
            isArray: patch.isArray,
          );
        }
        return setTomlBlock(
          text,
          TomlBlockValue(
            segments: patch.segments,
            isArray: patch.isArray,
            entries: patch.entries,
          ),
          identityKey: patch.identityKey,
          identityValue: patch.identityValue,
        );
      case TomlValuePatch():
        if (value == null) {
          return removeTomlValue(
            text,
            patch.table,
            patch.key,
            dropEmptyTable: patch.createdParent,
          );
        }
        return setTomlValue(
          text,
          patch.table,
          patch.key,
          patch.desiredLiteral ?? tomlString(value),
        );
      case YamlValuePatch():
        if (value == null) return removeYamlTop(text, patch.key);
        return setYamlTop(text, patch.key, value);
      case EnvValuePatch():
        if (value == null) return removeEnvValue(text, patch.key);
        return setEnvValue(text, patch.key, value);
    }
  }

  /// Renders the restore of [patch] from [entry] into [text].
  String renderRestore(String text, ConfigPatch patch, StashEntry entry) {
    if (!entry.hadKey) {
      // The field was absent before us: delete it rather than write a default.
      return renderPatch(text, copyPatch(patch, desired: null));
    }
    return renderPatch(text, copyPatch(patch, desired: entry.original));
  }

  /// A copy of [patch] with a different [desired] value.
  ConfigPatch copyPatch(ConfigPatch patch, {required String? desired}) {
    switch (patch) {
      case JsonValuePatch():
        return JsonValuePatch(
          path: patch.path,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          createdParent: patch.createdParent,
          fileRole: patch.fileRole,
          jsonValue: patch.jsonValue,
          restoreProviderId: patch.restoreProviderId,
        );
      case JsonObjectPatch():
        return JsonObjectPatch(
          path: patch.path,
          value: patch.value,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          createdParent: patch.createdParent,
          fileRole: patch.fileRole,
        );
      case JsonArrayItemPatch():
        return JsonArrayItemPatch(
          path: patch.path,
          identityKey: patch.identityKey,
          identityValue: patch.identityValue,
          item: patch.item,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          fileRole: patch.fileRole,
        );
      case TomlBlockPatch():
        return TomlBlockPatch(
          segments: patch.segments,
          isArray: patch.isArray,
          identityKey: patch.identityKey,
          identityValue: patch.identityValue,
          entries: patch.entries,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          fileRole: patch.fileRole,
        );
      case TomlValuePatch():
        return TomlValuePatch(
          table: patch.table,
          key: patch.key,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          desiredLiteral: desired == null ? null : tomlString(desired),
          createdParent: patch.createdParent,
          fileRole: patch.fileRole,
        );
      case YamlValuePatch():
        return YamlValuePatch(
          key: patch.key,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          createdParent: patch.createdParent,
          fileRole: patch.fileRole,
        );
      case EnvValuePatch():
        return EnvValuePatch(
          key: patch.key,
          fieldKey: patch.fieldKey,
          currentValue: patch.currentValue,
          desiredValue: desired,
          createdParent: patch.createdParent,
          fileRole: patch.fileRole,
        );
    }
  }

  /// Reads a file's text synchronously; '' when absent.
  static String readText(String path) {
    final file = File(path);
    if (!file.existsSync()) return '';
    return file.readAsStringSync();
  }

  /// True when the file exists and parses with its editor. A file that does not
  /// parse must never be rewritten, so audit turns this into a blocking issue.
  static bool parses(String path, ConfigFileFormat format) {
    final file = File(path);
    if (!file.existsSync()) return true;
    final text = file.readAsStringSync();
    // An empty file is one we may fill, not a corrupt one. `scanJson` rejects it
    // ("unexpected end of input"), so a tool that created its config empty would
    // otherwise be refused forever.
    if (isBlankConfig(text)) return true;
    try {
      switch (format) {
        case ConfigFileFormat.json:
        case ConfigFileFormat.jsonc:
          scanJson(text);
        case ConfigFileFormat.toml:
          scanToml(text);
        case ConfigFileFormat.yamlTop:
        case ConfigFileFormat.dotenv:
          break;
      }
      return true;
    } on JsonParseException {
      return false;
    } on TomlEditException {
      return false;
    }
  }

  /// True when [text] carries no content at all.
  ///
  /// An empty or whitespace-only file parses as nothing, which is not the same
  /// as being corrupt: `scanJson` throws on it, so every parse check has to
  /// treat it as editable rather than refuse the client.
  static bool isBlankConfig(String text) => text.trim().isEmpty;

  /// The parent directory of [path], or null.
  static String? parentDirectoryOf(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf('\\');
    final cut = slash > backslash ? slash : backslash;
    return cut > 0 ? path.substring(0, cut) : null;
  }

  /// Joins path segments with the host separator.
  ///
  /// [b] may be a relative path (`data/settings/providers.json`), so its own
  /// separators are normalised too — otherwise the result mixes `/` and `\` on
  /// Windows and no path comparison against it can succeed.
  static String joinConfigPath(String a, String b) {
    final rel = b.replaceAll(RegExp(r'[\\/]'), Platform.pathSeparator);
    if (a.endsWith('/') || a.endsWith('\\')) return '$a$rel';
    return '$a${Platform.pathSeparator}$rel';
  }
}

/// True when [path]'s immediate parent object already exists in [text].
///
/// Derived rather than passed by hand: adapters kept forgetting it, and without
/// it a revert leaves `{"provider":{"tresor":{}}}` behind instead of the file the
/// user started with.
bool jsonParentExists(String text, List<String> path) {
  final parentPath = path.sublist(0, path.length - 1);
  if (parentPath.isEmpty) return true;
  if (text.isEmpty) return false;
  try {
    return scanJson(text).containsKey(jsonNodeKey(parentPath));
  } on JsonParseException {
    return false;
  }
}

/// True when [table] does not exist yet in [text], so its creation must be undone
/// on revert.
bool tableCreatedByUs(String text, String table) {
  if (table.isEmpty) return false;
  if (text.isEmpty) return true;
  try {
    return !scanToml(text).tables.containsKey(table);
  } on TomlEditException {
    return false;
  }
}

/// [value] parsed into a JSON list for writing, or an empty list.
List<String> jsonListOf(String? value) {
  if (value == null || value.isEmpty) return const [];
  return value.split(',').where((e) => e.isNotEmpty).toList();
}

/// Which glyph a row shows. An enum so the model layer stays free of Flutter
/// types.
enum IconKind { terminal, code, database, wand }

class _PlannedWrite {
  final ConfigDocument document;
  final String body;

  const _PlannedWrite({required this.document, required this.body});
}

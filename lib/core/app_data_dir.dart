import 'dart:io';

/// Directory TresorOne owns for daemon-adjacent state.
///
/// Sits next to the executable (`<exe dir>/Tresor`) so the local-mode install
/// (`tresor` binary, `tresor.version`, `tresor_local.yaml`, `tresor_local.db`)
/// and everything else TresorOne writes about a daemon live in one folder.
///
/// Deliberately *not* `path_provider`'s application-support directory: on
/// desktop that resolves to a different sandbox than the executable, which
/// would split the daemon's data from its configuration and make "back up my
/// Tresor folder" mean two folders.
Directory tresorAppDataDir({String? override}) {
  final path =
      override ??
      '${Directory(Platform.resolvedExecutable).parent.path}/Tresor';
  return Directory(path);
}

/// [tresorAppDataDir], creating it if needed.
Future<String> ensureTresorAppDataDir({String? override}) async {
  final dir = tresorAppDataDir(override: override);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir.path;
}

/// Directory holding the user's skill **library** — one folder per skill.
///
/// Sits at `<exe dir>/skills`, deliberately a *sibling* of `Tresor/` rather
/// than inside it: `Tresor/` is daemon state that a "reset local mode" can
/// remove, while skills are the user's own authored work. Two lifetimes, two
/// folders.
///
/// Still not `path_provider` — same reasoning as [tresorAppDataDir].
Directory tresorSkillsDir({String? override}) {
  final path =
      override ??
      '${Directory(Platform.resolvedExecutable).parent.path}/skills';
  return Directory(path);
}

/// [tresorSkillsDir], creating it if needed.
Future<String> ensureTresorSkillsDir({String? override}) async {
  final dir = tresorSkillsDir(override: override);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir.path;
}

/// Directory holding the user's MCP server **library** index.
///
/// `<exe dir>/mcp`, a sibling of `skills/` and of `Tresor/` for the same
/// reason: the link table is the user's own, and a "reset local mode" wipes
/// `Tresor/` alone. The servers themselves live in the agents' own config
/// files; this folder only remembers what TresorOne was told about them.
Directory tresorMcpDir({String? override}) {
  final path =
      override ?? '${Directory(Platform.resolvedExecutable).parent.path}/mcp';
  return Directory(path);
}

/// [tresorMcpDir], creating it if needed.
Future<String> ensureTresorMcpDir({String? override}) async {
  final dir = tresorMcpDir(override: override);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir.path;
}

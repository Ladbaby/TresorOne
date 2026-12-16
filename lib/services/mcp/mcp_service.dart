/// What each agent currently has, and what writing a server would change.
///
/// Stateless by design (index in, index out), the same shape as
/// [SkillsService]: the index is `servers.json`, the truth about any one agent
/// is its own config file, and this class is the only place the two are
/// compared. Nothing here invents a directory or a file: a target whose config
/// directory does not exist simply has no placements.
library;

import 'dart:io';

import '../../models/client_profile.dart';
import '../../models/mcp_server.dart';
import '../config_edit/atomic_file.dart';
import 'mcp_config_writer.dart';
import 'mcp_targets.dart';

/// What an agent's entry for a server currently is.
enum McpPlacementKind {
  /// Nothing under that name.
  absent,

  /// Present, and exactly what we would write.
  ours,

  /// Present but different — someone edited it, or it is an older version of
  /// ours. Applying rewrites it.
  stale,

  /// Present and different, and we have no record of writing it (the user's
  /// own entry). Applying still rewrites it, because the library server is the
  /// one the user is editing; removing the library server leaves it alone.
  foreign,

  /// The agent cannot take a server of this transport (remote on a command-only
  /// agent).
  unsupported,

  /// The agent's directory exists but its config file cannot be written.
  dirUnwritable,
}

/// One agent's state for one library server.
class McpPlacement {
  final String targetId;

  /// The file this target's servers live in, when the agent has run here.
  final String? path;

  final McpPlacementKind kind;

  const McpPlacement({
    required this.targetId,
    this.path,
    this.kind = McpPlacementKind.absent,
  });

  bool get isOurs =>
      kind == McpPlacementKind.ours || kind == McpPlacementKind.stale;

  /// True when there is an entry there that this app would take out.
  bool get presentAtAll =>
      kind != McpPlacementKind.absent &&
      kind != McpPlacementKind.unsupported &&
      kind != McpPlacementKind.dirUnwritable;
}

/// One library server joined with the agents' current entries.
class McpServerView {
  final McpServer server;

  final List<McpPlacement> placements;

  const McpServerView({required this.server, this.placements = const []});

  McpPlacement? placementFor(String targetId) {
    for (final p in placements) {
      if (p.targetId == targetId) return p;
    }
    return null;
  }

  /// Agent ids whose entry is present and right now.
  List<String> get placedTargets => [
    for (final p in placements)
      if (p.kind == McpPlacementKind.ours) p.targetId,
  ];
}

/// A server an agent already has, which the library does not.
///
/// The mirror of magpie's `Found`: every agent config entry the library cannot
/// manage yet, folded by name across agents.
class FoundMcpServer {
  final McpServer server;

  /// Target ids that already have an entry under this name.
  final List<String> agents;

  const FoundMcpServer({required this.server, this.agents = const []});

  String get name => server.name;
}

/// One change a write would make to one file.
class McpWrite {
  /// The file being written.
  final String path;

  /// The target it belongs to.
  final String targetId;

  final String serverName;

  /// The file's text before and after. [before] is empty when the file does
  /// not exist yet.
  final String before;
  final String after;

  final bool creates;

  /// True when this takes an entry out rather than writing one.
  final bool removes;

  const McpWrite({
    required this.path,
    required this.targetId,
    required this.serverName,
    required this.before,
    required this.after,
    this.creates = false,
    this.removes = false,
  });
}

/// The library on disk, plus the agents that can receive servers.
class McpService {
  final HostPaths host;

  /// The library root: the index file's folder.
  final String libraryDir;

  final List<McpTarget> targets;

  const McpService({
    required this.host,
    required this.libraryDir,
    required this.targets,
  });

  // ==========================================================================
  // Scanning
  // ==========================================================================

  /// Every library server, joined with the agents' current entries.
  ///
  /// A missing library folder yields the servers the index remembers and
  /// **creates nothing** — the first run must not leave a folder behind.
  Future<List<McpServerView>> scan(McpServersSnapshot index) async {
    final out = <McpServerView>[];
    for (final server in index.servers) {
      out.add(
        McpServerView(server: server, placements: await _placementsFor(server)),
      );
    }
    out.sort(
      (a, b) =>
          a.server.name.toLowerCase().compareTo(b.server.name.toLowerCase()),
    );
    return out;
  }

  Future<List<McpPlacement>> _placementsFor(McpServer server) async {
    final out = <McpPlacement>[];
    for (final target in targets) {
      final path = resolveMcpFile(target, host);
      if (path == null) continue;
      if (!mcpTargetSupports(target, server)) {
        out.add(
          McpPlacement(
            targetId: target.id,
            path: path,
            kind: McpPlacementKind.unsupported,
          ),
        );
        continue;
      }
      final doc = await readConfigDocument(path);
      final entries = readMcpEntries(doc.text, target.format);
      final existing = entries[server.name];
      if (existing == null) {
        out.add(McpPlacement(targetId: target.id, path: path));
        continue;
      }
      final same = existing.sameEntryAs(server);
      out.add(
        McpPlacement(
          targetId: target.id,
          path: path,
          kind: same
              ? McpPlacementKind.ours
              // The library holds the server by this name, so an entry that
              // differs is an older copy of ours, not a stranger's: applying
              // rewrites it. `foreign` is reserved for a name we do not manage,
              // which shows up in [foundServers] instead.
              : McpPlacementKind.stale,
        ),
      );
    }
    return out;
  }

  /// Every agent config entry the library does not know about, by name.
  ///
  /// Folded across agents: one candidate per name, listing every agent that
  /// already has it, the way magpie's `Found.Others` does.
  Future<List<FoundMcpServer>> foundServers(McpServersSnapshot index) async {
    final known = {for (final s in index.servers) s.name.toLowerCase()};
    final byName = <String, FoundMcpServer>{};
    for (final target in targets) {
      final path = resolveMcpFile(target, host);
      if (path == null) continue;
      final doc = await readConfigDocument(path);
      final entries = readMcpEntries(doc.text, target.format);
      for (final e in entries.entries) {
        final key = e.key.toLowerCase();
        if (known.contains(key)) continue;
        final existing = byName[key];
        if (existing == null) {
          byName[key] = FoundMcpServer(
            server: e.value.copyWith(name: e.key),
            agents: [target.id],
          );
        } else {
          byName[key] = FoundMcpServer(
            server: existing.server,
            agents: [...existing.agents, target.id],
          );
        }
      }
    }
    final out = byName.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  // ==========================================================================
  // Writing
  // ==========================================================================

  /// What applying [server] to [wantedTargetIds] would change, without
  /// touching disk.
  ///
  /// One [McpWrite] per file that would change, in target order; targets the
  /// agent cannot take or cannot reach are skipped. Used for the confirmation
  /// preview.
  Future<List<McpWrite>> planApply(
    McpServer server, {
    required List<String> wantedTargetIds,
  }) async {
    final out = <McpWrite>[];
    for (final target in targets) {
      if (!wantedTargetIds.contains(target.id)) continue;
      final path = resolveMcpFile(target, host);
      if (path == null) continue;
      if (!mcpTargetSupports(target, server)) continue;
      final doc = await readConfigDocument(path);
      final entries = readMcpEntries(doc.text, target.format);
      final existing = entries[server.name];
      if (existing != null && existing.sameEntryAs(server)) continue;
      String after;
      try {
        after = putMcpEntry(doc.text, target.format, server);
      } on Object {
        // Unscannable file: the caller reports it rather than writing.
        continue;
      }
      if (after == doc.text) continue;
      out.add(
        McpWrite(
          path: path,
          targetId: target.id,
          serverName: server.name,
          before: doc.text,
          after: after,
          creates: !doc.exists,
        ),
      );
    }
    return out;
  }

  /// What unticking [wantedTargetIds] would remove for [server].
  ///
  /// Only the entries this app would take out: a target that is not in
  /// [currentTargetIds] (or not in [wantedTargetIds]) and still has an entry is
  /// a removal. A target whose entry is not there is skipped.
  Future<List<McpWrite>> planSync(
    McpServer server, {
    required List<String> wantedTargetIds,
    required List<String> currentTargetIds,
  }) async {
    final toRemove = currentTargetIds
        .where((id) => !wantedTargetIds.contains(id))
        .toList();
    if (toRemove.isEmpty) return const [];
    return planRemove(server.name, targetIds: toRemove);
  }

  /// What removing [name] from [targetIds] would change.
  Future<List<McpWrite>> planRemove(
    String name, {
    required List<String> targetIds,
  }) async {
    final out = <McpWrite>[];
    for (final target in targets) {
      if (!targetIds.contains(target.id)) continue;
      final path = resolveMcpFile(target, host);
      if (path == null) continue;
      final doc = await readConfigDocument(path);
      final entries = readMcpEntries(doc.text, target.format);
      if (!entries.containsKey(name)) continue;
      String after;
      try {
        after = removeMcpEntry(doc.text, target.format, name);
      } on Object {
        continue;
      }
      if (after == doc.text) continue;
      out.add(
        McpWrite(
          path: path,
          targetId: target.id,
          serverName: name,
          before: doc.text,
          after: after,
          removes: true,
        ),
      );
    }
    return out;
  }

  /// Writes the planned changes to disk, atomically, one file at a time.
  ///
  /// A write [McpWrite.after] of null deletes nothing — removal is an empty
  /// body — so this only ever replaces a config file's text. Throws
  /// [FileSystemException] on an unwritable file; files written before the
  /// failure stay written, which the page reports as a partial apply.
  Future<void> apply(List<McpWrite> writes) async {
    for (final w in writes) {
      final doc = await readConfigDocument(w.path);
      await writeConfigDocumentAtomic(doc, w.after);
    }
  }

  /// Removes [name] from every agent that has it (whether or not the library
  /// listed that agent) — what deleting a library server does.
  Future<List<McpWrite>> planRemoveEverywhere(String name) async {
    final ids = <String>[];
    for (final target in targets) {
      if (resolveMcpFile(target, host) != null) ids.add(target.id);
    }
    return planRemove(name, targetIds: ids);
  }
}

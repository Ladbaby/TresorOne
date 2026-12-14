import '../../models/client_profile.dart';
import 'aider_adapter.dart';
import 'claude_code_adapter.dart';
import 'client_adapter.dart';
import 'cline_adapter.dart';
import 'codex_adapter.dart';
import 'copilot_cli_adapter.dart';
import 'crush_adapter.dart';
import 'cursor_cli_adapter.dart';
import 'droid_adapter.dart';
import 'gemini_cli_adapter.dart';
import 'kimi_adapter.dart';
import 'opencode_adapter.dart';
import 'pi_adapter.dart';
import 'qwen_code_adapter.dart';
import 'vibe_adapter.dart';
import 'zed_adapter.dart';

/// The adapters this build ships, in display order.
///
/// Adding a client is one spec plus one line here; nothing in the UI or the
/// writer changes.
List<ClientProfileAdapter> defaultClientAdapters() => const [
  ClaudeCodeAdapter(),
  CodexAdapter(),
  GeminiCliAdapter(),
  OpenCodeAdapter(),
  AiderAdapter(),
  ZedAdapter(),
  CursorCliAdapter(),
  KimiAdapter(),
  VibeAdapter(),
  CopilotCliAdapter(),
  QwenCodeAdapter(),
  DroidAdapter(),
  CrushAdapter(),
  ClineAdapter(),
  PiAdapter(),
];

/// Result of one apply/revert pass over one or more clients.
class ClientOpResult {
  /// Client ids that changed on disk.
  final List<String> succeeded;

  /// clientId → error message.
  final Map<String, String> failed;

  const ClientOpResult({this.succeeded = const [], this.failed = const {}});

  bool get isEmpty => succeeded.isEmpty && failed.isEmpty;
}

/// Audits, applies and reverts client configs against one gateway target.
///
/// Holds no state of its own: the snapshot is passed in and handed back through
/// a callback, so the Riverpod layer owns persistence.
class ClientProfilesService {
  final HostPaths host;
  final List<ClientProfileAdapter> adapters;

  ClientProfilesService({
    required this.host,
    List<ClientProfileAdapter>? adapters,
  }) : adapters = adapters ?? defaultClientAdapters();

  /// Read-only audit of every adapter.
  List<ClientAudit> auditAll(
    ClientProfilesSnapshot snapshot,
    ClientTarget? target,
  ) {
    return [
      for (final adapter in adapters)
        adapter.computeAudit(
          host: host,
          target: target,
          applied: snapshot.applied[adapter.id],
          stash: snapshot.stash,
        ),
    ];
  }

  /// The audit for one client id, or null when it is unknown.
  ClientAudit? auditOne(
    ClientProfilesSnapshot snapshot,
    ClientTarget? target,
    String clientId,
  ) {
    final adapter = adapterFor(clientId);
    if (adapter == null) return null;
    return adapter.computeAudit(
      host: host,
      target: target,
      applied: snapshot.applied[clientId],
      stash: snapshot.stash,
    );
  }

  ClientProfileAdapter? adapterFor(String clientId) {
    for (final adapter in adapters) {
      if (adapter.id == clientId) return adapter;
    }
    return null;
  }

  /// Exact before/after text for the confirmation dialog.
  Future<List<FilePreview>> preview(ClientAudit audit) async {
    final adapter = adapterFor(audit.clientId);
    if (adapter == null) return const [];
    return adapter.preview(audit);
  }

  /// The before/after text a revert of [audit] would produce. Never writes.
  Future<List<FilePreview>> previewRevert(
    ClientAudit audit,
    Map<String, StashEntry> stash,
  ) async {
    final adapter = adapterFor(audit.clientId);
    if (adapter == null) return const [];
    return adapter.previewRevert(audit, stash);
  }

  /// Applies [clientIds] (all applicable when null).
  ///
  /// One client's failure does not abort the rest: they are independent files and
  /// a locked Codex config must not stop Claude Code from being rewired. Within a
  /// client the write is all-or-nothing (see [ClientProfileAdapter.apply]).
  Future<ClientOpResult> apply({
    required ClientProfilesSnapshot snapshot,
    required ClientTarget target,
    required Future<void> Function(ClientProfilesSnapshot) onSnapshot,
    Iterable<String>? clientIds,
  }) async {
    final succeeded = <String>[];
    final failed = <String, String>{};
    var current = snapshot;

    for (final adapter in _selected(clientIds)) {
      final audit = adapter.computeAudit(
        host: host,
        target: target,
        applied: current.applied[adapter.id],
        stash: current.stash,
      );
      if (!audit.canApply && !(audit.installed && audit.hasChanges)) continue;
      try {
        await adapter.apply(
          audit: audit,
          stash: current.stash,
          onStash: (_) {}, // applied below, once the whole client succeeded
        );
        current = current.copyWith(
          stash: _stashAfterApply(current.stash, audit),
          applied: {
            ...current.applied,
            adapter.id: ClientApplyRecord(
              clientId: adapter.id,
              appliedAt: DateTime.now(),
              endpoint: target.baseUrl,
              model: target.model,
              values: {
                for (final patch in audit.patches)
                  if (patch.desiredValue != null)
                    patch.fieldKey: patch.desiredValue!,
              },
            ),
          },
        );
        await onSnapshot(current);
        succeeded.add(adapter.id);
      } on Object catch (error) {
        failed[adapter.id] = '$error';
      }
    }
    return ClientOpResult(succeeded: succeeded, failed: failed);
  }

  /// Reverts [clientIds] (all clients with a stash or an applied record when null).
  Future<ClientOpResult> revert({
    required ClientProfilesSnapshot snapshot,
    required ClientTarget? target,
    required Future<void> Function(ClientProfilesSnapshot) onSnapshot,
    Iterable<String>? clientIds,
  }) async {
    final succeeded = <String>[];
    final failed = <String, String>{};
    var current = snapshot;

    for (final adapter in _selected(clientIds)) {
      final audit = adapter.computeAudit(
        host: host,
        target: target,
        applied: current.applied[adapter.id],
        stash: current.stash,
      );
      // The stash — not the audit — decides whether there is anything to undo:
      // with no gateway key selected the audit produces no patches at all, and
      // revert must still run.
      final hasStash = current.stash.keys.any(
        (k) => k.startsWith('${adapter.id}.'),
      );
      if (!hasStash) continue;
      try {
        var stash = current.stash;
        await adapter.revert(
          audit: audit,
          stash: stash,
          onStash: (next) => stash = next,
        );
        final applied = Map<String, ClientApplyRecord>.of(current.applied)
          ..remove(adapter.id);
        current = current.copyWith(stash: stash, applied: applied);
        await onSnapshot(current);
        succeeded.add(adapter.id);
      } on Object catch (error) {
        failed[adapter.id] = '$error';
      }
    }
    return ClientOpResult(succeeded: succeeded, failed: failed);
  }

  /// Stash entries after applying [audit], keeping originals from earlier
  /// applies intact.
  Map<String, StashEntry> _stashAfterApply(
    Map<String, StashEntry> stash,
    ClientAudit audit,
  ) {
    final adapter = adapterFor(audit.clientId);
    final next = Map<String, StashEntry>.of(stash);
    for (final patch in audit.patches) {
      // Re-applying must keep the FIRST original, never our own value.
      if (next.containsKey(patch.fieldKey)) continue;
      next[patch.fieldKey] =
          adapter?.stashEntryFor(patch) ??
          StashEntry(
            original: patch.currentValue,
            hadKey: patch.currentValue != null,
            createdParent: patch.createdParent,
          );
    }
    return next;
  }

  Iterable<ClientProfileAdapter> _selected(Iterable<String>? clientIds) {
    if (clientIds == null) return adapters;
    final wanted = clientIds.toSet();
    return adapters.where((a) => wanted.contains(a.id));
  }
}

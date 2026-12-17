import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/folder_open.dart';
import '../../core/fonts.dart';
import '../../core/platform.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/mcp_server.dart';
import '../../providers/mcp_servers_provider.dart';
import '../../services/mcp/mcp_check.dart';
import '../../services/mcp/mcp_service.dart';
import '../../models/skill.dart' show SkillOperationLine;
import '../../services/mcp/mcp_targets.dart';
import '../../widgets/agent_toggle_chip.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/settings_primitives.dart';
import 'mcp_discover_section.dart';
import 'mcp_server_editor_sheet.dart';
import 'settings_pages.dart';

/// Desktop-only MCP server management: one list of servers on this machine,
/// written into the agents you tick.
///
/// The page never writes on its own: every path that changes something on disk
/// goes through the confirmation dialog first, because what it writes lives in
/// a config file the app cannot show afterwards.
class McpServersPage extends SettingsSubPage {
  const McpServersPage({super.key});

  @override
  String title(AppLocalizations l10n) => l10n.settingsMcpServersTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(mcpServersViewProvider);

    return viewAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _ErrorBody(error: error),
      data: (view) => _McpBody(view: view),
    );
  }
}

class _ErrorBody extends ConsumerWidget {
  final Object error;

  const _ErrorBody({required this.error});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      children: [
        Text(l10n.settingsMcpServersLoadError('$error')),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => ref.read(mcpServersViewProvider.notifier).rescan(),
          icon: const Icon(Icons.refresh),
          label: Text(l10n.settingsMcpServersRescan),
        ),
      ],
    );
  }
}

class _McpBody extends ConsumerStatefulWidget {
  final McpOverview view;

  const _McpBody({required this.view});

  @override
  ConsumerState<_McpBody> createState() => _McpBodyState();
}

class _McpBodyState extends ConsumerState<_McpBody> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = widget.view;
    final needle = _query.text.trim().toLowerCase();
    final servers = needle.isEmpty
        ? view.servers
        : [
            for (final v in view.servers)
              if (v.server.name.toLowerCase().contains(needle) ||
                  v.server.display.toLowerCase().contains(needle))
                v,
          ];

    final message = _messageText(l10n, view.message);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null) ...[
          _Banner(
            message: message,
            isError: view.message?.startsWith('opFailed') ?? false,
          ),
          const SizedBox(height: 16),
        ],
        if (view.found.isNotEmpty) ...[
          _FoundServers(view: view),
          const SizedBox(height: 24),
        ],
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                label: l10n.settingsMcpServersLibrarySection,
                icon: Icons.hub_outlined,
                tooltip: l10n.settingsMcpServersTooltip,
              ),
            ),
            FilledButton.icon(
              onPressed: view.busy
                  ? null
                  : () => showCreateMcpServerDialog(context, ref, const []),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.settingsMcpServersAdd),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: l10n.settingsMcpServersCheckAll,
              onPressed: view.busy || view.servers.isEmpty
                  ? null
                  : () => ref.read(mcpServersViewProvider.notifier).checkAll(),
              icon: const Icon(Icons.network_check, size: 20),
            ),
            TextButton.icon(
              onPressed: () async {
                final ok = await revealFolder(ref, view.libraryDir);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.settingsMcpServersOpenFolderFailed(
                          toNativePath(view.libraryDir),
                        ),
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.folder_open_outlined, size: 16),
              label: Text(l10n.settingsOpenFolder),
            ),
            IconButton(
              tooltip: l10n.settingsMcpServersRescan,
              onPressed: view.busy
                  ? null
                  : () => ref.read(mcpServersViewProvider.notifier).rescan(),
              icon: view.busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (view.servers.isNotEmpty) ...[
          TextField(
            controller: _query,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: l10n.settingsMcpServersSearchHint,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
        ],
        if (view.servers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
              title: l10n.settingsMcpServersEmptyTitle,
              message: l10n.settingsMcpServersEmptyBody,
              icon: Icons.hub_outlined,
            ),
          )
        else if (servers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(l10n.settingsMcpServersSearchEmpty),
          )
        else
          for (final entry in servers)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ServerRow(view: entry, overview: view),
            ),
        const SizedBox(height: 24),
        const McpDiscoverSection(),
        if (view.unavailableTargets.isNotEmpty) ...[
          const SizedBox(height: 16),
          _UnavailableTargets(view: view),
        ],
      ],
    );
  }
}

/// The outcome of the last write, in one line above the page.
class _Banner extends StatelessWidget {
  final String message;
  final bool isError;

  const _Banner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = isError ? scheme.errorContainer : scheme.secondaryContainer;
    final ink = isError ? scheme.onErrorContainer : scheme.onSecondaryContainer;

    return Container(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            size: 18,
            color: ink,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// Servers agents already have that the library does not manage.
class _FoundServers extends ConsumerStatefulWidget {
  final McpOverview view;

  const _FoundServers({required this.view});

  @override
  ConsumerState<_FoundServers> createState() => _FoundServersState();
}

class _FoundServersState extends ConsumerState<_FoundServers> {
  bool _busy = false;

  Future<void> _bringIn(List<FoundMcpServer> picked) async {
    if (_busy || picked.isEmpty) return;
    final l10n = context.l10n;
    final confirmed = await showOperationPreviewDialog(
      context,
      title: picked.length == 1
          ? l10n.settingsMcpServersFoundBringIn
          : l10n.settingsMcpServersFoundBringInAll,
      lines: [
        for (final f in picked)
          SkillOperationLine(
            path: toNativePath(_p(widget.view.libraryDir, 'servers.json')),
            description: l10n.settingsMcpServersFoundTitles(
              _agentNames(l10n, f.agents),
            ),
          ),
      ],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    await ref.read(mcpServersViewProvider.notifier).adoptFound(picked);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final found = widget.view.found;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                label: l10n.settingsMcpServersFoundSection,
                icon: Icons.travel_explore_outlined,
                tooltip: l10n.settingsMcpServersFoundNote,
              ),
            ),
            if (found.length > 1)
              TextButton.icon(
                onPressed: _busy ? null : () => _bringIn(found),
                icon: const Icon(Icons.playlist_add, size: 18),
                label: Text(l10n.settingsMcpServersFoundBringInAll),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.settingsMcpServersFoundCount(found.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final server in found)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _FoundRow(
              found: server,
              busy: _busy,
              onBringIn: () => _bringIn([server]),
            ),
          ),
      ],
    );
  }
}

class _FoundRow extends StatelessWidget {
  final FoundMcpServer found;
  final bool busy;
  final VoidCallback onBringIn;

  const _FoundRow({
    required this.found,
    required this.busy,
    required this.onBringIn,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // The agents that already have this server, as the same brand chips the
    // library rows use.
    final holders = [
      for (final id in found.agents)
        for (final target in defaultMcpTargets())
          if (target.id == id) target,
    ];

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.hub_outlined, size: 20, color: scheme.tertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  found.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: busy ? null : onBringIn,
                child: Text(l10n.settingsMcpServersFoundBringIn),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            found.server.display,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFamily: monoFontFamilyFor(theme.platform),
            ),
          ),
          if (holders.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              l10n.settingsMigrationAgents,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final target in holders)
                  // Status, not a choice: the chip shows the brand mark and stays
                  // unticked, with no tap of its own.
                  AgentToggleChip(
                    label: target.displayName,
                    iconSlug: target.iconSlug,
                    selected: false,
                    onTap: null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One server: its address, health, and the agent chips that hand it out.
class _ServerRow extends ConsumerStatefulWidget {
  final McpServerView view;
  final McpOverview overview;

  const _ServerRow({required this.view, required this.overview});

  @override
  ConsumerState<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends ConsumerState<_ServerRow> {
  bool _busy = false;

  McpServer get server => widget.view.server;

  Future<void> _toggleTarget(McpTarget target) async {
    if (_busy) return;
    final placement = widget.view.placementFor(target.id);
    final on =
        placement?.kind == McpPlacementKind.ours ||
        placement?.kind == McpPlacementKind.stale;
    final wanted = on
        ? [
            for (final id in server.agents)
              if (id != target.id) id,
          ]
        : [...server.agents, target.id];
    await _confirmAndRun(
      title: target.displayName,
      paths: [if (placement?.path != null) placement!.path!],
      description: on
          ? context.l10n.settingsMcpServersWillRemove(server.name)
          : context.l10n.settingsMcpServersWillWrite(server.name),
      creates: !on,
      run: () => ref
          .read(mcpServersViewProvider.notifier)
          .setAgents(server.name, wanted),
    );
  }

  Future<void> _confirmAndRun({
    required String title,
    required List<String> paths,
    required String description,
    required bool creates,
    required Future<void> Function() run,
  }) async {
    final confirmed = await showOperationPreviewDialog(
      context,
      title: title,
      lines: [
        for (final path in paths)
          SkillOperationLine(
            path: toNativePath(path),
            description: description,
            creates: creates,
          ),
      ],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    await run();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleHidden(bool on) async {
    if (_busy) return;
    final name = server.name;
    final l10n = context.l10n;
    final planned = await ref
        .read(mcpServersViewProvider.notifier)
        .planHidden(name, !on);
    if (!mounted) return;
    await _confirmAndRun(
      title: name,
      paths: [for (final w in planned) w.path],
      description: on
          ? l10n.settingsMcpServersWillWrite(name)
          : l10n.settingsMcpServersWillRemove(name),
      creates: on,
      run: () => ref.read(mcpServersViewProvider.notifier).setHidden(name, !on),
    );
  }

  Future<void> _confirmDelete() async {
    final l10n = context.l10n;
    final name = server.name;
    final planned = await ref
        .read(mcpServersViewProvider.notifier)
        .planDelete(name);
    if (!mounted) return;
    final ok = await showConfirmDialog(
      context: context,
      title: l10n.settingsMcpServersDeleteTitle(name),
      message: [
        l10n.settingsMcpServersDeleteBody(server.agents.length),
        if (planned.isNotEmpty) ...[
          '',
          for (final w in planned) toNativePath(w.path),
        ],
      ].join('\n'),
      confirmText: l10n.actionDelete,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await ref.read(mcpServersViewProvider.notifier).deleteServer(name);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final placement = widget.view.placementFor;
    final stale = [
      for (final p in widget.view.placements)
        if (p.kind == McpPlacementKind.stale) p.targetId,
    ];
    final unsupported = [
      for (final p in widget.view.placements)
        if (p.kind == McpPlacementKind.unsupported) p.targetId,
    ];

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _HealthDot(
                name: server.name,
                check: widget.overview.checks[server.name],
                checking: widget.overview.checking.contains(server.name),
                onTap: () => ref
                    .read(mcpServersViewProvider.notifier)
                    .check(server.name),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      server.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (server.hidden)
                      _TagText(
                        l10n.settingsMcpServersTagOff,
                        scheme.onSurfaceVariant,
                      ),
                    if (stale.isNotEmpty)
                      _TagText(
                        l10n.settingsMcpServersTagStale,
                        scheme.tertiary,
                      ),
                  ],
                ),
              ),
              Switch(
                value: !server.hidden,
                onChanged: _busy ? null : (on) => _toggleHidden(on),
              ),
              IconButton(
                tooltip: l10n.settingsMcpServersEditTitle(server.name),
                onPressed: _busy
                    ? null
                    : () => showEditMcpServerDialog(context, ref, server),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
              IconButton(
                tooltip: l10n.settingsMcpServersRemove,
                onPressed: _busy ? null : _confirmDelete,
                icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            server.display,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFamily: monoFontFamilyFor(theme.platform),
            ),
          ),
          if (server.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              server.note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          _CheckLine(
            name: server.name,
            check: widget.overview.checks[server.name],
            checking: widget.overview.checking.contains(server.name),
          ),
          if (widget.overview.availableTargets.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final target in widget.overview.availableTargets)
                  _chipFor(target, l10n, placement, unsupported),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipFor(
    McpTarget target,
    AppLocalizations l10n,
    McpPlacement? Function(String) placementFor,
    List<String> unsupported,
  ) {
    final p = placementFor(target.id);
    final untakeable = unsupported.contains(target.id);
    return AgentToggleChip(
      label: target.displayName,
      iconSlug: target.iconSlug,
      selected:
          p?.kind == McpPlacementKind.ours || p?.kind == McpPlacementKind.stale,
      foreign: untakeable,
      busy: _busy,
      tooltip: untakeable
          ? l10n.settingsMcpServersTagUnsupported
          : (p?.path == null ? null : toNativePath(p!.path!)),
      onTap: () => _toggleTarget(target),
    );
  }
}

/// The dot next to a server's name: grey when never checked, green when the
/// server answered, amber on auth, red on error. Tapping re-checks.
class _HealthDot extends StatelessWidget {
  final String name;
  final McpCheckResult? check;
  final bool checking;
  final VoidCallback onTap;

  const _HealthDot({
    required this.name,
    required this.check,
    required this.checking,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = switch (check?.state) {
      McpCheckState.ok => Colors.green,
      McpCheckState.auth => Colors.orange,
      McpCheckState.error => scheme.error,
      null => scheme.outlineVariant,
    };
    return Tooltip(
      message: context.l10n.settingsMcpServersCheckChecking,
      child: InkWell(
        onTap: checking ? null : onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: checking
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
        ),
      ),
    );
  }
}

/// One line under a server's address: what its last check found, plus the tool
/// names when it listed any.
class _CheckLine extends StatefulWidget {
  final String name;
  final McpCheckResult? check;
  final bool checking;

  const _CheckLine({
    required this.name,
    required this.check,
    required this.checking,
  });

  @override
  State<_CheckLine> createState() => _CheckLineState();
}

class _CheckLineState extends State<_CheckLine> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final check = widget.check;

    if (widget.checking) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          l10n.settingsMcpServersCheckChecking,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    if (check == null) return const SizedBox.shrink();

    final label = switch (check.state) {
      McpCheckState.ok => l10n.settingsMcpServersCheckOk(check.tools),
      McpCheckState.auth => l10n.settingsMcpServersCheckAuth,
      McpCheckState.error => l10n.settingsMcpServersCheckError(
        _whyText(l10n, check.why),
      ),
    };
    final ink = check.state == McpCheckState.error
        ? scheme.error
        : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall?.copyWith(color: ink)),
          if (check.toolList.isNotEmpty) ...[
            const SizedBox(height: 2),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              dense: true,
              title: Text(
                l10n.settingsMcpServersCheckTools,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tool in check.toolList)
                        Tooltip(
                          message: tool.description,
                          child: _TagText(tool.name, scheme.secondary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _whyText(AppLocalizations l10n, String? why) => switch (why) {
  'notfound' => l10n.settingsMcpServersWhyNotfound,
  'start' => l10n.settingsMcpServersWhyStart,
  'exited' => l10n.settingsMcpServersWhyExited,
  'timeout' => l10n.settingsMcpServersWhyTimeout,
  'http' => l10n.settingsMcpServersWhyHttp,
  'refused' => l10n.settingsMcpServersWhyRefused,
  'unreachable' => l10n.settingsMcpServersWhyUnreachable,
  'protocol' => l10n.settingsMcpServersWhyProtocol,
  'novar' => l10n.settingsMcpServersWhyNovar,
  _ => l10n.settingsMcpServersWhyUnknown,
};

String? _messageText(AppLocalizations l10n, String? tag) {
  if (tag == null) return null;
  final colon = tag.indexOf(':');
  final kind = colon < 0 ? tag : tag.substring(0, colon);
  final detail = colon < 0 ? '' : tag.substring(colon + 1);
  switch (kind) {
    case 'opOk':
      final n = int.tryParse(detail) ?? 0;
      return l10n.settingsMcpServersOpOk(n);
    case 'adopted':
      final n = int.tryParse(detail) ?? 0;
      return l10n.settingsMcpServersAdopted(n);
    case 'serverDeleted':
      return l10n.settingsMcpServersDeleted(detail);
    case 'opFailed':
      return l10n.settingsMcpServersOpFailed(detail);
    default:
      return null;
  }
}

String _agentNames(AppLocalizations l10n, Iterable<String> ids) {
  final names = <String>[];
  for (final id in ids) {
    names.add(_targetName(l10n, id));
  }
  return names.where((n) => n.isNotEmpty).join(' · ');
}

String _targetName(AppLocalizations l10n, String id) {
  for (final target in defaultMcpTargets()) {
    if (target.id == id) return target.displayName;
  }
  return id;
}

String _p(String a, String b) {
  var head = a;
  while (head.endsWith('/') || head.endsWith('\\')) {
    head = head.substring(0, head.length - 1);
  }
  return '$head${Platform.pathSeparator}$b';
}

class _UnavailableTargets extends StatelessWidget {
  final McpOverview view;

  const _UnavailableTargets({required this.view});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final missing = view.unavailableTargets;

    // Folded away: the agents whose config folders are not on this machine are
    // a footnote to the list, so they stay behind a tile until asked for — then
    // as the same muted chips the servers' rows use, since a name pill reads at
    // a glance where a sentence per agent read like a log line.
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
          l10n.settingsMcpServersUnavailableAgents,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        subtitle: Text(
          l10n.settingsMcpServersUnsupportedCount(missing.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final target in missing)
                Tooltip(
                  message: l10n.settingsMcpServersUnsupportedTooltip(
                    target.displayName,
                  ),
                  child: AgentToggleChip(
                    label: target.displayName,
                    iconSlug: target.iconSlug,
                    selected: false,
                    missing: true,
                    onTap: null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TagText extends StatelessWidget {
  final String label;
  final Color color;

  const _TagText(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(color: color),
    );
  }
}

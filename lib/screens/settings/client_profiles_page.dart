import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fonts.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/client_profile.dart';
import '../../providers/client_profiles_provider.dart';
import '../../services/client_profiles/client_adapter.dart';
import '../../services/client_profiles/client_profiles_service.dart';
import '../../utils/model_candidates.dart';
import '../../widgets/client_app_icon.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/settings_primitives.dart';
import 'settings_pages.dart';

/// Desktop-only audit of AI coding tool configs on this machine.
///
/// The page never writes anything on its own: every path goes through the diff
/// preview, because the change lands in a file the app cannot show afterwards.
class ClientProfilesPage extends SettingsSubPage {
  const ClientProfilesPage({super.key});

  @override
  String title(AppLocalizations l10n) => l10n.settingsClientProfilesTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(clientProfilesViewProvider);

    return viewAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _ErrorBody(error: error),
      data: (view) => _ClientProfilesBody(view: view),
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
        Text(l10n.settingsClientProfilesLoadError('$error')),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () =>
              ref.read(clientProfilesViewProvider.notifier).rescan(),
          icon: const Icon(Icons.refresh),
          label: Text(l10n.settingsClientProfilesRescan),
        ),
      ],
    );
  }
}

class _ClientProfilesBody extends ConsumerWidget {
  final ClientProfilesOverview view;

  const _ClientProfilesBody({required this.view});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final applicable = view.applicable;
    final revertable = view.revertable;
    final installed = view.audits.where((a) => a.installed).toList();
    final other = view.audits.where((a) => !a.installed).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GatewaySummary(view: view),
        const SizedBox(height: 24),
        if (!view.hasApiKey) ...[_NoKeysBanner(), const SizedBox(height: 20)],
        _KeyAndModelPickers(view: view),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                label: l10n.settingsClientProfilesClientsSection,
                icon: Icons.apps,
                tooltip: l10n.settingsClientProfilesTooltip,
              ),
            ),
            IconButton(
              tooltip: l10n.settingsClientProfilesRescan,
              onPressed: () =>
                  ref.read(clientProfilesViewProvider.notifier).rescan(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (view.audits.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(l10n.settingsClientProfilesEmptyClients),
          )
        else ...[
          for (final audit in installed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ClientRow(audit: audit, view: view),
            ),
          // Uninstalled apps are reference, not work: fold them away so the list
          // stays short without hiding that they are supported.
          if (other.isNotEmpty) _UninstalledSection(audits: other, view: view),
        ],
        if (applicable.isNotEmpty || revertable.isNotEmpty) ...[
          const SizedBox(height: 8),
          _BulkActions(
            view: view,
            applicable: applicable,
            revertable: revertable,
          ),
        ],
      ],
    );
  }
}

/// Gateway URL and model the profiles would be pointed at.
class _GatewaySummary extends StatelessWidget {
  final ClientProfilesOverview view;

  const _GatewaySummary({required this.view});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final endpoint = view.baseUrl;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            label: l10n.settingsClientProfilesGatewaySection,
            icon: Icons.hub_outlined,
          ),
          const SizedBox(height: 8),
          if (endpoint == null)
            Text(
              l10n.settingsClientProfilesNotConnected,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          else
            SelectableText(
              endpoint,
              style: monoStyle(
                theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Blocking banner shown when the daemon has no `proxy_api_keys`.
class _NoKeysBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.key_off_outlined,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsClientProfilesNoKeysTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.settingsClientProfilesNoKeysBody,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      context.push<SettingsSubPage>('/settings/authentication'),
                  icon: const Icon(Icons.lock_outline),
                  label: Text(l10n.settingsClientProfilesOpenAuthSettings),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Picker for the existing daemon key and the model to write.
class _KeyAndModelPickers extends ConsumerWidget {
  final ClientProfilesOverview view;

  const _KeyAndModelPickers({required this.view});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.read(clientProfilesStateProvider.notifier);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: view.selectedKey,
            decoration: InputDecoration(
              labelText: l10n.settingsClientProfilesKeyLabel,
              helperText: l10n.settingsClientProfilesKeyHelper,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final key in view.apiKeys)
                DropdownMenuItem(value: key, child: Text(_maskKey(key))),
            ],
            onChanged: view.hasApiKey
                ? (value) => state.selectKey(value)
                : null,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: _ModelPicker(view: view)),
      ],
    );
  }

  /// Never render a full credential: this page may be shown over a screen share.
  String _maskKey(String key) {
    if (key.length <= 10) return '${key.substring(0, 2)}…';
    return '${key.substring(0, 4)}…${key.substring(key.length - 4)}';
  }
}

/// Model selector over both alias names and upstream model ids.
///
/// A plain [DropdownButtonFormField] is unusable here: a gateway with a few
/// providers has dozens of model ids, and the list scrolls in a way that makes
/// finding one slow. This opens a searchable sheet instead — type part of a name
/// and pick. Aliases are listed above model ids, with the upstream id as the
/// subtitle, so it is obvious which one survives an upstream change.
class _ModelPicker extends ConsumerWidget {
  final ClientProfilesOverview view;

  const _ModelPicker({required this.view});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final candidates = view.modelCandidates;
    final selected = view.selectedModel;
    final known = candidates.any((c) => c.value == selected);
    final candidate = known
        ? candidates.firstWhere((c) => c.value == selected)
        : null;

    return InkWell(
      onTap: candidates.isEmpty
          ? null
          : () async {
              final picked = await showModelPickerSheet(
                context,
                candidates: candidates,
                selected: selected,
              );
              if (picked == null) return;
              await ref
                  .read(clientProfilesStateProvider.notifier)
                  .selectModel(picked);
            },
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.settingsClientProfilesModelLabel,
          helperText: l10n.settingsClientProfilesModelHelper,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        isEmpty: selected == null || selected.isEmpty,
        child: selected == null || selected.isEmpty
            ? null
            : Row(
                children: [
                  Flexible(
                    child: Text(
                      selected,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  if (candidate != null && candidate.isAlias) ...[
                    const SizedBox(width: 8),
                    _PlainChip(label: l10n.settingsClientProfilesAliasChip),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Searchable model list. Returns the chosen value, or null when dismissed.
Future<String?> showModelPickerSheet(
  BuildContext context, {
  required List<ModelCandidate> candidates,
  required String? selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _ModelPickerSheet(candidates: candidates, selected: selected),
  );
}

class _ModelPickerSheet extends StatefulWidget {
  final List<ModelCandidate> candidates;
  final String? selected;

  const _ModelPickerSheet({required this.candidates, this.selected});

  @override
  State<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<_ModelPickerSheet> {
  late final TextEditingController _controller;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final matches = query.isEmpty
        ? widget.candidates
        : widget.candidates.where((c) => c.haystack.contains(query)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.settingsClientProfilesModelSearchHint,
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        l10n.settingsClientProfilesModelSearchEmpty,
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final candidate = matches[index];
                        final isSelected = candidate.value == widget.selected;
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          title: Text(candidate.value),
                          subtitle: candidate.detail == null
                              ? null
                              : Text(
                                  candidate.detail!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          trailing: candidate.isAlias
                              ? _PlainChip(
                                  label: l10n.settingsClientProfilesAliasChip,
                                )
                              : null,
                          onTap: () =>
                              Navigator.of(context).pop(candidate.value),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collapsed list of apps that are not installed on this machine.
///
/// Folded rather than hidden: a user who just installed one needs to see that it
/// is supported, and the count answers "is my tool on the list?" without opening
/// anything.
class _UninstalledSection extends StatelessWidget {
  final List<ClientAudit> audits;
  final ClientProfilesOverview view;

  const _UninstalledSection({required this.audits, required this.view});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Theme(
      // The rows already carry their own borders; drop the tile's dividers.
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 4),
        title: Text(
          l10n.settingsClientProfilesNotInstalledSection,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        subtitle: Text(
          l10n.settingsClientProfilesNotInstalledCount(audits.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          for (final audit in audits)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ClientRow(audit: audit, view: view),
            ),
        ],
      ),
    );
  }
}

/// One client: installation state, issues, and per-client Apply/Revert.
class _ClientRow extends ConsumerStatefulWidget {
  final ClientAudit audit;
  final ClientProfilesOverview view;

  const _ClientRow({required this.audit, required this.view});

  @override
  ConsumerState<_ClientRow> createState() => _ClientRowState();
}

class _ClientRowState extends ConsumerState<_ClientRow> {
  bool _busy = false;

  ClientAudit get audit => widget.audit;
  ClientProfilesOverview get view => widget.view;

  Future<void> _apply() async {
    final target = view.target;
    if (target == null) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(clientProfilesServiceProvider);
      final previews = await service.preview(audit);
      if (!mounted) return;
      final confirmed = await showDiffPreviewDialog(
        context,
        title: context.l10n.settingsClientProfilesConfirmApply(
          audit.displayName,
        ),
        previews: previews,
      );
      if (!confirmed || !mounted) return;
      final result = await ref
          .read(clientProfilesStateProvider.notifier)
          .apply(target: target, clientIds: [audit.clientId]);
      if (!mounted) return;
      _report(context, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revert() async {
    setState(() => _busy = true);
    try {
      final service = ref.read(clientProfilesServiceProvider);
      final previews = await service.previewRevert(audit, view.snapshot.stash);
      if (!mounted) return;
      final confirmed = await showDiffPreviewDialog(
        context,
        title: context.l10n.settingsClientProfilesConfirmRevert(
          audit.displayName,
        ),
        previews: previews,
      );
      if (!confirmed || !mounted) return;
      final result = await ref
          .read(clientProfilesStateProvider.notifier)
          .revert(clientIds: [audit.clientId]);
      if (!mounted) return;
      _report(context, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _report(BuildContext context, ClientOpResult result) {
    final l10n = context.l10n;
    final failure = result.failed[audit.clientId];
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failure != null
              ? l10n.settingsClientProfilesOperationFailed(
                  audit.displayName,
                  failure,
                )
              : l10n.settingsClientProfilesOperationOk(audit.displayName),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final blocked = audit.isBlocked;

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
              ClientAppIcon(
                slug: _iconSlug(audit.clientId),
                fallback: _icon(audit.clientId),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          audit.displayName,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(width: 8),
                        _StatusChip(audit: audit),
                        if (!audit.supportsEndpoint) ...[
                          const SizedBox(width: 6),
                          _PlainChip(
                            label: l10n.settingsClientProfilesModelOnly,
                          ),
                        ],
                      ],
                    ),
                    if (audit.primaryPath != null)
                      Text(
                        audit.primaryPath!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else ...[
                if (audit.canApply)
                  FilledButton(
                    onPressed: view.target == null ? null : _apply,
                    child: Text(l10n.settingsClientProfilesApply),
                  ),
                if (audit.canRevert)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: OutlinedButton(
                      onPressed: _revert,
                      child: Text(l10n.settingsClientProfilesRevert),
                    ),
                  ),
              ],
            ],
          ),
          for (final issue in audit.issues)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    issue.isBlocking ? Icons.error_outline : Icons.info_outline,
                    size: 16,
                    color: issue.isBlocking
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _issueText(l10n, issue),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: issue.isBlocking
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (audit.applied && audit.appliedEndpoint != null && !blocked)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.settingsClientProfilesAppliedTo(audit.appliedEndpoint!),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _issueText(AppLocalizations l10n, ClientIssue issue) {
    final detail = issue.detail;
    return switch (issue.kind) {
      ClientIssueKind.foreignProvider =>
        l10n.settingsClientProfilesIssueForeign(detail ?? ''),
      ClientIssueKind.multiLineToml => l10n.settingsClientProfilesIssueToml,
      ClientIssueKind.nestedYamlBlock => l10n.settingsClientProfilesIssueYaml,
      ClientIssueKind.fileUnparseable =>
        l10n.settingsClientProfilesIssueUnparseable(detail ?? ''),
      ClientIssueKind.fileLocked => l10n.settingsClientProfilesIssueLocked,
      ClientIssueKind.noProxyKey => l10n.settingsClientProfilesIssueNoKey,
      ClientIssueKind.notInstalled =>
        l10n.settingsClientProfilesIssueNotInstalled,
      ClientIssueKind.modelOnlyEndpoint =>
        l10n.settingsClientProfilesIssueModelOnly,
      ClientIssueKind.verifyFailed => l10n.settingsClientProfilesIssueVerify,
    };
  }

  /// Brand slug for [clientId], or null when the app has no Simple Icons entry.
  String? _iconSlug(String clientId) {
    for (final adapter in ref.read(clientAdaptersProvider)) {
      if (adapter.id == clientId) return adapter.iconSlug;
    }
    return null;
  }

  IconData _icon(String clientId) => switch (clientId) {
    'claude-code' => Icons.terminal,
    'codex' => Icons.code,
    'gemini-cli' => Icons.auto_awesome,
    'opencode' => Icons.storage_outlined,
    'aider' => Icons.build_outlined,
    'zed' => Icons.edit_note,
    'cursor-cli' => Icons.mouse_outlined,
    _ => Icons.apps,
  };
}

class _StatusChip extends StatelessWidget {
  final ClientAudit audit;

  const _StatusChip({required this.audit});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;

    final (String label, Color color) = switch (audit) {
      _ when !audit.installed => (
        l10n.settingsClientProfilesStatusNotInstalled,
        scheme.onSurfaceVariant,
      ),
      _ when audit.isBlocked => (
        l10n.settingsClientProfilesStatusBlocked,
        scheme.error,
      ),
      _ when audit.drifted => (
        l10n.settingsClientProfilesStatusDrifted,
        scheme.tertiary,
      ),
      _ when audit.staleEndpoint => (
        l10n.settingsClientProfilesStatusStale,
        scheme.tertiary,
      ),
      _ when audit.applied && !audit.hasChanges => (
        l10n.settingsClientProfilesStatusInSync,
        scheme.primary,
      ),
      _ when audit.canApply => (
        l10n.settingsClientProfilesStatusPending,
        scheme.secondary,
      ),
      _ => (l10n.settingsClientProfilesStatusInSync, scheme.onSurfaceVariant),
    };

    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _PlainChip extends StatelessWidget {
  final String label;

  const _PlainChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

/// Apply-all / Revert-all.
class _BulkActions extends ConsumerStatefulWidget {
  final ClientProfilesOverview view;
  final List<ClientAudit> applicable;
  final List<ClientAudit> revertable;

  const _BulkActions({
    required this.view,
    required this.applicable,
    required this.revertable,
  });

  @override
  ConsumerState<_BulkActions> createState() => _BulkActionsState();
}

class _BulkActionsState extends ConsumerState<_BulkActions> {
  bool _busy = false;

  Future<void> _applyAll() async {
    final target = widget.view.target;
    if (target == null) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(clientProfilesServiceProvider);
      final previews = <FilePreview>[];
      for (final audit in widget.applicable) {
        previews.addAll(await service.preview(audit));
      }
      if (!mounted) return;
      final confirmed = await showDiffPreviewDialog(
        context,
        title: context.l10n.settingsClientProfilesConfirmApplyAll(
          widget.applicable.length,
        ),
        previews: previews,
      );
      if (!confirmed || !mounted) return;
      final result = await ref
          .read(clientProfilesStateProvider.notifier)
          .apply(
            target: target,
            clientIds: widget.applicable.map((a) => a.clientId).toList(),
          );
      if (!mounted) return;
      _report(context, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revertAll() async {
    setState(() => _busy = true);
    try {
      final service = ref.read(clientProfilesServiceProvider);
      final previews = <FilePreview>[];
      for (final audit in widget.revertable) {
        previews.addAll(
          await service.previewRevert(audit, widget.view.snapshot.stash),
        );
      }
      if (!mounted) return;
      final confirmed = await showDiffPreviewDialog(
        context,
        title: context.l10n.settingsClientProfilesConfirmRevertAll(
          widget.revertable.length,
        ),
        previews: previews,
      );
      if (!confirmed || !mounted) return;
      final result = await ref
          .read(clientProfilesStateProvider.notifier)
          .revert(clientIds: widget.revertable.map((a) => a.clientId).toList());
      if (!mounted) return;
      _report(context, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _report(BuildContext context, ClientOpResult result) {
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.failed.isEmpty
              ? l10n.settingsClientProfilesBulkOk(result.succeeded.length)
              : l10n.settingsClientProfilesBulkPartial(
                  result.succeeded.length,
                  result.failed.length,
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (widget.revertable.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _busy ? null : _revertAll,
            icon: const Icon(Icons.undo),
            label: Text(l10n.settingsClientProfilesRevertAll),
          ),
        if (widget.applicable.isNotEmpty) ...[
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: _busy || widget.view.target == null ? null : _applyAll,
            icon: const Icon(Icons.playlist_add_check),
            label: Text(l10n.settingsClientProfilesApplyAll),
          ),
        ],
      ],
    );
  }
}

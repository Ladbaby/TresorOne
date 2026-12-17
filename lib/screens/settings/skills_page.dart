import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/folder_open.dart';
import '../../core/fonts.dart';
import '../../core/platform.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/skill.dart';
import '../../providers/skills_provider.dart';
import '../../services/skills/skill_markdown.dart';
import '../../services/skills/skill_targets.dart';
import '../../widgets/agent_toggle_chip.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/settings_primitives.dart';
import 'settings_pages.dart';
import 'skills_discover_section.dart';
import 'skill_editor_sheet.dart';

/// Desktop-only skill management: one library of skills on this machine, handed
/// to the agents you tick.
///
/// The page never writes on its own: every path that changes something on disk
/// goes through a confirmation dialog first, because what it writes lives in a
/// folder the app cannot show afterwards.
class SkillsPage extends SettingsSubPage {
  const SkillsPage({super.key});

  @override
  String title(AppLocalizations l10n) => l10n.settingsSkillsTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(skillsViewProvider);

    return viewAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _ErrorBody(error: error),
      data: (view) => _SkillsBody(view: view),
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
        Text(l10n.settingsSkillsLoadError('$error')),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => ref.read(skillsViewProvider.notifier).rescan(),
          icon: const Icon(Icons.refresh),
          label: Text(l10n.settingsSkillsRescan),
        ),
      ],
    );
  }
}

class _SkillsBody extends ConsumerStatefulWidget {
  final SkillsOverview view;

  const _SkillsBody({required this.view});

  @override
  ConsumerState<_SkillsBody> createState() => _SkillsBodyState();
}

class _SkillsBodyState extends ConsumerState<_SkillsBody> {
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
    final skills = needle.isEmpty
        ? view.skills
        : [
            for (final s in view.skills)
              if (s.name.toLowerCase().contains(needle) ||
                  s.description.toLowerCase().contains(needle))
                s,
          ];

    final message = _messageText(l10n, view.message);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null) ...[
          _Banner(message: message, isError: view.message == 'opFailed'),
          const SizedBox(height: 16),
        ],
        if (view.found.isNotEmpty) ...[
          _FoundSkills(view: view),
          const SizedBox(height: 24),
        ],
        Row(
          children: [
            Expanded(
              child: SectionHeader(
                label: l10n.settingsSkillsLibrarySection,
                icon: Icons.extension_outlined,
                tooltip: l10n.settingsSkillsTooltip,
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                final ok = await revealFolder(ref, view.libraryDir);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.settingsSkillsOpenFolderFailed(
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
              tooltip: l10n.settingsSkillsRescan,
              onPressed: view.busy
                  ? null
                  : () => ref.read(skillsViewProvider.notifier).rescan(),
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
        if (view.skills.isNotEmpty) ...[
          TextField(
            controller: _query,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: l10n.settingsSkillsSearchHint,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
        ],
        if (view.skills.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
              title: l10n.settingsSkillsEmptyTitle,
              message: l10n.settingsSkillsEmptyBody,
              icon: Icons.extension_outlined,
            ),
          )
        else if (skills.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(l10n.settingsSkillsSearchEmpty),
          )
        else
          for (final skill in skills)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SkillRow(skill: skill, view: view),
            ),
        const SizedBox(height: 24),
        _AddSkillsCard(view: view),
        const SizedBox(height: 24),
        const SkillsDiscoverSection(),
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

/// Skills the agents already have that the library does not manage.
///
/// The first time the page is opened on a machine that has used an agent, this
/// is where everything installed beforehand shows up — one row per skill, with
/// who has it and a button to bring it in.
class _FoundSkills extends ConsumerStatefulWidget {
  final SkillsOverview view;

  const _FoundSkills({required this.view});

  @override
  ConsumerState<_FoundSkills> createState() => _FoundSkillsState();
}

class _FoundSkillsState extends ConsumerState<_FoundSkills> {
  bool _busy = false;

  Future<void> _bringIn(List<FoundSkill> picked) async {
    if (_busy || picked.isEmpty) return;
    final l10n = context.l10n;
    // Adopting writes into the library and into the agents' folders, so it goes
    // through the same confirmation every other write does.
    final confirmed = await showOperationPreviewDialog(
      context,
      title: picked.length == 1
          ? l10n.settingsSkillsFoundBringIn
          : l10n.settingsSkillsFoundBringInAll,
      lines: [
        for (final skill in picked)
          SkillOperationLine(
            path: toNativePath(skill.isShared ? skill.shared : skill.real),
            description: skill.isShared
                ? l10n.settingsSkillsFoundSharedNote
                : l10n.settingsSkillsLinkAction(
                    toNativePath(
                      '${widget.view.libraryDir}${Platform.pathSeparator}'
                      '${skill.name}',
                    ),
                  ),
            creates: true,
          ),
      ],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    await ref.read(skillsViewProvider.notifier).adoptFound(picked);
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
                label: l10n.settingsSkillsFoundSection,
                icon: Icons.travel_explore_outlined,
                tooltip: l10n.settingsSkillsFoundNote,
              ),
            ),
            if (found.length > 1)
              TextButton.icon(
                onPressed: _busy ? null : () => _bringIn(found),
                icon: const Icon(Icons.playlist_add, size: 18),
                label: Text(l10n.settingsSkillsFoundBringInAll),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.settingsSkillsFoundCount(found.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final skill in found)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _FoundRow(
              skill: skill,
              busy: _busy,
              onBringIn: () => _bringIn([skill]),
            ),
          ),
      ],
    );
  }
}

/// One broadcast-ready skill: what it is, who has it, and the button.
class _FoundRow extends StatelessWidget {
  final FoundSkill skill;
  final bool busy;
  final VoidCallback onBringIn;

  const _FoundRow({
    required this.skill,
    required this.busy,
    required this.onBringIn,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // The agents that already have this skill, as the same brand chips the
    // library rows use: a name pill says who at a glance, where a comma list
    // left the reader matching names against icons.
    final holders = [
      for (final id in skill.holders)
        for (final target in defaultSkillTargets())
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
              Icon(Icons.extension_outlined, size: 20, color: scheme.tertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      skill.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (skill.manual)
                      _TagText(
                        l10n.settingsSkillsTagManual,
                        scheme.onSurfaceVariant,
                      ),
                    if (skill.isShared)
                      _TagText(
                        l10n.settingsSkillsSharedTarget,
                        scheme.secondary,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: busy ? null : onBringIn,
                child: Text(l10n.settingsSkillsFoundBringIn),
              ),
            ],
          ),
          if (skill.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              skill.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 4),
          SelectableText(
            l10n.settingsSkillsFoundWhere(
              toNativePath(skill.isShared ? skill.shared : skill.at),
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFamily: monoFontFamilyFor(theme.platform),
            ),
          ),
          if (holders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                        // Status, not a choice: the chip shows the brand mark and
                        // stays unticked, with no tap of its own.
                        AgentToggleChip(
                          label: target.isShared
                              ? l10n.settingsSkillsSharedTarget
                              : target.displayName,
                          iconSlug: target.iconSlug,
                          selected: false,
                          onTap: null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (skill.copies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.settingsSkillsFoundCopiesNote(
                  skill.copies.map((id) => _targetName(l10n, id)).join(', '),
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (skill.hasOthers)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.settingsSkillsFoundOthersNote(
                  skill.others.map((id) => _targetName(l10n, id)).join(', '),
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The "add skills" card: find from a source, or create one.
class _AddSkillsCard extends ConsumerStatefulWidget {
  final SkillsOverview view;

  const _AddSkillsCard({required this.view});

  @override
  ConsumerState<_AddSkillsCard> createState() => _AddSkillsCardState();
}

class _AddSkillsCardState extends ConsumerState<_AddSkillsCard> {
  final _source = TextEditingController();
  final _ticked = <String>{};

  /// Agents the installed skills should be handed to straight away. Empty means
  /// "just put them in the library" — the chips live on each skill afterwards.
  final _agents = <String>{};

  @override
  void dispose() {
    _source.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final raw = _source.text.trim();
    if (raw.isEmpty) return;
    _ticked.clear();
    await ref.read(skillsViewProvider.notifier).probeSource(raw);
  }

  Future<void> _pickFolder() async {
    final picker = ref.read(skillsDirectoryPickerProvider);
    final dir = await picker();
    if (dir == null || dir.isEmpty) return;
    _source.text = dir;
    await _find();
  }

  Future<void> _install() async {
    final view = widget.view;
    final picked = [
      for (final c in view.candidates)
        if (_ticked.contains(c.path)) c,
    ];
    if (picked.isEmpty) return;
    await ref
        .read(skillsViewProvider.notifier)
        .installPicked(picked: picked, targetIds: _agents.toList());
    _ticked.clear();
    _agents.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final view = widget.view;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          label: l10n.settingsSkillsInstallSection,
          icon: Icons.add_circle_outline,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _source,
          decoration: InputDecoration(
            isDense: true,
            hintText: l10n.settingsSkillsInstallHint,
            helperText: l10n.settingsSkillsNeedsNetwork,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _find(),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: view.busy ? null : _pickFolder,
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(l10n.settingsSkillsPickFolder),
            ),
            FilledButton.icon(
              onPressed: view.busy ? null : _find,
              icon: view.busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search, size: 18),
              label: Text(
                view.busy
                    ? l10n.settingsSkillsFinding
                    : l10n.settingsSkillsFind,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: view.busy
                  ? null
                  : () => showCreateSkillDialog(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.settingsSkillsNewTitle),
            ),
          ],
        ),
        if (view.probeError != null) ...[
          const SizedBox(height: 12),
          Text(
            _probeErrorText(l10n, view.probeError!),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        if (view.candidates.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final candidate in view.candidates)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _ticked.contains(candidate.path),
              onChanged: candidate.have
                  ? null
                  : (on) => setState(() {
                      if (on == true) {
                        _ticked.add(candidate.path);
                      } else {
                        _ticked.remove(candidate.path);
                      }
                    }),
              title: Row(
                children: [
                  Flexible(child: Text(candidate.name)),
                  if (candidate.have) ...[
                    const SizedBox(width: 8),
                    _Tag(l10n.settingsSkillsInLibrary),
                  ],
                  if (candidate.manual) ...[
                    const SizedBox(width: 6),
                    Text(
                      l10n.settingsSkillsTagManual,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: candidate.description.isEmpty
                  ? null
                  : Text(candidate.description, maxLines: 2),
            ),
          const SizedBox(height: 8),
          if (view.availableTargets.isNotEmpty) ...[
            Text(
              l10n.settingsSkillsAgentsSection,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final target in view.availableTargets)
                  AgentToggleChip(
                    label: target.isShared
                        ? l10n.settingsSkillsSharedTarget
                        : target.displayName,
                    iconSlug: target.iconSlug,
                    selected: _agents.contains(target.id),
                    onTap: () => setState(() {
                      if (!_agents.remove(target.id)) _agents.add(target.id);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const Spacer(),
              FilledButton(
                onPressed: _ticked.isEmpty || view.busy ? null : _install,
                child: Text(l10n.settingsSkillsInstallCount(_ticked.length)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

String _probeErrorText(AppLocalizations l10n, String kind) => switch (kind) {
  'needsGit' => l10n.settingsSkillsNeedsGit,
  'tooLarge' => l10n.settingsSkillsTooLarge,
  'probeNone' => l10n.settingsSkillsProbeNone,
  'privateRepo' => l10n.settingsSkillsPrivateRepo,
  _ => l10n.settingsSkillsProbeBadAddress,
};

/// The outcome tag the provider left behind, rendered for the user.
String? _messageText(AppLocalizations l10n, String? tag) {
  if (tag == null || tag.isEmpty) return null;
  final colon = tag.indexOf(':');
  final kind = colon < 0 ? tag : tag.substring(0, colon);
  final detail = colon < 0 ? '' : tag.substring(colon + 1);
  return switch (kind) {
    'opOk' => l10n.settingsSkillsOpOk(int.tryParse(detail) ?? 0),
    'saved' => l10n.settingsSkillsSaved,
    'skillDeleted' => l10n.settingsSkillsDeleted(detail),
    'installed' => l10n.settingsSkillsInstalled(int.tryParse(detail) ?? 0),
    'adopted' => l10n.settingsSkillsAdopted(int.tryParse(detail) ?? 0),
    // Verbatim: the detail is an exception message, not a path, and rewriting
    // its slashes would mangle anything that is not one (`HTTP/2`).
    'opFailed' => l10n.settingsSkillsOpFailed(detail),
    _ => null,
  };
}

/// One thing that is wrong with a skill, in the user's words.
String _problemText(
  AppLocalizations l10n,
  String skillName,
  SkillProblem problem,
) => switch (problem.kind) {
  SkillProblemKind.noSkillFile => l10n.settingsSkillsNoSkillFile(skillName),
  SkillProblemKind.nameMismatch => l10n.settingsSkillsNameMismatch(
    problem.detail ?? '',
    skillName,
  ),
  SkillProblemKind.frontmatterBad => l10n.settingsSkillsFrontmatterWarning,
  SkillProblemKind.foreignInWay => l10n.settingsSkillsForeignInWay(
    _targetName(l10n, problem.targetId),
    problem.detail ?? '',
  ),
  SkillProblemKind.copyFallback => l10n.settingsSkillsCopyFallback(
    _targetName(l10n, problem.targetId),
  ),
  SkillProblemKind.tooLarge => l10n.settingsSkillsTooLarge,
  SkillProblemKind.dirUnwritable => l10n.settingsSkillsDirGone(skillName),
};

/// A target id as the user sees it; the raw id when the table no longer has it.
String _targetName(AppLocalizations l10n, String? id) {
  if (id == null || id.isEmpty) return '';
  if (id == sharedSkillTargetId) return l10n.settingsSkillsSharedTarget;
  for (final target in defaultSkillTargets()) {
    if (target.id == id) return target.displayName;
  }
  return id;
}

/// One skill: its name, tags, description, source and the agent chips that hand
/// it out.
class _SkillRow extends ConsumerStatefulWidget {
  final Skill skill;
  final SkillsOverview view;

  const _SkillRow({required this.skill, required this.view});

  @override
  ConsumerState<_SkillRow> createState() => _SkillRowState();
}

class _SkillRowState extends ConsumerState<_SkillRow> {
  bool _busy = false;

  Future<void> _toggleTarget(SkillTarget target) async {
    if (_busy) return;
    final skill = widget.skill;
    final placement = skill.placementFor(target.id);
    final on = placement?.isOurs ?? false;
    final root = skill.placements
        .where((p) => p.targetId == target.id)
        .map((p) => p.path)
        .firstOrNull;
    final path = root ?? '';
    final wanted = on
        ? [
            for (final id in skill.agents)
              if (id != target.id) id,
          ]
        : [...skill.agents, target.id];

    final l10n = context.l10n;
    final shown = toNativePath(path);
    final confirmed = await showOperationPreviewDialog(
      context,
      title: target.displayName,
      lines: [
        SkillOperationLine(
          path: shown.isEmpty ? '${target.displayName} skills' : shown,
          description: on
              ? l10n.settingsSkillsRemoveAction(shown)
              : l10n.settingsSkillsLinkAction(shown),
          creates: !on,
        ),
      ],
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    await ref.read(skillsViewProvider.notifier).setAgents(skill.name, wanted);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final skill = widget.skill;
    final view = widget.view;
    final scheme = theme.colorScheme;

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
              Icon(Icons.extension_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      skill.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (skill.manual)
                      _TagText(
                        l10n.settingsSkillsTagManual,
                        scheme.onSurfaceVariant,
                      ),
                    if (skill.source == null)
                      _TagText(
                        l10n.settingsSkillsTagNoSource,
                        scheme.onSurfaceVariant,
                      ),
                    if (!skill.dirExists)
                      _TagText(l10n.settingsSkillsTagMissing, scheme.error),
                    if (skill.copiedTargets.isNotEmpty)
                      _TagText(l10n.settingsSkillsTagCopied, scheme.secondary),
                    if (skill.frontmatterError != null)
                      _TagText(
                        l10n.settingsSkillsFrontmatterWarning,
                        scheme.error,
                      ),
                    if (skill.problems.any(
                      (p) => p.kind == SkillProblemKind.foreignInWay,
                    ))
                      _TagText(l10n.settingsSkillsTagForeign, scheme.secondary),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.settingsSkillsRead,
                onPressed: () => showSkillReaderSheet(context, ref, skill),
                icon: const Icon(Icons.article_outlined, size: 20),
              ),
              IconButton(
                tooltip: l10n.settingsSkillsDelete,
                onPressed: () => _confirmDelete(skill),
                icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
              ),
            ],
          ),
          if (skill.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Tooltip(
              message: skill.description,
              child: Text(
                firstSentence(skill.description),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          // Where the skill came from is kept out of the list: an absolute
          // folder path is noise on a row, and the reader sheet shows it for
          // anyone who wants to know. Only a remote source — which is not a
          // path the user already knows — stays visible.
          if (skill.source != null && skill.source!.isRemote) ...[
            const SizedBox(height: 4),
            Text(
              skill.source!.display,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFamily: monoFontFamilyFor(theme.platform),
              ),
            ),
          ],
          if (skill.problems.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final problem in skill.problems)
              Padding(
                padding: const EdgeInsets.only(bottom: 1),
                child: Text(
                  _problemText(l10n, skill.name, problem),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: problem.kind == SkillProblemKind.tooLarge
                        ? scheme.onSurfaceVariant
                        : scheme.error,
                  ),
                ),
              ),
          ],
          if (skill.files.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              // The scan stops at the file cap, so the honest number is what was
              // listed, not a total the model never learned.
              skill.filesTruncated
                  ? '${l10n.settingsSkillsFilesCount(skill.files.length)}+'
                  : l10n.settingsSkillsFilesCount(skill.files.length),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (view.availableTargets.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final target in view.availableTargets)
                  _chipFor(target, l10n),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The agent chip for this skill: ticked when the entry is ours, locked when
  /// the agent has its own folder there.
  Widget _chipFor(SkillTarget target, AppLocalizations l10n) {
    final placement = widget.skill.placementFor(target.id);
    return AgentToggleChip(
      label: target.isShared
          ? l10n.settingsSkillsSharedTarget
          : target.displayName,
      iconSlug: target.iconSlug,
      selected: placement?.isOurs ?? false,
      foreign: placement?.kind == PlacementKind.foreign,
      busy: _busy,
      tooltip: placement == null ? null : toNativePath(placement.path),
      onTap: () => _toggleTarget(target),
    );
  }

  Future<void> _confirmDelete(Skill skill) async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context: context,
      title: l10n.settingsSkillsDeleteTitle(skill.name),
      message: l10n.settingsSkillsDeleteBody(skill.agents.length),
      confirmText: l10n.actionDelete,
    );
    if (!ok || !mounted) return;
    await ref
        .read(skillsViewProvider.notifier)
        .deleteSkill(skill.name, keepBackup: true);
  }
}

class _UnavailableTargets extends StatelessWidget {
  final SkillsOverview view;

  const _UnavailableTargets({required this.view});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final missing = view.unavailableTargets;

    // Folded away: the agents whose folders are not on this machine are a
    // footnote to the list, so they stay behind a tile until asked for — then
    // as the same muted chips the rows use, since a name pill says who at a
    // glance where a sentence per agent read like a log line.
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
          l10n.settingsSkillsUnavailableAgents,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        subtitle: Text(
          l10n.settingsSkillsUnsupportedCount(missing.length),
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
                  message: l10n.settingsSkillsUnsupportedTooltip(
                    target.displayName,
                  ),
                  child: AgentToggleChip(
                    label: target.isShared
                        ? l10n.settingsSkillsSharedTarget
                        : target.displayName,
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

/// A small chip saying something about a candidate or a skill.
class _Tag extends StatelessWidget {
  final String label;

  const _Tag(this.label);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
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
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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

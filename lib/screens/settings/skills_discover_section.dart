import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/external_link.dart';
import '../../core/fonts.dart';
import '../../core/platform.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/catalog.dart';
import '../../models/skill.dart' show SkillOperationLine, SkillSource;
import '../../providers/catalog_providers.dart';
import '../../providers/skills_provider.dart';
import '../../services/catalog/skills_sh.dart' show skillsShUrl;
import '../../services/skills/skill_targets.dart';
import '../../services/skills/skills_service.dart';
import '../../widgets/catalog_grid.dart';
import '../../widgets/catalog_logo.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/settings_primitives.dart';
import 'skill_discover_dialog.dart';

/// Browsing skills.sh from the skills page.
///
/// The most-installed skills are on screen the moment the page opens, a search
/// replaces them once the user types, and one page of twelve is shown at a time
/// with the arrows a search engine puts under its results (magpie's market
/// grid, `MARKET_PAGE`).
///
/// A card's title opens the skill's own page on skills.sh; the card itself
/// opens the sheet — what it is, the page and repository links, and which
/// agents get it — as magpie's `skillSheet` does.
class SkillsDiscoverSection extends ConsumerStatefulWidget {
  const SkillsDiscoverSection({super.key});

  @override
  ConsumerState<SkillsDiscoverSection> createState() =>
      _SkillsDiscoverSectionState();
}

class _SkillsDiscoverSectionState extends ConsumerState<SkillsDiscoverSection> {
  final _query = TextEditingController();
  Timer? _debounce;
  bool _installing = false;

  static const _wait = Duration(milliseconds: 320);

  @override
  void initState() {
    super.initState();
    // The popular list is what the section is about, so it loads with the
    // section rather than behind a button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final catalog = ref.read(skillsCatalogProvider);
      if (!catalog.asked && !catalog.loading) {
        ref.read(skillsCatalogProvider.notifier).popular();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      ref.read(skillsCatalogProvider.notifier).search('');
      return;
    }
    if (q.length < 2) return;
    _debounce = Timer(_wait, () {
      if (!mounted) return;
      ref.read(skillsCatalogProvider.notifier).search(q);
    });
  }

  Future<void> _install(
    SkillsCatalogEntry entry,
    List<String> targetIds,
  ) async {
    if (_installing) return;
    final l10n = context.l10n;
    final view = ref.read(skillsViewProvider).valueOrNull;
    final service = ref.read(skillsServiceProvider);
    final targets = [
      for (final id in targetIds)
        if (view?.availableTargetIds.contains(id) ?? false) id,
    ];
    final lines = <SkillOperationLine>[
      for (final id in targets)
        if (_rootFor(service, id) case final root?)
          SkillOperationLine(
            path: toNativePath('$root${Platform.pathSeparator}${entry.name}'),
            description: l10n.settingsSkillsDiscoverWillLink(
              _targetName(l10n, id),
            ),
            creates: true,
          ),
      SkillOperationLine(
        path: toNativePath(
          '${view?.libraryDir ?? service.libraryDir}'
          '${Platform.pathSeparator}${entry.name}',
        ),
        description: l10n.settingsSkillsDiscoverWillCopy(entry.source),
        creates: true,
      ),
    ];
    final confirmed = await showOperationPreviewDialog(
      context,
      title: l10n.settingsSkillsDiscoverConfirmTitle,
      lines: lines,
    );
    if (!confirmed || !mounted) return;
    setState(() => _installing = true);
    try {
      final ok = await ref
          .read(skillsViewProvider.notifier)
          .installCatalogSkill(entry: entry, targetIds: targets);
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(l10n.settingsSkillsDiscoverInstalled(entry.name)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  /// Opens the sheet for [entry]; Add there goes on through [_install].
  Future<void> _openSheet(SkillsCatalogEntry entry) async {
    if (_installing) return;
    final picked = await showSkillDiscoverDialog(context, entry);
    if (picked == null || !mounted) return;
    await _install(entry, picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catalog = ref.watch(skillsCatalogProvider);
    final view = ref.watch(skillsViewProvider).valueOrNull;
    final have = <String>{
      for (final s in view?.skills ?? const [])
        if (s.source?.kind == SkillSource.kindGithub &&
            s.source!.repo.isNotEmpty)
          '${s.source!.repo}/${s.source!.path.split('/').last}',
    };
    final haveNames = {
      for (final s in view?.skills ?? const []) s.name.toLowerCase(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          label: l10n.settingsSkillsDiscoverTitle,
          icon: Icons.travel_explore_outlined,
          tooltip: l10n.settingsSkillsDiscoverTooltip,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _query,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: l10n.settingsSkillsDiscoverHint,
            border: const OutlineInputBorder(),
            suffixIcon: catalog.loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          onChanged: _onChanged,
        ),
        const SizedBox(height: 12),
        if (catalog.error != null)
          _CatalogErrorLine(
            tag: catalog.error!,
            onRetry: () => ref.read(skillsCatalogProvider.notifier).retry(),
          )
        else if (catalog.items.isEmpty && !catalog.loading)
          Text(
            catalog.asked
                ? l10n.settingsSkillsDiscoverEmpty
                : l10n.settingsSkillsDiscoverPrompt,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else ...[
          CatalogGrid(
            cards: [
              for (final entry in catalog.visible)
                _CatalogSkillCard(
                  entry: entry,
                  added:
                      have.contains(entry.id) ||
                      haveNames.contains(entry.name.toLowerCase()),
                  busy: _installing,
                  onAdd: () => _openSheet(entry),
                  onOpen: () => _openSheet(entry),
                  onLink: () => openExternalLink(ref, skillsShPageFor(entry)),
                ),
            ],
          ),
          if (catalog.pages > 1) ...[
            const SizedBox(height: 10),
            CatalogPager(
              page: catalog.page,
              pages: catalog.pages,
              onPage: (i) =>
                  ref.read(skillsCatalogProvider.notifier).goToPage(i),
            ),
          ],
        ],
      ],
    );
  }
}

/// The skill's own page on skills.sh.
String skillsShPageFor(SkillsCatalogEntry entry) =>
    '$skillsShUrl/${entry.source}/${entry.skillId}';

/// One skill in the market's grid, magpie's `skillCard`
/// (`client.js:13710`): owner avatar, name, official tick, source, the about
/// text, and the install count beside Add along the bottom.
class _CatalogSkillCard extends StatelessWidget {
  final SkillsCatalogEntry entry;
  final bool added;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onOpen;
  final VoidCallback onLink;

  const _CatalogSkillCard({
    required this.entry,
    required this.added,
    required this.busy,
    required this.onAdd,
    required this.onOpen,
    required this.onLink,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CatalogLogo(url: entry.icon, name: entry.name),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Tooltip(
                                message: l10n.settingsSkillsDiscoverOpen(
                                  entry.name,
                                ),
                                child: InkWell(
                                  onTap: onLink,
                                  borderRadius: BorderRadius.circular(4),
                                  child: Text(
                                    entry.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (entry.official) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message:
                                    l10n.settingsSkillsDiscoverOfficialTooltip,
                                child: Icon(
                                  Icons.verified_outlined,
                                  size: 14,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.source,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFamily: monoFontFamilyFor(theme.platform),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Always two lines tall, even when the description is one line:
              // a card's height must not depend on how long its text happens to
              // be, or a row of cards ends up ragged (same reason an Added card
              // and an Add card got one fixed footer height).
              SizedBox(
                height: _descriptionHeight(theme),
                child: Text(
                  entry.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // One fixed row height so an Added card and an Add card line up:
              // the button is 26, and a bare label would make its card shorter.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 26),
                child: Row(
                  children: [
                    if (entry.installs > 0)
                      Tooltip(
                        message: l10n.settingsSkillsDiscoverInstalls(
                          _grouped(entry.installs),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_outlined,
                              size: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              _compact(entry.installs),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    if (added)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          l10n.settingsSkillsDiscoverAdded,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: 26,
                        child: FilledButton.tonal(
                          onPressed: busy ? null : onAdd,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            minimumSize: const Size(0, 26),
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            busy
                                ? l10n.settingsSkillsDiscoverAdding
                                : l10n.settingsSkillsDiscoverAdd,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// skills.sh writes counts like "4.8M"; show the same, with the exact number in
/// a tooltip.
String _compact(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) return '${(n / 1000).toStringAsFixed(1)}K';
  if (n < 1000000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  return '${(n / 1000000000).toStringAsFixed(1)}B';
}

String _grouped(int n) {
  final s = '$n';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

class _CatalogErrorLine extends StatelessWidget {
  final String tag;
  final VoidCallback onRetry;

  const _CatalogErrorLine({required this.tag, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            tag == 'offline'
                ? l10n.settingsSkillsDiscoverOffline
                : l10n.settingsSkillsDiscoverBadResponse,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        TextButton(
          onPressed: onRetry,
          child: Text(l10n.settingsSkillsDiscoverRetry),
        ),
      ],
    );
  }
}

/// The skills folder [id] resolves to here, for the preview line.
String? _rootFor(SkillsService service, String id) {
  for (final target in defaultSkillTargets()) {
    if (target.id == id) return resolveSkillsRoot(target, service.host);
  }
  return null;
}

String _targetName(AppLocalizations l10n, String id) {
  if (id == sharedSkillTargetId) return l10n.settingsSkillsSharedTarget;
  for (final target in defaultSkillTargets()) {
    if (target.id == id) return target.displayName;
  }
  return id;
}

/// The height of two lines of a text style with [height], so a fixed-height
/// text block can hold two lines of any text without depending on the text.
double _descriptionHeight(ThemeData theme) {
  final style = theme.textTheme.bodySmall?.copyWith(height: 1.45);
  final size = style?.fontSize ?? 14;
  final factor = style?.height ?? 1.2;
  return size * factor * 2;
}

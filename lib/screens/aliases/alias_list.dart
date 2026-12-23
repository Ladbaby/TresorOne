import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fonts.dart';
import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../models/alias_template.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/alias_template_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/view_toggle.dart';
import 'alias_graph_view.dart';
import 'alias_list_view.dart';

/// Which rendering the Aliases tab shows.
///
/// Graph is the default: a routing group is a *fan*, and the illustration in
/// `assets/images/alias_routing.svg` is the reading the tab was missing.
enum AliasViewMode { graph, cards }

/// Aliases screen.
///
/// Two renderings of the same provider data, chosen from the app bar:
///
/// - **graph** (default) — master/detail: the alias groups on the left, the
///   selected group's routing diagram on the right. Below 720 logical px the
///   list is the only pane and a tap pushes the diagram, matching the
///   Providers tab.
/// - **cards** — the original expandable group list, full width. It stays
///   whole-width on purpose: it is a single `ReorderableListView` of *all*
///   groups, so a 280 px master pane would duplicate it and break its per-row
///   drag handles.
class AliasListScreen extends ConsumerStatefulWidget {
  const AliasListScreen({super.key});

  @override
  ConsumerState<AliasListScreen> createState() => _AliasListScreenState();
}

class _AliasListScreenState extends ConsumerState<AliasListScreen> {
  /// Session-only, like the Dashboard's section toggles: the choice is a way of
  /// looking at the data, not a preference worth persisting.
  AliasViewMode _view = AliasViewMode.graph;

  /// Selected group, by `inputModelId` (the group's identity).
  String? _selectedId;

  /// True while a template is being turned into a group, so its buttons are
  /// disabled and a double tap cannot create the group twice.
  bool _addingTemplate = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(aliasesProvider.notifier).refresh();
      // The empty tab's templates are made of the user's providers, so the
      // list has to be there before the card can be built.
      ref.read(downstreamsProvider.notifier).refresh().catchError((_) {});
    });
  }

  /// The group shown in the right pane. Falls back to the first row when the
  /// selection no longer exists (e.g. the user just deleted it).
  AliasGroup? _resolveSelected(List<AliasGroup> groups) {
    if (groups.isEmpty) return null;
    if (_selectedId != null) {
      for (final group in groups) {
        if (group.inputModelId == _selectedId) return group;
      }
    }
    return groups.first;
  }

  void _select(AliasGroup group) {
    setState(() => _selectedId = group.inputModelId);
  }

  /// Create the group a template describes, as the user's models make it now.
  Future<void> _addTemplate(AliasTemplate template) async {
    if (_addingTemplate) return;
    feedBack();
    setState(() => _addingTemplate = true);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await ref.read(aliasesProvider.notifier).createFromTemplate(template);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.aliasTemplateAdded(template.inputModelId)),
          backgroundColor: context.accent,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.aliasTemplateFailed('$e')),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _addingTemplate = false);
    }
  }

  /// Open the alias form filled in with the template's picks, so the user can
  /// change them before anything is written.
  void _editTemplate(AliasTemplate template) {
    feedBack();
    context.push('/aliases/new', extra: template);
  }

  /// The empty tab: the alias templates card above the tab's own empty
  /// message. The templates are built from the providers already cached, so
  /// while that list is still loading the plain empty state shows and the card
  /// takes its place once the providers arrive.
  Widget _buildEmpty(BuildContext context) {
    final l10n = context.l10n;
    final downstreams = ref.watch(downstreamsProvider).valueOrNull;
    final empty = EmptyState(
      title: l10n.aliasEmptyTitle,
      message: l10n.aliasEmptyMessage,
      icon: Icons.label_outline,
    );
    if (downstreams == null) return empty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AliasTemplateSuggestion(
            templates: buildAliasTemplates(downstreams),
            busy: _addingTemplate,
            onAdd: _addTemplate,
            onEdit: _editTemplate,
          ),
          const SizedBox(height: 24),
          empty,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groupsAsync = ref.watch(aliasesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(l10n.navAliases),
            const SizedBox(width: 8),
            HelpIcon(message: l10n.aliasListHelp),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.widgetRefresh,
            onPressed: () => ref.read(aliasesProvider.notifier).refresh(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, left: 4),
            child: ViewToggle<AliasViewMode>(
              selected: _view,
              onSelected: (value) => setState(() => _view = value),
              segments: [
                ButtonSegment(
                  value: AliasViewMode.graph,
                  icon: const Icon(Icons.account_tree_outlined),
                  tooltip: l10n.aliasViewGraph,
                ),
                ButtonSegment(
                  value: AliasViewMode.cards,
                  icon: const Icon(Icons.grid_view),
                  tooltip: l10n.aliasViewCards,
                ),
              ],
            ),
          ),
        ],
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: l10n.aliasErrorLoading,
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return _buildEmpty(context);
          }
          if (_view == AliasViewMode.cards) {
            return AliasListView(groups: groups);
          }
          return _buildGraphBody(context, groups);
        },
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'alias_fab',
        onPressed: () {
          feedBack();
          context.push('/aliases/new');
        },
        tooltip: l10n.aliasAddGroupTooltip,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildGraphBody(BuildContext context, List<AliasGroup> groups) {
    final selected = _resolveSelected(groups);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Same breakpoint and pane widths as the Providers tab, so switching
        // between the two tabs does not move the master column.
        if (constraints.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 280,
                child: _AliasGroupPane(
                  groups: groups,
                  selectedId: selected?.inputModelId,
                  onSelect: _select,
                ),
              ),
              Container(
                width: 1,
                color: Theme.of(
                  context,
                ).colorScheme.outlineVariant.withValues(alpha: 0.3),
              ),
              Expanded(
                child: selected == null
                    ? const SizedBox.shrink()
                    : AliasGraphView(
                        // Keyed on the group so switching selection resets the
                        // diagram's scroll position instead of carrying it
                        // across two unrelated fans.
                        key: ValueKey(selected.inputModelId),
                        inputModelId: selected.inputModelId,
                      ),
              ),
            ],
          );
        }
        // Phone: the list is the only pane; a tap opens the diagram as its own
        // route, mirroring the Providers tab's detail push.
        return _AliasGroupPane(
          groups: groups,
          selectedId: null,
          onSelect: (group) {
            _select(group);
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AliasGraphOnlyRoute(inputModelId: group.inputModelId),
              ),
            );
          },
        );
      },
    );
  }
}

/// The master pane: one row per alias group.
///
/// No search field (a daemon has tens of groups, not hundreds) and no action
/// buttons at the bottom — the floating action button already covers "new
/// group", and the diagram covers per-group actions.
class _AliasGroupPane extends StatelessWidget {
  final List<AliasGroup> groups;
  final String? selectedId;
  final ValueChanged<AliasGroup> onSelect;

  const _AliasGroupPane({
    required this.groups,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final group = groups[i];
        return _AliasGroupRow(
          group: group,
          selected: group.inputModelId == selectedId,
          onTap: () => onSelect(group),
        );
      },
    );
  }
}

/// Single group row, styled after the Providers tab's list rows: leading icon,
/// name, secondary line, accent tint when selected.
class _AliasGroupRow extends StatelessWidget {
  final AliasGroup group;
  final bool selected;
  final VoidCallback onTap;

  const _AliasGroupRow({
    required this.group,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isRegexGroup = group.options.any((o) => o.isRegex);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected
            ? context.accent.withValues(alpha: 0.15)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                ModelIcon(modelId: group.inputModelId, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        group.inputModelId,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: monoFontFamily,
                          fontFamilyFallback: kMonoFontFamilyFallback,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: selected
                              ? context.accent
                              : theme.colorScheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isRegexGroup
                            ? '${l10n.aliasRegexPill} · '
                                  '${l10n.aliasOptionsCount(group.options.length)}'
                            : l10n.aliasOptionsCount(group.options.length),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.55,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

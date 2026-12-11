import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/alias_announced_names_editor.dart';
import '../../widgets/alias_group_widgets.dart';
import '../../widgets/alias_routing_graph.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';
import 'alias_group_save.dart';

/// One alias group's routing, as a diagram.
///
/// The right-hand pane of the Aliases tab on wide windows, and the body of the
/// pushed route on phones. It resolves the group from the shared
/// [aliasesProvider] cache rather than taking the group as a parameter, so both
/// entry points stay live: `activate`, a route-mode change or a reorder patches
/// the cache in place and this rebuilds without a refetch.
///
/// It never triggers a refresh of its own — the tab and the daemon-side poll
/// already keep the cache current, and the phone route would otherwise issue a
/// request on every tap.
class AliasGraphView extends ConsumerStatefulWidget {
  final String inputModelId;

  const AliasGraphView({super.key, required this.inputModelId});

  @override
  ConsumerState<AliasGraphView> createState() => _AliasGraphViewState();
}

class _AliasGraphViewState extends ConsumerState<AliasGraphView>
    with AliasGroupSave<AliasGraphView> {
  AliasGroup? _group(List<AliasGroup> groups) {
    for (final group in groups) {
      if (group.inputModelId == widget.inputModelId) return group;
    }
    return null;
  }

  Future<void> _activate(Alias alias) async {
    // The provider re-checks availability before writing, so a target that
    // went away between render and tap is dropped there rather than here.
    feedBack();
    await ref.read(aliasesProvider.notifier).activate(alias.id);
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(aliasesProvider).valueOrNull ?? const [];
    final group = _group(groups);
    if (group == null) {
      // The group was just deleted, or the cache is mid-refresh for another
      // session. Both read better as the empty state than as a blank pane.
      return EmptyState(
        title: context.l10n.aliasEmptyTitle,
        message: context.l10n.aliasEmptyMessage,
        icon: Icons.label_outline,
      );
    }

    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isRegexGroup = group.options.any((o) => o.isRegex);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme, group, isRegexGroup),
          if (saveError != null) ...[
            const SizedBox(height: 8),
            Text(saveError!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 8),
          // Regex groups route extra client-facing names to whichever option is
          // active, so managing them belongs beside the diagram of that routing
          // — this is the graph view's equivalent of the card view's inline
          // editor. It sits above the graph so the names are read before the
          // fan they feed into.
          if (isRegexGroup) ...[
            AliasAnnouncedNamesEditor(
              inputModelId: group.inputModelId,
              names: group.announcedNames,
            ),
            const SizedBox(height: 12),
          ],
          AliasRoutingGraph(
            // Keyed on the mode so switching Default → Fallback rebuilds the
            // node footers instead of animating between two different ideas of
            // what a node's last row is.
            key: ValueKey('${group.inputModelId}:${group.routeMode.name}'),
            group: group,
            saving: saving,
            onActivate: _activate,
            onMove: (index, offset) =>
                moveOption(group.inputModelId, group.options, index, offset),
          ),
          const SizedBox(height: 12),
          Text(
            switch (group.routeMode) {
              AliasRouteMode.defaultMode => l10n.aliasGraphStageDefault,
              AliasRouteMode.loadBalance => l10n.aliasGraphStageLoadBalance,
              AliasRouteMode.fallback => l10n.aliasGraphStageFallback,
            },
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// Group identity + the same controls the card view's header carries, minus
  /// the chevron (there is nothing to collapse here) and the drag handle (the
  /// master pane owns group order).
  ///
  /// Laid out like the card view's wide header rather than as a [Wrap]: the
  /// identity is on the left and the route-mode picker plus the add/delete
  /// buttons are flush right, so the controls sit in the same place in both
  /// views. A `Wrap` dropped them straight after the identity, which read as
  /// left-aligned. Below 640 px the card view stacks the same controls under
  /// the heading, and so does this.
  Widget _buildHeader(ThemeData theme, AliasGroup group, bool isRegexGroup) {
    final l10n = context.l10n;
    final identity = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ModelIcon(modelId: group.inputModelId, size: 22),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            group.inputModelId,
            style: theme.textTheme.titleMedium?.copyWith(
              color: context.accent,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (isRegexGroup) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.purple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              l10n.aliasRegexPill,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: Colors.purple,
              ),
            ),
          ),
        ],
        const SizedBox(width: 8),
        Text(
          l10n.aliasOptionsCount(group.options.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
    final buttons = AliasGroupActionButtons(
      inputModelId: group.inputModelId,
      enabled: !saving,
      onDelete: () => confirmDeleteGroup(group.inputModelId),
    );
    final picker = AliasRoutingPicker(
      value: group.routeMode,
      enabled: !saving,
      onChanged: (mode) => saveGroup(group.inputModelId, mode: mode),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              identity,
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IntrinsicWidth(
                    child: AliasRoutingPicker(
                      value: group.routeMode,
                      compact: true,
                      enabled: !saving,
                      onChanged: (mode) =>
                          saveGroup(group.inputModelId, mode: mode),
                    ),
                  ),
                  buttons,
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: identity),
            const SizedBox(width: 16),
            picker,
            const SizedBox(width: 12),
            buttons,
          ],
        );
      },
    );
  }
}

/// Phone-only route: pushes an [AliasGraphView] for [inputModelId] on top of
/// the group list, so the phone and wide layouts render the same widget.
///
/// A plain `MaterialPageRoute` rather than a go_router sub-route — the same
/// choice the Providers tab makes for its detail pane, and it keeps the tab's
/// navigation stack out of the route table.
class AliasGraphOnlyRoute extends ConsumerWidget {
  final String inputModelId;

  const AliasGraphOnlyRoute({super.key, required this.inputModelId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(aliasesProvider).valueOrNull ?? const [];
    final exists = groups.any((g) => g.inputModelId == inputModelId);
    return Scaffold(
      appBar: AppBar(
        title: Text(inputModelId, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (exists)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: context.l10n.widgetRefresh,
              onPressed: () => ref.read(aliasesProvider.notifier).refresh(),
            ),
        ],
      ),
      body: AliasGraphView(inputModelId: inputModelId),
    );
  }
}

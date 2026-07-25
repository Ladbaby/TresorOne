import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';

/// Phase 3 — Aliases List View.
///
/// Collapsible-section style (inspired by FlClash): groups rendered as
/// expandable cards in a single scrollable list. Tapping a group header
/// toggles its alias options. Expanded groups show a responsive grid of
/// option cards sized to fill the available width.
class AliasListView extends ConsumerStatefulWidget {
  final List<AliasGroup> groups;

  const AliasListView({super.key, required this.groups});

  @override
  ConsumerState<AliasListView> createState() => _AliasListViewState();
}

class _AliasListViewState extends ConsumerState<AliasListView> {
  // All groups expanded by default. Keys are inputModelId. A group is only
  // present in this set when the user has explicitly collapsed it.
  final _collapsedGroups = <String>{};

  void _toggleGroup(String inputModelId) {
    setState(() {
      if (_collapsedGroups.contains(inputModelId)) {
        _collapsedGroups.remove(inputModelId);
      } else {
        _collapsedGroups.add(inputModelId);
      }
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    // [onReorderItem] already adjusts [newIndex] for us when moving an
    // item downward, so the index is the desired insertion slot directly.
    final ids = widget.groups.map((g) => g.inputModelId).toList();
    final id = ids.removeAt(oldIndex);
    ids.insert(newIndex, id);
    ref.read(aliasesProvider.notifier).reorderGroups(ids);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.groups.isEmpty) {
      return const EmptyState(
        title: 'No aliases yet',
        message:
            'Create your first alias group to map input models to downstream providers.',
        icon: Icons.label_outline,
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      buildDefaultDragHandles: false,
      onReorderItem: _onReorder,
      itemCount: widget.groups.length,
      itemBuilder: (context, index) {
        final group = widget.groups[index];
        final isExpanded = !_collapsedGroups.contains(group.inputModelId);
        return _AliasGroupSection(
          key: ValueKey(group.inputModelId),
          group: group,
          index: index,
          isExpanded: isExpanded,
          onToggle: () => _toggleGroup(group.inputModelId),
        );
      },
    );
  }
}

/// A single group section: header + expandable option grid.
class _AliasGroupSection extends ConsumerStatefulWidget {
  final AliasGroup group;
  final int index;
  final bool isExpanded;
  final VoidCallback onToggle;

  const _AliasGroupSection({
    super.key,
    required this.group,
    required this.index,
    required this.isExpanded,
    required this.onToggle,
  });

  @override
  ConsumerState<_AliasGroupSection> createState() => _AliasGroupSectionState();
}

class _AliasGroupSectionState extends ConsumerState<_AliasGroupSection> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRegexGroup = widget.group.options.any((o) => o.isRegex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Group header card
        _buildHeader(theme, isRegexGroup),
        const SizedBox(height: 4),

        // Expandable options grid
        if (widget.isExpanded)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildOptionsGrid(context),
          ),

        // Spacing between groups
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildOptionsGrid(BuildContext context) {
    final options = widget.group.options;
    if (options.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Account for the 32px horizontal padding around the grid
        final contentWidth = constraints.maxWidth;
        const spacing = 8.0;
        // Target tile width — tiles expand to fill the row once the
        // column count is fixed, matching the FlClash-style responsive
        // grid shown in the reference screenshot.
        const targetTileWidth = 280.0;
        // Column count is determined by available width, not by the number
        // of options — this ensures option cards across all groups share
        // the same width for a given screen size.
        final columns = (contentWidth / (targetTileWidth + spacing))
            .floor()
            .clamp(1, 6);
        final tileMaxWidth = (contentWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: options.map((alias) {
            return SizedBox(
              width: tileMaxWidth,
              child: _AliasOptionCard(key: ValueKey(alias.id), alias: alias),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildHeader(ThemeData theme, bool isRegexGroup) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onToggle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.2,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.15),
              ),
            ),
            child: Row(
              children: [
                // Expand/collapse chevron (rotated icon)
                _ChevronIcon(isExpanded: widget.isExpanded),
                const SizedBox(width: 10),

                // Group's input-model icon — mirrors Tresor's group header.
                ModelIcon(modelId: widget.group.inputModelId, size: 22),
                const SizedBox(width: 8),

                // Group name
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.group.inputModelId,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: context.accent,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isRegexGroup || widget.group.options.length > 1) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            if (isRegexGroup) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.purple.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: const Text(
                                  'regex',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.purple,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              '${widget.group.options.length} option${widget.group.options.length == 1 ? '' : 's'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // Action buttons
                TextButton.icon(
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: const Text('Option'),
                  onPressed: () {
                    final encoded = Uri.encodeQueryComponent(
                      widget.group.inputModelId,
                    );
                    context.push('/aliases/new?inputModel=$encoded');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: context.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: Size.zero,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: Colors.red,
                  ),
                  onPressed: () => _handleDeleteGroup(context),
                  tooltip: 'Delete group',
                  padding: const EdgeInsets.all(4),
                ),
                // Drag handle — long-press to reorder groups. The handle
                // only intercepts gestures that start on the icon, so the
                // header's tap-to-toggle behavior is preserved.
                ReorderableDragStartListener(
                  index: widget.index,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.drag_handle,
                      size: 18,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleDeleteGroup(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Group',
      message:
          'Delete all aliases for input model "${widget.group.inputModelId}"? This cannot be undone.',
      confirmText: 'Delete Group',
    );
    if (confirmed) {
      await ref
          .read(aliasesProvider.notifier)
          .deleteGroup(widget.group.inputModelId);
    }
  }
}

/// Chevron icon: points down when expanded, up when collapsed.
class _ChevronIcon extends StatelessWidget {
  final bool isExpanded;

  const _ChevronIcon({required this.isExpanded});

  @override
  Widget build(BuildContext context) {
    return Icon(
      isExpanded ? Icons.expand_more : Icons.expand_less,
      size: 20,
      color: context.accent,
    );
  }
}

/// A single alias option card for the list view.
///
/// Layout (matches the reference screenshot):
///   ┌─────────────────────────────────┐
///   │ model-id (bold, monospace)    × │   ← close button (delete)
///   │ [icon] Provider                │   ← provider in same row
///   └─────────────────────────────────┘
///
/// Tapping anywhere on the card (except the close button) activates the
/// alias. The card stretches to fill its allocated tile slot.
class _AliasOptionCard extends ConsumerWidget {
  final Alias alias;

  const _AliasOptionCard({super.key, required this.alias});

  Future<void> _handleDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Alias',
      message:
          'Delete alias "${alias.outputModelId}" for "${alias.inputModelId}"?',
    );
    if (confirmed) {
      ref.read(aliasesProvider.notifier).delete(alias.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final isActive = alias.isActive;

    final bgColor = isActive
        ? context.accent
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3);
    final borderColor = isActive
        ? context.accent
        : colorScheme.outline.withValues(alpha: 0.2);
    final textColor = isActive ? Colors.white : colorScheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (!isActive) {
            ref.read(aliasesProvider.notifier).activate(alias.id);
          }
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: isActive ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: model icon + model id + close button
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ModelIcon(modelId: alias.outputModelId, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      alias.outputModelId,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: 'Consolas',
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  // Close button — explicitly does NOT activate the alias.
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _handleDelete(context, ref),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: isActive
                            ? Colors.white.withValues(alpha: 0.95)
                            : colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Row 2: provider icon + provider name
              // (was: model-icon + API-format-icons + provider-name.
              // API-format icons are redundant with the icon column on
              // row 1 and Tresor shows the provider's icon here.)
              Row(
                children: [
                  ModelIcon(
                    modelId: alias.downstreamName ?? alias.downstreamId,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      alias.downstreamName ?? alias.downstreamId,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isActive
                            ? Colors.white.withValues(alpha: 0.85)
                            : colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

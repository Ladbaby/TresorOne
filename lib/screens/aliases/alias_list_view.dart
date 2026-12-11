import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/alias_announced_names_editor.dart';
import '../../widgets/alias_group_widgets.dart';
import '../../widgets/alias_option_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';
import 'alias_group_save.dart';

/// Phase 3 — Aliases List View.
///
/// Collapsible-section style: groups rendered as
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
    feedBack();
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
      return EmptyState(
        title: context.l10n.aliasEmptyTitle,
        message: context.l10n.aliasEmptyMessage,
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

class _AliasGroupSectionState extends ConsumerState<_AliasGroupSection>
    with AliasGroupSave<_AliasGroupSection> {
  void _move(int index, int offset) {
    moveOption(widget.group.inputModelId, widget.group.options, index, offset);
  }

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

        // Expandable body: regex groups also show the announced-names
        // editor above the options grid (matches the upstream web UI
        // layout where the editor sits inside the group card).
        if (widget.isExpanded)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (saveError != null)
                  Text(
                    saveError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (isRegexGroup)
                  AliasAnnouncedNamesEditor(
                    inputModelId: widget.group.inputModelId,
                    names: widget.group.announcedNames,
                  ),
                if (isRegexGroup) const SizedBox(height: 12),
                _buildOptionsGrid(context),
              ],
            ),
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
        // column count is fixed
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
          children: options.asMap().entries.map((entry) {
            final index = entry.key;
            final alias = entry.value;
            return SizedBox(
              width: tileMaxWidth,
              child: Column(
                children: [
                  if (!widget.group.supportsActivation)
                    AliasPriorityControls(
                      alias: alias,
                      index: index,
                      count: options.length,
                      enabled: !saving,
                      onMove: (offset) => _move(index, offset),
                    ),
                  AliasOptionCard(
                    key: ValueKey(alias.id),
                    alias: alias,
                    supportsActivation:
                        widget.group.supportsActivation && !saving,
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildHeader(ThemeData theme, bool isRegexGroup) {
    final l10n = context.l10n;
    final actions = <Widget>[
      AliasGroupActionButtons(
        inputModelId: widget.group.inputModelId,
        enabled: !saving,
        onDelete: () => confirmDeleteGroup(widget.group.inputModelId),
      ),
      ReorderableDragStartListener(
        index: widget.index,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            Icons.drag_handle,
            size: 18,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          ),
        ),
      ),
    ];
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 640;
                final heading = Row(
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
                          if (isRegexGroup ||
                              widget.group.options.length > 1) ...[
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              children: [
                                if (isRegexGroup) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.purple.withValues(
                                        alpha: 0.15,
                                      ),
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
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  l10n.aliasOptionsCount(
                                    widget.group.options.length,
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (!compact) ...[
                      const SizedBox(width: 16),
                      AliasRoutingPicker(
                        value: widget.group.routeMode,
                        enabled: !saving,
                        onChanged: (mode) =>
                            saveGroup(widget.group.inputModelId, mode: mode),
                      ),
                      const SizedBox(width: 12),
                      ...actions,
                    ],
                  ],
                );
                return compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IntrinsicWidth(
                                child: AliasRoutingPicker(
                                  value: widget.group.routeMode,
                                  compact: true,
                                  enabled: !saving,
                                  onChanged: (mode) => saveGroup(
                                    widget.group.inputModelId,
                                    mode: mode,
                                  ),
                                ),
                              ),
                              ...actions,
                            ],
                          ),
                        ],
                      )
                    : heading;
              },
            ),
          ),
        ),
      ),
    );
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

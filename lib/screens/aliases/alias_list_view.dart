import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';

/// Phase 3 — Aliases List View.
///
/// Collapsible-section style (inspired by FlClash): groups rendered as
/// expandable cards in a single scrollable list. Tapping a group header
/// toggles its alias options. Expanded groups show a grid of option cards.
class AliasListView extends ConsumerStatefulWidget {
  final List<AliasGroup> groups;

  const AliasListView({super.key, required this.groups});

  @override
  ConsumerState<AliasListView> createState() => _AliasListViewState();
}

class _AliasListViewState extends ConsumerState<AliasListView> {
  final _controller = ScrollController();
  final _expandedGroups = <String>{};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleGroup(String inputModelId) {
    setState(() {
      if (_expandedGroups.contains(inputModelId)) {
        _expandedGroups.remove(inputModelId);
      } else {
        _expandedGroups.add(inputModelId);
        // Auto-scroll to make the expanded content visible
        _scrollToGroup(inputModelId);
      }
    });
  }

  void _scrollToGroup(String inputModelId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_controller.hasClients) return;
      final targetKey = GlobalObjectKey<_AliasGroupSectionState>(inputModelId);
      final target = targetKey.currentContext;
      if (target == null) return;

      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        alignment: 0.2,
      );
    });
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

    return ListView.builder(
      controller: _controller,
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: widget.groups.length,
      itemBuilder: (context, index) {
        final group = widget.groups[index];
        return _AliasGroupSection(
          key: GlobalObjectKey(group.inputModelId),
          group: group,
          isExpanded: _expandedGroups.contains(group.inputModelId),
          onToggle: () => _toggleGroup(group.inputModelId),
        );
      },
    );
  }
}

/// A single group section: header + expandable option grid.
class _AliasGroupSection extends ConsumerStatefulWidget {
  final AliasGroup group;
  final bool isExpanded;
  final VoidCallback onToggle;

  const _AliasGroupSection({
    super.key,
    required this.group,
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

    final width = MediaQuery.sizeOf(context).width;
    // Account for the 32px horizontal padding
    final contentWidth = width - 32;
    final columns = contentWidth >= 700
        ? 3
        : contentWidth >= 400
        ? 2
        : 1;
    final tileMaxWidth = (contentWidth - 8 * (columns - 1)) / columns;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((alias) {
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: tileMaxWidth, minWidth: 180),
          child: _AliasOptionCard(key: ValueKey(alias.id), alias: alias),
        );
      }).toList(),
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

/// Chevron icon that rotates to indicate expand/collapse state.
class _ChevronIcon extends StatelessWidget {
  final bool isExpanded;

  const _ChevronIcon({required this.isExpanded});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: isExpanded ? 3.14159 / 2 : 0,
      child: Icon(Icons.expand_more, size: 20, color: context.accent),
    );
  }
}

/// A single alias option card for the list view.
///
/// Fixed-height card (64px) that works inside both Wrap (list mode) and
/// GridView (tab mode). Uses no Expanded widgets so it fits unbounded
/// height constraints from Wrap layouts.
class _AliasOptionCard extends ConsumerWidget {
  final Alias alias;

  const _AliasOptionCard({super.key, required this.alias});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = alias.isActive;

    return Slidable(
      key: ValueKey('slidable-${alias.id}'),
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          SlidableAction(
            onPressed: (_) async {
              final confirmed = await showConfirmDialog(
                context: context,
                title: 'Delete Alias',
                message:
                    'Delete alias "${alias.outputModelId}" for "${alias.inputModelId}"?',
              );
              if (confirmed) {
                ref.read(aliasesProvider.notifier).delete(alias.id);
              }
            },
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: 'Delete',
          ),
        ],
      ),
      child: SizedBox(
        height: 64,
        child: Container(
          decoration: BoxDecoration(
            color: isActive
                ? context.accent
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive
                  ? context.accent
                  : colorScheme.outline.withValues(alpha: 0.2),
              width: isActive ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header row: radio + delete
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        if (!isActive) {
                          ref.read(aliasesProvider.notifier).activate(alias.id);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          isActive
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 16,
                          color: isActive ? Colors.white : context.accent,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline,
                        size: 14,
                        color: isActive
                            ? Colors.white.withValues(alpha: 0.7)
                            : Colors.red.withValues(alpha: 0.7),
                      ),
                      onPressed: () async {
                        final confirmed = await showConfirmDialog(
                          context: context,
                          title: 'Delete Alias',
                          message:
                              'Delete alias "${alias.outputModelId}" for "${alias.inputModelId}"?',
                        );
                        if (confirmed) {
                          ref.read(aliasesProvider.notifier).delete(alias.id);
                        }
                      },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
              // Divider
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: colorScheme.outline.withValues(alpha: 0.15),
              ),
              // Body: format icons + model info
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    if (alias.apiFormats.isNotEmpty) ...[
                      ApiFormatIcons(
                        formats: alias.apiFormats,
                        size: 16,
                        spacing: 0,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            alias.outputModelId,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontFamily: 'Consolas',
                                  fontWeight: FontWeight.w700,
                                  color: isActive
                                      ? Colors.white
                                      : colorScheme.onSurface,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            alias.downstreamName ?? alias.downstreamId,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: isActive
                                      ? Colors.white.withValues(alpha: 0.75)
                                      : colorScheme.onSurface.withValues(
                                          alpha: 0.5,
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
            ],
          ),
        ),
      ),
    );
  }
}

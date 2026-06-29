import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/help_icon.dart';

/// Phase 3 — Aliases Grouped View.
///
/// Each section header represents an input model. Below each header are the
/// alias options (downstream + output model mappings). The active alias is
/// highlighted with a filled radio button and accent-colored background.
/// Tapping an inactive option hot-switches to it.
/// Groups can be reordered by dragging the drag handle.
class AliasListScreen extends ConsumerStatefulWidget {
  const AliasListScreen({super.key});

  @override
  ConsumerState<AliasListScreen> createState() => _AliasListScreenState();
}

class _AliasListScreenState extends ConsumerState<AliasListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(aliasesProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(aliasesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Aliases'),
            const SizedBox(width: 8),
            const HelpIcon(
              message:
                  "Change the actual model in use for client apps. e.g., "
                  "In order to let Claude Code (the client app) use "
                  "Deepseek V4 Flash (the downstream provider's model), "
                  "create a new alias group named 'claude.*', enable "
                  "regex pattern such that it matches 'claude-opus', "
                  "'claude-sonnent', and 'claude-haiku', then add "
                  "'deepseek-v4-flash' in output model IDs.",
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.read(aliasesProvider.notifier).refresh(),
          ),
        ],
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: 'Error loading aliases',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return const EmptyState(
              title: 'No aliases yet',
              message:
                  'Create your first alias group to map input models to downstream providers.',
              icon: Icons.label_outline,
            );
          }
          return _buildGroupedList(context, ref, groups);
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/aliases/new'),
        tooltip: 'Add alias group',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildGroupedList(
    BuildContext context,
    WidgetRef ref,
    List<AliasGroup> groups,
  ) {
    return ReorderableListView(
      padding: const EdgeInsets.only(bottom: 80),
      buildDefaultDragHandles: false,
      onReorderItem: (int oldIndex, int newIndex) {
        final ids = groups.map((g) => g.inputModelId).toList();
        final item = ids.removeAt(oldIndex);
        ids.insert(newIndex, item);
        ref.read(aliasesProvider.notifier).reorderGroups(ids);
      },
      children: groups.asMap().entries.map((entry) {
        return _AliasGroupCard(
          key: ValueKey(entry.value.inputModelId),
          group: entry.value,
          groupIndex: entry.key,
        );
      }).toList(),
    );
  }
}

/// A single group card: section header + alias options.
class _AliasGroupCard extends ConsumerWidget {
  final AliasGroup group;
  final int groupIndex;

  const _AliasGroupCard({
    super.key,
    required this.group,
    required this.groupIndex,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRegexGroup = group.options.any((o) => o.isRegex);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section header with drag handle on headline
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              // Draggable headline area
              Expanded(
                child: ReorderableDragStartListener(
                  index: groupIndex,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          group.inputModelId,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: context.accent,
                                fontWeight: FontWeight.bold,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isRegexGroup) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'regex',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.purple,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const HelpIcon(
                          size: 14,
                          color: Colors.purple,
                          message:
                              'This group uses a regex pattern — matches any '
                              'incoming model name the regex accepts. '
                              '(e.g., claude-opus.* matches both '
                              'claude-opus-4-7 and claude-opus-4-8)',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Add option button — adds a new downstream model to
              // this existing alias group (the input model id is
              // pre-filled in the form via the `inputModel` query
              // parameter).
              TextButton.icon(
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Add'),
                onPressed: () {
                  final encoded = Uri.encodeQueryComponent(group.inputModelId);
                  context.push('/aliases/new?inputModel=$encoded');
                },
                style: TextButton.styleFrom(foregroundColor: context.accent),
              ),
              // Delete group button
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: () async {
                  final confirmed = await showConfirmDialog(
                    context: context,
                    title: 'Delete Group',
                    message:
                        'Delete all aliases for input model "${group.inputModelId}"? This cannot be undone.',
                    confirmText: 'Delete Group',
                  );
                  if (confirmed) {
                    await ref
                        .read(aliasesProvider.notifier)
                        .deleteGroup(group.inputModelId);
                  }
                },
                tooltip: 'Delete group',
              ),
            ],
          ),
        ),

        // Alias options
        ...group.options.map((alias) {
          return _AliasOptionTile(
            key: ValueKey(alias.id),
            alias: alias,
            isLast: group.options.last == alias,
          );
        }),

        // Spacer between groups
        const SizedBox(height: 12),
      ],
    );
  }
}

/// A single alias option tile within a group.
class _AliasOptionTile extends ConsumerWidget {
  final Alias alias;
  final bool isLast;

  const _AliasOptionTile({
    super.key,
    required this.alias,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = alias.isActive;

    return Slidable(
      key: ValueKey('slidable-${alias.id}'),
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          // Delete action — the only option per the new design.
          // (Edit has been removed: alias options within a group are
          // managed via the Add button on the group header, and the
          // downstream/output-model can be re-set by deleting and
          // re-adding.)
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
      child: Container(
        margin: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 2,
          bottom: isLast ? 8 : 2,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? context.accent.withValues(alpha: 0.12)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive
                ? context.accent
                : colorScheme.outline.withValues(alpha: 0.2),
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: RadioGroup<bool>(
          groupValue: isActive,
          onChanged: (_) async {
            if (!isActive) {
              await ref.read(aliasesProvider.notifier).activate(alias.id);
            }
          },
          child: ListTile(
            leading: Radio(value: true, activeColor: context.accent),
            title: Text(
              alias.outputModelId,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                color: isActive ? context.accent : null,
              ),
            ),
            subtitle: Row(
              children: [
                if (alias.apiFormats.isNotEmpty) ...[
                  ApiFormatIcons(formats: alias.apiFormats),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    alias.downstreamName ?? alias.downstreamId,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (alias.isRegex)
                  Tooltip(
                    message: 'Regex matching',
                    child: const Icon(
                      Icons.code,
                      size: 16,
                      color: Colors.orange,
                    ),
                  ),
                const SizedBox(width: 4),
                if (isActive)
                  Tooltip(
                    message: 'Active',
                    child: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: context.accent,
                    ),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: Colors.red,
                  ),
                  onPressed: () async {
                    final confirmed = await showConfirmDialog(
                      context: context,
                      title: 'Delete Alias',
                      message:
                          'Delete alias "${alias.outputModelId}" for "${alias.inputModelId}"?',
                    );
                    if (confirmed) {
                      await ref.read(aliasesProvider.notifier).delete(alias.id);
                    }
                  },
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            onTap: () {
              if (!isActive) {
                ref.read(aliasesProvider.notifier).activate(alias.id);
              }
            },
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          ),
        ),
      ),
    );
  }
}

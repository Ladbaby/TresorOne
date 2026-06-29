import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../providers/alias_view_style_provider.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/help_icon.dart';
import 'alias_list_view.dart';

/// Phase 3 — Aliases screen with Tab and List view modes.
///
/// Tab mode: horizontally scrollable tabs at the top, one per alias group.
/// Below the tabs, a GridView of alias option cards for the selected group.
///
/// List mode: all groups rendered as expandable/collapsible sections in a
/// single scrollable list. Tapping a group header toggles its alias options.
///
/// The view mode preference is persisted via shared_preferences.
class AliasListScreen extends ConsumerStatefulWidget {
  const AliasListScreen({super.key});

  @override
  ConsumerState<AliasListScreen> createState() => _AliasListScreenState();
}

class _AliasListScreenState extends ConsumerState<AliasListScreen>
    with TickerProviderStateMixin {
  TabController? _tabController;
  final _hasMoreButtonNotifier = ValueNotifier<bool>(false);
  List<AliasGroup> _prevGroups = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(aliasesProvider.notifier).refresh();
      ref.read(aliasViewStyleSettingProvider.notifier).loadPersisted();
    });
  }

  @override
  void dispose() {
    _destroyTabController();
    _hasMoreButtonNotifier.dispose();
    super.dispose();
  }

  void _destroyTabController() {
    _tabController?.dispose();
    _tabController = null;
  }

  void _updateTabController(int length, int index) {
    _destroyTabController();
    if (length == 0) return;
    final realIndex = index < 0 ? 0 : index.clamp(0, length - 1);
    _tabController = TabController(
      length: length,
      initialIndex: realIndex,
      vsync: this,
    );
    _tabController?.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    // Tab changed; update is handled by the build method watching the provider.
  }

  void _showMoreMenu() {
    final groups = _prevGroups;
    if (groups.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _MoreGroupsSheet(
        groups: groups,
        onGroupSelected: (name) {
          final index = groups.indexWhere((g) => g.inputModelId == name);
          if (index >= 0 && _tabController != null) {
            _tabController!.animateTo(index);
          }
          Navigator.of(context).pop();
        },
        onReorder: (order) {
          ref.read(aliasesProvider.notifier).reorderGroups(order);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(aliasesProvider);
    final viewStyle = ref.watch(aliasViewStyleSettingProvider);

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
          // Settings menu (mode switch + refresh)
          _AliasSettingsMenu(
            viewStyle: viewStyle,
            onStyleChanged: (style) =>
                ref.read(aliasViewStyleSettingProvider.notifier).setStyle(style),
            onRefresh: () =>
                ref.read(aliasesProvider.notifier).refresh(),
          ),
          // Group actions dropdown (tab mode only, context-sensitive)
          if (viewStyle == AliasViewStyle.tab)
            ValueListenableBuilder(
              valueListenable: _hasMoreButtonNotifier,
              builder: (_, _, child) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_tabController != null && _prevGroups.isNotEmpty) ...[
                      _GroupActionsMenu(
                        group: _prevGroups[_tabController!.index],
                      ),
                      const SizedBox(width: 4),
                    ],
                    child!,
                  ],
                );
              },
              child: IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
                onPressed: () =>
                    ref.read(aliasesProvider.notifier).refresh(),
              ),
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
          if (viewStyle == AliasViewStyle.tab) {
            // Update TabController when groups change
            if (!listEquals(_prevGroups, groups)) {
              final prevIndex = _tabController?.index ?? 0;
              final prevNames =
                  _prevGroups.map((g) => g.inputModelId).toList();
              final currentNames =
                  groups.map((g) => g.inputModelId).toList();
              int newIndex = 0;
              if (_tabController != null && prevNames.isNotEmpty) {
                newIndex = currentNames.indexOf(prevNames[prevIndex]);
                if (newIndex < 0) newIndex = 0;
              }
              _updateTabController(groups.length, newIndex);
              _prevGroups = groups;
            }

            if (groups.isEmpty) {
              _destroyTabController();
              _prevGroups = [];
              return const EmptyState(
                title: 'No aliases yet',
                message:
                    'Create your first alias group to map input models to downstream providers.',
                icon: Icons.label_outline,
              );
            }

            return _buildTabView(context, groups);
          } else {
            // List mode
            _destroyTabController();
            _prevGroups = [];
            return groups.isEmpty
                ? const EmptyState(
                    title: 'No aliases yet',
                    message:
                        'Create your first alias group to map input models to downstream providers.',
                    icon: Icons.label_outline,
                  )
                : AliasListView(groups: groups);
          }
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/aliases/new'),
        tooltip: 'Add alias group',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildTabView(BuildContext context, List<AliasGroup> groups) {
    if (_tabController == null) return const SizedBox.shrink();

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // TabBar with overflow detection and "More" button
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            _hasMoreButtonNotifier.value =
                notification.metrics.maxScrollExtent > 0;
            return false;
          },
          child: ValueListenableBuilder(
            valueListenable: _hasMoreButtonNotifier,
            builder: (_, hasMore, child) {
              return Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [
                  TabBar(
                    controller: _tabController,
                    padding: EdgeInsets.only(
                      left: 16,
                      right: 16 + (hasMore ? 16 : 0),
                    ),
                    dividerColor: Colors.transparent,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    tabs: [
                      for (final group in groups)
                        Tab(
                          child: Text(
                            group.inputModelId,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                  if (hasMore)
                    Positioned(right: 0, child: child!),
                ],
              );
            },
            child: IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: _showMoreMenu,
              tooltip: 'All groups',
            ),
          ),
        ),
        // TabBarView: each tab shows a GridView of alias options
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              for (final group in groups)
                _AliasGroupView(
                  key: PageStorageKey<String>(group.inputModelId),
                  group: group,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Settings menu in the AppBar: mode switch + refresh.
class _AliasSettingsMenu extends ConsumerWidget {
  final AliasViewStyle viewStyle;
  final void Function(AliasViewStyle) onStyleChanged;
  final VoidCallback onRefresh;

  const _AliasSettingsMenu({
    required this.viewStyle,
    required this.onStyleChanged,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.settings),
      tooltip: 'Settings',
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'tab',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.view_carousel_outlined, size: 20),
              const SizedBox(width: 8),
              const Text('Tab'),
              if (viewStyle == AliasViewStyle.tab) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle, size: 18, color: context.accent),
              ],
            ],
          ),
        ),
        PopupMenuItem(
          value: 'list',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.view_list_outlined, size: 20),
              const SizedBox(width: 8),
              const Text('List'),
              if (viewStyle == AliasViewStyle.list) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle, size: 18, color: context.accent),
              ],
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'refresh',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.refresh, size: 20),
              SizedBox(width: 8),
              Text('Refresh'),
            ],
          ),
        ),
      ],
      onSelected: (value) {
        switch (value) {
          case 'tab':
            onStyleChanged(AliasViewStyle.tab);
          case 'list':
            onStyleChanged(AliasViewStyle.list);
          case 'refresh':
            onRefresh();
        }
      },
    );
  }
}

/// Context-sensitive group actions in the AppBar (tab mode only).
class _GroupActionsMenu extends ConsumerWidget {
  final AliasGroup group;

  const _GroupActionsMenu({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRegexGroup = group.options.any((o) => o.isRegex);

    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Group actions',
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'add_option',
          child: Row(
            children: [
              const Icon(Icons.add_circle_outline, size: 20),
              const SizedBox(width: 8),
              const Text('Add option'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete_group',
          child: Row(
            children: [
              const Icon(Icons.delete_outline, size: 20, color: Colors.red),
              const SizedBox(width: 8),
              const Text(
                'Delete group',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
        if (isRegexGroup) const PopupMenuDivider(),
        if (isRegexGroup)
          PopupMenuItem(
            value: 'reorder',
            child: Row(
              children: [
                const Icon(Icons.drag_indicator, size: 20),
                const SizedBox(width: 8),
                const Text('Reorder groups'),
              ],
            ),
          ),
      ],
      onSelected: (value) {
        if (value == 'add_option') {
          final encoded = Uri.encodeQueryComponent(group.inputModelId);
          context.push('/aliases/new?inputModel=$encoded');
        } else if (value == 'delete_group') {
          _handleDeleteGroup(context, ref);
        } else if (value == 'reorder') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Use the "All groups" menu to reorder'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      },
    );
  }

  Future<void> _handleDeleteGroup(
    BuildContext context,
    WidgetRef ref,
  ) async {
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
  }
}

/// Bottom sheet showing all groups for quick navigation and reordering.
class _MoreGroupsSheet extends ConsumerWidget {
  final List<AliasGroup> groups;
  final void Function(String) onGroupSelected;
  final void Function(List<String>) onReorder;

  const _MoreGroupsSheet({
    required this.groups,
    required this.onGroupSelected,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'All Groups',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a group to switch, or drag to reorder.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 16),
          _ReorderableGroupList(
            groups: groups,
            onGroupSelected: onGroupSelected,
            onReorder: onReorder,
          ),
        ],
      ),
    );
  }
}

/// Reorderable list of groups inside the "More" bottom sheet.
class _ReorderableGroupList extends ConsumerWidget {
  final List<AliasGroup> groups;
  final void Function(String) onGroupSelected;
  final void Function(List<String>) onReorder;

  const _ReorderableGroupList({
    required this.groups,
    required this.onGroupSelected,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ReorderableListView(
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) {
        final ids = groups.map((g) => g.inputModelId).toList();
        final item = ids.removeAt(oldIndex);
        ids.insert(newIndex, item);
        onReorder(ids);
      },
      children: groups.asMap().entries.map((entry) {
        return _GroupListTile(
          key: ValueKey(entry.value.inputModelId),
          group: entry.value,
          index: entry.key,
          onTap: () => onGroupSelected(entry.value.inputModelId),
        );
      }).toList(),
    );
  }
}

/// A single group tile in the "More" bottom sheet.
class _GroupListTile extends StatelessWidget {
  final AliasGroup group;
  final int index;
  final VoidCallback onTap;

  const _GroupListTile({
    super.key,
    required this.group,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRegexGroup = group.options.any((o) => o.isRegex);

    return ReorderableDragStartListener(
      index: index,
      child: Dismissible(
        key: ValueKey(group.inputModelId),
        direction: DismissDirection.endToStart,
        onDismissed: (direction) {
          // Visual feedback only; actual deletion handled by confirmation
        },
        background: Container(
          color: Colors.red,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 16),
          child: const Icon(Icons.delete, color: Colors.white),
        ),
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                // Drag handle
                Icon(
                  Icons.drag_indicator,
                  size: 18,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
                const SizedBox(width: 8),
                // Group name
                Expanded(
                  child: Text(
                    group.inputModelId,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Regex badge
                if (isRegexGroup) ...[
                  const SizedBox(width: 6),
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
                ],
                // Option count
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    '${group.options.length}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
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
}

/// A single group's GridView of alias option cards (tab mode).
class _AliasGroupView extends ConsumerWidget {
  final AliasGroup group;

  const _AliasGroupView({super.key, required this.group});

  int _columnsFor(double width) {
    if (width >= 1000) return 4;
    if (width >= 600) return 3;
    return 2;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (group.options.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.label_outline,
              size: 48,
              color: context.accent.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 12),
            Text(
              'No options in this group',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('Add option'),
              onPressed: () {
                final encoded =
                    Uri.encodeQueryComponent(group.inputModelId);
                context.push('/aliases/new?inputModel=$encoded');
              },
              style: TextButton.styleFrom(foregroundColor: context.accent),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 64,
          ),
          itemCount: group.options.length,
          itemBuilder: (_, index) {
            return _AliasOptionCard(
              key: ValueKey(group.options[index].id),
              alias: group.options[index],
            );
          },
        );
      },
    );
  }
}

/// A single alias option card in the group's GridView.
///
/// Adapts the existing tile design to fit a fixed-height grid cell.
/// Keeps radio button activation, Slidable delete, and provider format icons.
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
                  // Active radio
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
                  // Trailing delete button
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
            Expanded(
              child: Padding(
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
                                  : colorScheme.onSurface
                                      .withValues(alpha: 0.5),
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
          ],
        ),
      ),
    );
  }
}

/// Check if two lists are equal by identity or equality.
bool listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';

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
  bool _saving = false;
  String? _error;

  Future<void> _save({AliasRouteMode? mode, List<String>? order}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(aliasesProvider.notifier)
          .updateGroup(
            widget.group.inputModelId,
            routeMode: mode,
            optionOrder: order,
          );
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save routing: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _move(int index, int offset) {
    final order = widget.group.options.map((a) => a.id).toList();
    final id = order.removeAt(index);
    order.insert(index + offset, id);
    _save(order: order);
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
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (isRegexGroup)
                  _AnnouncedNamesEditor(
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
                    Row(
                      children: [
                        Text('Priority ${index + 1}'),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Move up ${alias.outputModelId}',
                          icon: const Icon(Icons.arrow_upward, size: 18),
                          onPressed: _saving || index == 0
                              ? null
                              : () => _move(index, -1),
                        ),
                        IconButton(
                          tooltip: 'Move down ${alias.outputModelId}',
                          icon: const Icon(Icons.arrow_downward, size: 18),
                          onPressed: _saving || index == options.length - 1
                              ? null
                              : () => _move(index, 1),
                        ),
                      ],
                    ),
                  _AliasOptionCard(
                    key: ValueKey(alias.id),
                    alias: alias,
                    supportsActivation:
                        widget.group.supportsActivation && !_saving,
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRoutingPicker(ThemeData theme) {
    final colors = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Routing',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 8),
        MenuAnchor(
          style: MenuStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.outlineVariant),
              ),
            ),
          ),
          menuChildren: [
            for (final mode in AliasRouteMode.values)
              MenuItemButton(
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(168, 40)),
                  foregroundColor: mode == widget.group.routeMode
                      ? WidgetStatePropertyAll(colors.primary)
                      : null,
                  backgroundColor: mode == widget.group.routeMode
                      ? WidgetStatePropertyAll(
                          colors.primary.withValues(alpha: 0.06),
                        )
                      : null,
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: mode == widget.group.routeMode
                          ? BorderSide(color: colors.primary)
                          : BorderSide.none,
                    ),
                  ),
                ),
                trailingIcon: mode == widget.group.routeMode
                    ? const Icon(Icons.check, size: 18)
                    : const SizedBox(width: 18),
                onPressed: _saving
                    ? null
                    : () {
                        if (mode != widget.group.routeMode) _save(mode: mode);
                      },
                child: Text(mode.label),
              ),
          ],
          builder: (context, controller, child) => OutlinedButton(
            onPressed: _saving
                ? null
                : () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.onSurface,
              backgroundColor: colors.surface.withValues(alpha: 0.6),
              side: BorderSide(color: colors.outline.withValues(alpha: 0.6)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(148, 36),
            ),
            child: Semantics(
              label: 'Routing mode for ${widget.group.inputModelId}',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(widget.group.routeMode.label),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(ThemeData theme, bool isRegexGroup) {
    final actions = <Widget>[
      TextButton.icon(
        icon: const Icon(Icons.add_circle_outline, size: 16),
        label: const Text('Option'),
        onPressed: () {
          final encoded = Uri.encodeQueryComponent(widget.group.inputModelId);
          context.push('/aliases/new?inputModel=$encoded');
        },
        style: TextButton.styleFrom(foregroundColor: context.accent),
      ),
      IconButton(
        icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
        onPressed: () => _handleDeleteGroup(context),
        tooltip: 'Delete group',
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
                      _buildRoutingPicker(theme),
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
                            children: [_buildRoutingPicker(theme), ...actions],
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

  Future<void> _handleDeleteGroup(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Group',
      message:
          'Delete all aliases for input model "${widget.group.inputModelId}"? This cannot be undone.',
      confirmText: 'Delete Group',
    );
    if (confirmed) {
      feedBack();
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
  final bool supportsActivation;

  const _AliasOptionCard({
    super.key,
    required this.alias,
    required this.supportsActivation,
  });

  Future<void> _handleDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Alias',
      message:
          'Delete alias "${alias.outputModelId}" for "${alias.inputModelId}"?',
    );
    if (confirmed) {
      feedBack();
      ref.read(aliasesProvider.notifier).delete(alias.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final downstreams = ref.watch(downstreamsProvider);
    final available =
        !downstreams.hasError &&
        downstreams.value?.any(
              (d) => d.id == alias.downstreamId && d.isEnabled,
            ) ==
            true;
    final isActive = supportsActivation && alias.isActive && available;

    // In dark mode [context.accent] (`colorScheme.primary`) is still a
    // bright saturated seed color, so painting it as a card background
    // looks like a neon sticker on a near-black surface. We swap to
    // `accentSurface`/`onAccentSurface` (Material 3's
    // primaryContainer/onPrimaryContainer role pair), which the
    // framework generates as a darker tint of the same seed with a
    // light-tint foreground — the card stays tonally consistent with
    // the user's accent in either brightness.
    final bgColor = isActive
        ? context.accentSurface
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3);
    final borderColor = isActive
        ? context.accentSurface
        : colorScheme.outline.withValues(alpha: 0.2);
    final textColor = isActive
        ? context.onAccentSurface
        : colorScheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: available && supportsActivation
            ? () {
                final current = ref.read(downstreamsProvider);
                if (!alias.isActive &&
                    !current.hasError &&
                    current.value?.any(
                          (d) => d.id == alias.downstreamId && d.isEnabled,
                        ) ==
                        true) {
                  feedBack();
                  ref.read(aliasesProvider.notifier).activate(alias.id);
                }
              }
            : null,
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
              if (!available)
                Text(
                  alias.isActive
                      ? 'Configured active • target unavailable'
                      : 'Target unavailable',
                  style: theme.textTheme.labelSmall,
                ),
              // Row 1: model icon + model id + close button
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ModelIcon(modelId: alias.outputModelId, size: 22),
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
                            ? context.onAccentSurface.withValues(alpha: 0.95)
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
              // The provider icon is softened so the
              // primary model-id icon on row 1 stays visually dominant.
              Row(
                children: [
                  ModelIcon(
                    modelId: alias.downstreamName ?? alias.downstreamId,
                    size: 16,
                    opacity: 0.7,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      alias.downstreamName ?? alias.downstreamId,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isActive
                            ? context.onAccentSurface.withValues(alpha: 0.85)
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

/// Inline editor for the "(Optional) Announced names" field on a regex
/// alias group.
///
/// Mirrors the Tresor web UI:
/// - Header row with the label, a help tooltip, and a "+ Add Name" button.
/// - Chip row with one pill per existing name; each chip has a `×` to
///   remove it. The "+ Add Name" button is always visible in the
///   header row (matching the upstream behavior); chips have their
///   own per-chip "×" buttons for removal.
/// - Inline text input row + Add + Cancel buttons, toggled by the
///   "+ Add Name" button. Hides itself when the user finishes or
///   cancels. Validation errors from the daemon are shown below the
///   input row in red and the local state is rolled back to the
///   pre-edit snapshot.
///
/// The widget owns optimistic local state: edits are applied to the
/// displayed list immediately, and the server is asked to persist the
/// change via the alias provider. A failure rolls back to the snapshot
/// and surfaces the error via a [SnackBar].
class _AnnouncedNamesEditor extends ConsumerStatefulWidget {
  final String inputModelId;
  final List<String> names;

  const _AnnouncedNamesEditor({
    required this.inputModelId,
    required this.names,
  });

  @override
  ConsumerState<_AnnouncedNamesEditor> createState() =>
      _AnnouncedNamesEditorState();
}

class _AnnouncedNamesEditorState extends ConsumerState<_AnnouncedNamesEditor> {
  late List<String> _names;
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  bool _isAdding = false;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _names = List<String>.from(widget.names);
  }

  @override
  void didUpdateWidget(covariant _AnnouncedNamesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // When the cached alias groups are refreshed (e.g. after a successful
    // save), the parent passes us the canonical list. If we're not in the
    // middle of an edit, snap to the new value so the UI matches the
    // server-side state.
    if (!_isSaving && !_isAdding && !_listsEqual(_names, widget.names)) {
      _names = List<String>.from(widget.names);
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _startAdding() {
    setState(() {
      _isAdding = true;
      _errorText = null;
      _inputController.clear();
    });
    // Request focus on the next frame so the input is fully mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocusNode.requestFocus();
    });
  }

  void _cancelAdding() {
    setState(() {
      _isAdding = false;
      _errorText = null;
      _inputController.clear();
    });
  }

  Future<void> _commitAdd() async {
    final raw = _inputController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorText = 'Name must not be empty');
      return;
    }
    if (_names.contains(raw)) {
      setState(() => _errorText = '"$raw" is already in the list');
      return;
    }
    final snapshot = List<String>.from(_names);
    final next = [..._names, raw];
    setState(() {
      _names = next;
      _isAdding = false;
      _inputController.clear();
      _errorText = null;
      _isSaving = true;
    });
    await _persist(snapshot, next);
  }

  Future<void> _remove(String name) async {
    final snapshot = List<String>.from(_names);
    final next = _names.where((n) => n != name).toList();
    setState(() {
      _names = next;
      _isSaving = true;
    });
    await _persist(snapshot, next);
  }

  Future<void> _persist(List<String> snapshot, List<String> next) async {
    try {
      await ref
          .read(aliasesProvider.notifier)
          .updateAnnouncedNames(inputModelId: widget.inputModelId, names: next);
      if (!mounted) return;
      setState(() => _isSaving = false);
    } catch (e) {
      if (!mounted) return;
      // Roll back to the snapshot and surface the error.
      setState(() {
        _names = snapshot;
        _isSaving = false;
        _errorText = e.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update announced names: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasNames = _names.isNotEmpty;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        // Subtle blue tint to match the upstream web UI's
        // .alias-announced-names background.
        color: colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: label + tooltip + Add Name button.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      '(Optional) Announced names',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message:
                          'The regex pattern will not appear in LLM Apps\' "Fetch Available Models" results (i.e., /v1/models results). Instead, you can specify concrete model IDs here that will appear in available models. (e.g., regex pattern "claude-sonnet.*" is not discoverable, but its announced names "claude-sonnet-4-6" and "claude-sonnet-5" are discoverable.)  Each name must match the regex pattern above, and must not collide with existing downstream model IDs or other aliases.',
                      preferBelow: false,
                      waitDuration: const Duration(milliseconds: 300),
                      child: Icon(
                        Icons.help_outline,
                        size: 16,
                        color: colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              // "+ Add Name" is always visible (matches the upstream Tresor
              // web UI: the toggle in the header row stays visible whether
              // or not chips exist). Once chips are present, users can
              // still remove them via per-chip "×".
              TextButton.icon(
                onPressed: (_isSaving || _isAdding) ? null : _startAdding,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Name'),
                style: TextButton.styleFrom(
                  foregroundColor: context.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Chips row.
          if (hasNames)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _names.map((name) => _Chip(name: name)).toList(),
            ),

          // Inline input row.
          if (_isAdding) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    focusNode: _inputFocusNode,
                    autofocus: true,
                    enabled: !_isSaving,
                    style: const TextStyle(fontFamily: 'Consolas'),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Type an announced name',
                      border: const OutlineInputBorder(),
                      errorText: _errorText,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    onSubmitted: (_) => _commitAdd(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _isSaving ? null : _commitAdd,
                  style: FilledButton.styleFrom(
                    backgroundColor: context.accent,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Add'),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: _isSaving ? null : _cancelAdding,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ] else if (_errorText != null && !hasNames) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Single chip in the announced-names editor. Tapping the `×` removes the
/// name from the parent editor's local state and triggers a save.
class _Chip extends ConsumerWidget {
  final String name;

  const _Chip({required this.name});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final editor = _findEditor(context);
    final isSaving = editor?._isSaving ?? false;

    return Container(
      decoration: BoxDecoration(
        // Use `accentSurface`/`onAccentSurface` so the chip stays a
        // dark, tonally-consistent tint of the user's accent in dark
        // mode instead of the bright `colorScheme.primary` (which
        // looks like a neon pill against the dark surface).
        color: context.accentSurface,
        borderRadius: BorderRadius.circular(999),
      ),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'Consolas',
              fontWeight: FontWeight.w600,
              color: context.onAccentSurface,
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: isSaving ? null : () => editor?._remove(name),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close,
                size: 14,
                color: context.onAccentSurface.withValues(alpha: 0.95),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Walk up the widget tree to find the enclosing [_AnnouncedNamesEditor]
  /// state. Avoids coupling the chip to its parent via prop drilling.
  _AnnouncedNamesEditorState? _findEditor(BuildContext context) {
    _AnnouncedNamesEditorState? found;
    context.visitAncestorElements((element) {
      if (element is StatefulElement &&
          element.state is _AnnouncedNamesEditorState) {
        found = element.state as _AnnouncedNamesEditorState;
        return false;
      }
      return true;
    });
    return found;
  }
}

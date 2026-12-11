import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fonts.dart';
import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../utils/haptic_feedback.dart';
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
    final l10n = context.l10n;
    final raw = _inputController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorText = l10n.aliasAnnouncedEmptyError);
      return;
    }
    if (_names.contains(raw)) {
      setState(() => _errorText = l10n.aliasAnnouncedDuplicateError(raw));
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
          content: Text(context.l10n.aliasAnnouncedUpdateFailed('$e')),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;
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
                      l10n.aliasAnnouncedLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: l10n.aliasAnnouncedTooltip,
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
                label: Text(l10n.aliasAnnouncedAddName),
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
              children: _names
                  .map(
                    (name) => AliasNameChip(
                      name: name,
                      busy: _isSaving,
                      onRemove: () => _remove(name),
                    ),
                  )
                  .toList(),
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
                    style: monoStyle(const TextStyle()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.aliasAnnouncedHint,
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
                  child: Text(l10n.widgetAdd),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: _isSaving ? null : _cancelAdding,
                  child: Text(l10n.actionCancel),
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

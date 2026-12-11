import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/fonts.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../providers/alias_provider.dart';
import 'alias_group_widgets.dart';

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
class AliasAnnouncedNamesEditor extends ConsumerStatefulWidget {
  final String inputModelId;
  final List<String> names;

  const AliasAnnouncedNamesEditor({
    super.key,
    required this.inputModelId,
    required this.names,
  });

  @override
  ConsumerState<AliasAnnouncedNamesEditor> createState() =>
      _AliasAnnouncedNamesEditorState();
}

class _AliasAnnouncedNamesEditorState
    extends ConsumerState<AliasAnnouncedNamesEditor> {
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
  void didUpdateWidget(covariant AliasAnnouncedNamesEditor oldWidget) {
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

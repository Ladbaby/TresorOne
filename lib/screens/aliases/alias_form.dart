import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../models/downstream.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/section_header.dart';

/// Phase 3 — Alias Create/Edit screen.
///
/// Form for creating or editing an alias mapping from input model to downstream
/// output model. Supports downstream selection and output model ID.
///
/// The form supports three modes:
/// - New alias group: no `existing` and no `prefilledInputModelId` — user types
///   a new input model id and picks a downstream + output model.
/// - Edit alias: `existing` is provided — input model is read-only.
/// - Add to existing group: `prefilledInputModelId` is set — input model is
///   read-only and pre-filled with the group's id, so the new alias is added
///   to that group on save.
class AliasFormScreen extends ConsumerStatefulWidget {
  /// The alias to edit, or null for a new alias.
  final Alias? existing;

  /// When non-null, the form starts in "add to existing group" mode:
  /// the input model field is pre-filled and read-only.
  final String? prefilledInputModelId;

  const AliasFormScreen({super.key, this.existing, this.prefilledInputModelId});

  @override
  ConsumerState<AliasFormScreen> createState() => _AliasFormScreenState();
}

class _AliasFormScreenState extends ConsumerState<AliasFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _inputModelController = TextEditingController();

  bool _isLoading = false;
  String? _selectedDownstreamId;

  /// Selected output model IDs. Supports multi-select so a single
  /// group can fan out to several downstream models in one shot (the
  /// daemon still stores one alias per `output_model_id`, so on save
  /// we create one alias per selected id). Empty set means the user
  /// hasn't picked anything yet.
  ///
  /// In edit mode the server-side alias has a single `output_model_id`
  /// — we keep the multi-select set as a one-element view of it for
  /// consistency, and on save we update the existing alias with the
  /// first id (the user can switch to the multi-create flow by
  /// switching to "Add to Group" mode in the alias list).
  final Set<String> _selectedOutputModelIds = <String>{};

  /// True when the input model id is fixed (edit mode or add-to-group).
  bool get _inputModelIsLocked =>
      widget.existing != null ||
      (widget.prefilledInputModelId?.isNotEmpty ?? false);

  /// The input model id this form will save. In edit mode it's the
  /// existing alias's id; in add-to-group mode it's the prefilled id;
  /// otherwise the user types it.
  String? get _effectiveInputModelId =>
      widget.existing?.inputModelId ??
      (widget.prefilledInputModelId?.isNotEmpty ?? false
          ? widget.prefilledInputModelId
          : null);

  /// True when the form is bound to an existing group via its "Add"
  /// button (new alias + prefilled input model id).
  bool get _isAddToGroup =>
      widget.existing == null &&
      (widget.prefilledInputModelId?.isNotEmpty ?? false);

  /// Output model IDs already present in the target group, in add-to-group
  /// mode only. These are excluded from the selectable list so the user
  /// can't re-add a model the group already routes to. Empty in every
  /// other mode — the full downstream model list stays available.
  Set<String> get _existingGroupOutputIds {
    if (!_isAddToGroup) return const <String>{};
    final groupInputId = widget.prefilledInputModelId!;
    final groups = ref.watch(aliasesProvider).value ?? const <AliasGroup>[];
    final used = <String>{};
    for (final g in groups) {
      if (g.inputModelId == groupInputId) {
        for (final o in g.options) {
          if (o.outputModelId.isNotEmpty) used.add(o.outputModelId);
        }
        break;
      }
    }
    return used;
  }

  @override
  void initState() {
    super.initState();
    // Ensure downstreams are loaded for the dropdown
    Future.microtask(() => ref.read(downstreamsProvider.notifier).refresh());
    if (widget.existing != null) {
      final a = widget.existing!;
      _inputModelController.text = a.inputModelId;
      _selectedDownstreamId = a.downstreamId;
      _selectedOutputModelIds
        ..clear()
        ..add(a.outputModelId);
    } else if (widget.prefilledInputModelId != null &&
        widget.prefilledInputModelId!.isNotEmpty) {
      _inputModelController.text = widget.prefilledInputModelId!;
    }
  }

  @override
  void dispose() {
    _inputModelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    final isAddToGroup =
        isNew && (widget.prefilledInputModelId?.isNotEmpty ?? false);
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isNew ? (isAddToGroup ? 'Add to Group' : 'New Alias') : 'Edit Alias',
        ),
        actions: [
          if (!isNew && !_isLoading)
            TextButton(
              onPressed: _save,
              style: TextButton.styleFrom(foregroundColor: context.accent),
              child: const Text('Save'),
            ),
        ],
      ),
      body: downstreamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: 'Error loading downstreams',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (downstreams) {
          if (downstreams.isEmpty && isNew) {
            return const EmptyState(
              title: 'No downstreams configured',
              message: 'Create a downstream first before adding aliases.',
              icon: Icons.cloud_outlined,
            );
          }

          return Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Input Model ID — read-only when the form is bound
                  // to an existing alias (edit) or an existing group
                  // (add-to-group via the group's Add button).
                  if (_inputModelIsLocked) ...[
                    SectionHeader(
                      title: 'Input Model',
                      subtitle: widget.existing != null
                          ? 'Cannot be changed after creation'
                          : 'Pre-filled from the group',
                      tooltip:
                          "Model name used in client apps (e.g, Claude "
                          "Code, Codex, Gemini CLI). Tresor changes the "
                          "actual model in use for these apps, by routing "
                          "requests to the selected downstream model "
                          "instead.",
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _inputModelController,
                      enabled: false,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.input),
                        border: const OutlineInputBorder(),
                        suffixIcon: const Icon(
                          Icons.lock,
                          size: 18,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    // Input Model ID — free-form for a brand-new group.
                    SectionHeader(
                      title: 'Input Model',
                      subtitle: 'The model name clients request',
                      tooltip:
                          "Model name used in client apps (e.g, Claude "
                          "Code, Codex, Gemini CLI). Tresor changes the "
                          "actual model in use for these apps, by routing "
                          "requests to the selected downstream model "
                          "instead.",
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _inputModelController,
                      decoration: const InputDecoration(
                        labelText: 'Input Model ID',
                        prefixIcon: Icon(Icons.input),
                        border: OutlineInputBorder(),
                        hintText: 'e.g. gpt-4, claude-sonnet-4-20250514',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Input model ID is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Downstream dropdown
                  SectionHeader(title: 'Downstream'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedDownstreamId,
                    hint: const Text('Select a downstream'),
                    isDense: true,
                    items: downstreams.map((d) {
                      final isCurrent = d.id == _selectedDownstreamId;
                      return DropdownMenuItem(
                        value: d.id,
                        child: Text(
                          d.name,
                          style: TextStyle(
                            fontWeight: isCurrent ? FontWeight.bold : null,
                            color: isCurrent ? context.accent : null,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedDownstreamId = v;
                          // Reset the output model — the new downstream
                          // exposes a different set of model IDs.
                          _selectedOutputModelIds.clear();
                        });
                      }
                    },
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.cloud_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) {
                        return 'Please select a downstream';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),

                  // Output Model ID — selectable list of known model IDs
                  // exposed by the selected downstream. Falls back to a
                  // text field if the downstream has no output_model_ids
                  // configured (rare; the user can still type one).
                  SectionHeader(
                    title: 'Output Model ID',
                    subtitle: 'The model ID used when calling this downstream',
                    tooltip:
                        "Model(s) you actually want to use, from the "
                        "downstream provider. Tresor will route "
                        "requests to the selected downstream model "
                        "instead.",
                  ),
                  const SizedBox(height: 8),
                  _buildOutputModelField(
                    selectedDownstreamId: _selectedDownstreamId,
                    downstreams: downstreams,
                  ),

                  // Show downstream name when editing
                  if (!isNew && widget.existing?.downstreamName != null) ...[
                    const SizedBox(height: 24),
                    _InfoTile(
                      label: 'Downstream Name',
                      value: widget.existing!.downstreamName!,
                    ),
                  ],

                  // Action buttons. For create and add-to-group modes the
                  // confirm button only appears once the user has picked
                  // at least one model, so an empty selection can never be
                  // saved. Edit mode keeps it always visible.
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => context.pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      if (!isNew || _selectedOutputModelIds.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _isLoading ? null : _save,
                            style: FilledButton.styleFrom(
                              backgroundColor: context.accent,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isNew
                                        ? (isAddToGroup ? 'Add' : 'Create')
                                        : 'Save',
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final inputModelId = _inputModelIsLocked
        ? (_effectiveInputModelId ?? '')
        : _inputModelController.text.trim();
    final downstreamId = _selectedDownstreamId!;

    // Build the list of output model IDs to save. The form's
    // multi-select set is the source of truth. For the text-field
    // fallback (downstream has no `output_model_ids`) the user types
    // one model per line; we split, trim, and dedupe.
    List<String> outputModelIds = _selectedOutputModelIds
        .where((id) => id.isNotEmpty)
        .toList(growable: false);

    // If the selection is empty (e.g. the user just switched downstreams
    // and the post-frame callback hasn't run yet), fall back to the
    // first known model of the selected downstream so we never POST an
    // empty string. This matches the previous single-select behavior.
    if (outputModelIds.isEmpty) {
      final matches = ref
          .read(downstreamsProvider)
          .maybeWhen(
            data: (list) =>
                list.where((d) => d.id == _selectedDownstreamId).toList(),
            orElse: () => const [],
          );
      if (matches.isNotEmpty && matches.first.outputModelIds.isNotEmpty) {
        outputModelIds = [matches.first.outputModelIds.first];
      } else {
        outputModelIds = [''];
      }
    }

    // In edit mode, an alias row holds a single output_model_id on the
    // server side. We update only the first selected model and warn the
    // user if they had picked more than one (the form is showing the
    // full multi-select grid for visual consistency, but we don't
    // silently drop data). To create additional aliases the user can
    // switch to the group's "Add" flow.
    if (widget.existing != null) {
      final alias = Alias(
        id: widget.existing!.id,
        inputModelId: inputModelId,
        downstreamId: downstreamId,
        downstreamName: widget.existing!.downstreamName,
        outputModelId: outputModelIds.first,
        isActive: widget.existing!.isActive,
        isRegex: widget.existing!.isRegex,
        groupOrder: widget.existing!.groupOrder,
        createdAt: widget.existing!.createdAt,
      );
      try {
        await ref.read(aliasesProvider.notifier).update(alias);
        if (!mounted) return;
        if (outputModelIds.length > 1) {
          // Inform the user that only one row was updated; the rest
          // need to be added separately if desired.
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Updated output model to "${outputModelIds.first}". '
                'Use "Add" on the group to create aliases for the '
                'other selected models.',
              ),
              backgroundColor: context.accent,
            ),
          );
        } else {
          feedBack();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Alias updated for "${alias.inputModelId}"'),
              backgroundColor: context.accent,
            ),
          );
        }
        context.pop(true);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Save failed: $e'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
      return;
    }

    // New-alias path: create one alias row per selected output model.
    // The daemon stores one Alias per (input_model_id, output_model_id)
    // pair, so a multi-select translates to multiple POSTs in the
    // same group. groupOrder matches the existing option's order so
    // the new rows land in a sensible position in the list.
    final isAddToGroup = (widget.prefilledInputModelId?.isNotEmpty ?? false);
    try {
      final notifier = ref.read(aliasesProvider.notifier);
      // Seed groupOrder from the most recent group with this input
      // model, so the new aliases land at the end of the existing
      // group rather than the top of the list.
      var baseGroupOrder = 0;
      var groupExists = false;
      final groups = ref.read(aliasesProvider).value ?? const <AliasGroup>[];
      for (final g in groups) {
        if (g.inputModelId == inputModelId) {
          baseGroupOrder = g.options
              .map((o) => o.groupOrder)
              .fold<int>(0, (a, b) => a > b ? a : b);
          groupExists = true;
          break;
        }
      }

      // Track the id of the first created alias so we can activate it
      // if the group is brand new. The daemon doesn't automatically
      // mark the first row of a fresh group as active (a new group
      // can have multiple aliases created at once, and the daemon
      // leaves `active_id` null until the user picks one). Without an
      // explicit activate, the new group's options all render in the
      // inactive style and the user has to tap one to select it.
      String? firstCreatedId;
      for (var i = 0; i < outputModelIds.length; i++) {
        final alias = Alias(
          id: '',
          inputModelId: inputModelId,
          downstreamId: downstreamId,
          downstreamName: null,
          outputModelId: outputModelIds[i],
          isActive: i == 0, // hint, but server may ignore — see activate below
          isRegex: false,
          groupOrder: baseGroupOrder + 1 + i,
          createdAt: DateTime.now(),
        );
        final created = await notifier.create(alias);
        if (i == 0) firstCreatedId = created?.id;
      }

      // If this created a brand-new group, activate the first option
      // so the daemon routes requests to it and the list view renders
      // it in the active style. We do this for the *first* option
      // regardless of how many were created: for a single-alias group
      // there's no other choice, and for a multi-create on a fresh
      // group the user has just chosen a set of models and the first
      // is a reasonable default until they pick a different active.
      if (!groupExists && firstCreatedId != null && firstCreatedId.isNotEmpty) {
        await notifier.activate(firstCreatedId);
      }

      if (!mounted) return;
      feedBack();
      final count = outputModelIds.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAddToGroup
                ? 'Added $count alias${count == 1 ? '' : 'es'} to '
                      'group "$inputModelId"'
                : 'Created $count alias${count == 1 ? '' : 'es'} for '
                      '"$inputModelId"',
          ),
          backgroundColor: context.accent,
        ),
      );
      context.pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save failed: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Build the Output Model ID widget. Prefers a multi-selectable grid
  /// of the downstream's known `output_model_ids`; falls back to a
  /// multi-line text field (one model per line) if the downstream has
  /// no models registered yet (or no downstream is selected).
  Widget _buildOutputModelField({
    required String? selectedDownstreamId,
    required List<Downstream> downstreams,
  }) {
    final theme = Theme.of(context);
    final Downstream? selected;
    if (selectedDownstreamId == null) {
      selected = null;
    } else {
      final matches = downstreams.where((d) => d.id == selectedDownstreamId);
      selected = matches.isEmpty ? null : matches.first;
    }

    final Set<String> existing = _existingGroupOutputIds;
    // In add-to-group mode, drop models the group already routes to so
    // the user can't re-add an alias that already exists.
    final List<String> modelIds = selected != null
        ? selected.outputModelIds.where((id) => !existing.contains(id)).toList()
        : const <String>[];
    final hasOptions = selected != null && modelIds.isNotEmpty;

    if (!hasOptions) {
      return _OutputModelTextField(
        initialValue: _selectedOutputModelIds.join('\n'),
        enabled: selectedDownstreamId != null,
        onChanged: (text) {
          _selectedOutputModelIds
            ..clear()
            ..addAll(
              text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty),
            );
        },
      );
    }

    // No auto pre-selection: the user must explicitly pick which model(s)
    // to add. The confirm button only appears once a selection exists
    // (see build).

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Cap each card to roughly half the available width so two
            // cards fit side-by-side on most form layouts.
            final maxCardWidth = (constraints.maxWidth - 8) / 2;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: modelIds.map((id) {
                final isSelected = _selectedOutputModelIds.contains(id);
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: 220,
                    maxWidth: maxCardWidth,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() {
                        // Multi-select: tap toggles membership. In
                        // edit mode (where the server holds exactly
                        // one row) we treat the selection as a
                        // single-slot set so the form remains
                        // round-trippable with the server's model.
                        if (widget.existing != null) {
                          // Edit mode: keep at most one selected at a
                          // time so the saved alias row matches what
                          // the user picked. Tapping the current
                          // selection deselects it (lets the user
                          // back out without picking a replacement).
                          if (isSelected) {
                            _selectedOutputModelIds.clear();
                          } else {
                            _selectedOutputModelIds
                              ..clear()
                              ..add(id);
                          }
                        } else {
                          if (isSelected) {
                            _selectedOutputModelIds.remove(id);
                          } else {
                            _selectedOutputModelIds.add(id);
                          }
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.accent
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? context.accent
                              : theme.colorScheme.outline.withValues(
                                  alpha: 0.2,
                                ),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Row 1: model icon + model id (matches the
                          // _AliasOptionCard layout in alias_list_view).
                          Row(
                            children: [
                              ModelIcon(modelId: id, size: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  id,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontFamily: 'Consolas',
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : theme.colorScheme.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          // Row 2: provider icon + provider name (matches
                          // _AliasOptionCard row 2 — the API-format icons
                          // previously shown here were redundant with the
                          // model icon on row 1 and replaced by the
                          // downstream's vendor icon for consistency).
                          // The provider icon is softened
                          // so the primary model-id icon on row 1 stays
                          // visually dominant.
                          Row(
                            children: [
                              ModelIcon(
                                modelId: selected!.name,
                                size: 16,
                                opacity: 0.7,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  selected.name,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isSelected
                                        ? Colors.white.withValues(alpha: 0.85)
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.65),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          // Row 3: only shown in create mode, marks a
                          // card as a multi-selectable option.
                          if (widget.existing == null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 14,
                                  color: isSelected
                                      ? Colors.white
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.45,
                                        ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isSelected ? 'Selected' : 'Tap to select',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isSelected
                                        ? Colors.white.withValues(alpha: 0.85)
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.55),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        // Hint that summarizes the current selection. Surfaces "no
        // selection" prominently and reflects multi-select vs. single
        // count so the user can verify what they're about to save.
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _selectedOutputModelIds.isEmpty
                ? 'Select one or more models above'
                : '${_selectedOutputModelIds.length} selected: '
                      '${_selectedOutputModelIds.join(", ")}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _selectedOutputModelIds.isEmpty
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ),
        // In add-to-group mode, surface which models were hidden because
        // the group already routes to them.
        if (existing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Already in group (hidden): ${existing.join(", ")}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ),
        // Hidden FormField so the surrounding Form can still validate
        // this field on save. We only surface a value when the user
        // has actually picked something, so the FormField's hasError
        // path is used to drive the "no selection" message above.
        FormField<String>(
          initialValue: _selectedOutputModelIds.isEmpty
              ? ''
              : _selectedOutputModelIds.first,
          validator: (v) {
            if (_selectedOutputModelIds.isEmpty) {
              return 'Output model ID is required';
            }
            return null;
          },
          builder: (state) => state.hasError
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    state.errorText!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Free-form text field used as a fallback when the selected downstream
/// has no `output_model_ids` configured. Kept as a stateful widget so
/// the underlying TextEditingController is owned here (not in the parent
/// State, which would otherwise keep dead controllers around).
class _OutputModelTextField extends StatefulWidget {
  final String initialValue;
  final bool enabled;
  final ValueChanged<String> onChanged;

  const _OutputModelTextField({
    required this.initialValue,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<_OutputModelTextField> createState() => _OutputModelTextFieldState();
}

class _OutputModelTextFieldState extends State<_OutputModelTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.model_training_outlined),
        border: OutlineInputBorder(),
        hintText: 'e.g. gpt-4o, claude-sonnet-4-20250514',
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) {
          return 'Output model ID is required';
        }
        return null;
      },
    );
  }
}

/// Small info tile for displaying read-only details.
class _InfoTile extends StatelessWidget {
  final String label;
  final String value;

  const _InfoTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

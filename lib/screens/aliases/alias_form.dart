import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../models/downstream.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/section_header.dart';

/// Phase 3 — Alias Create/Edit screen.
///
/// Form for creating or editing an alias mapping from input model to downstream
/// output model. Supports downstream selection, output model ID, and regex toggle.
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
  String? _selectedOutputModelId;
  bool _isRegex = false;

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

  @override
  void initState() {
    super.initState();
    // Ensure downstreams are loaded for the dropdown
    Future.microtask(() => ref.read(downstreamsProvider.notifier).refresh());
    if (widget.existing != null) {
      final a = widget.existing!;
      _inputModelController.text = a.inputModelId;
      _selectedDownstreamId = a.downstreamId;
      _selectedOutputModelId = a.outputModelId;
      _isRegex = a.isRegex;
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
    final theme = Theme.of(context);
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
          if (!_isLoading)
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
                          _selectedOutputModelId = null;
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
                  const SizedBox(height: 24),

                  // Regex toggle
                  SectionHeader(
                    title: 'Regex Matching',
                    subtitle: 'Use regular expression pattern matching',
                    tooltip:
                        "Treat Input Model ID as a regex to match "
                        "multiple model names (e.g., claude-opus.* "
                        "matches both claude-opus-4-7 and "
                        "claude-opus-4-8).",
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: theme.colorScheme.outline),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _isRegex,
                          onChanged: (v) {
                            setState(() => _isRegex = v ?? false);
                          },
                        ),
                        const Text('Use regex matching'),
                        const SizedBox(width: 8),
                        Tooltip(
                          message:
                              'Regex patterns use RE2 syntax. '
                              'Invalid patterns will be rejected by the server.',
                          child: const Icon(
                            Icons.info_outline,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Show downstream name when editing
                  if (!isNew && widget.existing?.downstreamName != null) ...[
                    const SizedBox(height: 24),
                    _InfoTile(
                      label: 'Downstream Name',
                      value: widget.existing!.downstreamName!,
                    ),
                  ],

                  // Action buttons
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => context.pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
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

    // Resolve the effective output model ID. If the user changed the
    // downstream to one with models and the parent state hasn't been
    // synced yet (post-frame callback is pending), we still want to
    // send a valid value rather than an empty string.
    String? outputModelId = _selectedOutputModelId;
    if (outputModelId == null || outputModelId.isEmpty) {
      final matches = ref
          .read(downstreamsProvider)
          .maybeWhen(
            data: (list) =>
                list.where((d) => d.id == _selectedDownstreamId).toList(),
            orElse: () => const [],
          );
      if (matches.isNotEmpty && matches.first.outputModelIds.isNotEmpty) {
        outputModelId = matches.first.outputModelIds.first;
      }
    }

    final alias = Alias(
      id: widget.existing?.id ?? '',
      inputModelId: _inputModelIsLocked
          ? (_effectiveInputModelId ?? '')
          : _inputModelController.text.trim(),
      downstreamId: _selectedDownstreamId!,
      downstreamName: widget.existing?.downstreamName,
      outputModelId: outputModelId ?? '',
      isActive: widget.existing?.isActive ?? false,
      isRegex: _isRegex,
      groupOrder: widget.existing?.groupOrder ?? 0,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    try {
      if (widget.existing == null) {
        await ref.read(aliasesProvider.notifier).create(alias);
      } else {
        await ref.read(aliasesProvider.notifier).update(alias);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? (widget.prefilledInputModelId?.isNotEmpty ?? false)
                        ? 'Alias added to group "${alias.inputModelId}"'
                        : 'Alias created for "${alias.inputModelId}"'
                  : 'Alias updated for "${alias.inputModelId}"',
            ),
            backgroundColor: context.accent,
          ),
        );
        context.pop(true);
      }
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

  /// Build the Output Model ID widget. Prefers a dropdown of the
  /// downstream's known output_model_ids; falls back to a free-form
  /// text field if the downstream has no models registered yet (or no
  /// downstream is selected).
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

    final List<String> modelIds = selected?.outputModelIds ?? const [];
    final hasOptions = selected != null && modelIds.isNotEmpty;

    if (!hasOptions) {
      return _OutputModelTextField(
        initialValue: _selectedOutputModelId ?? '',
        enabled: selectedDownstreamId != null,
        onChanged: (v) => _selectedOutputModelId = v,
      );
    }

    // If the current selection is not in the new downstream's list
    // (e.g. the user switched downstreams), default to the first option
    // visually and sync the parent state in a post-frame callback so we
    // don't mutate state during build.
    String value;
    if (modelIds.contains(_selectedOutputModelId)) {
      value = _selectedOutputModelId!;
    } else {
      value = modelIds.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_selectedOutputModelId != value) {
          setState(() => _selectedOutputModelId = value);
        }
      });
    }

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
                final isSelected = id == value;
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: 220,
                    maxWidth: maxCardWidth,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() => _selectedOutputModelId = id);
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
                      child: Row(
                        children: [
                          ModelIcon(modelId: id, size: 22),
                          const SizedBox(width: 8),
                          if (selected!.apiFormats.isNotEmpty) ...[
                            // Tinted icon background stays legible on both
                            // the active (accent-filled) and inactive
                            // (neutral) cards.
                            ApiFormatIcons(
                              formats: selected.apiFormats,
                              size: 22,
                              spacing: 0,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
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
                                const SizedBox(height: 2),
                                Text(
                                  selected.name,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isSelected
                                        ? Colors.white.withValues(alpha: 0.95)
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.6),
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
                );
              }).toList(),
            );
          },
        ),
        // Hidden FormField mirrors _selectedOutputModelId so the
        // surrounding Form can still validate this field on save.
        FormField<String>(
          initialValue: value,
          validator: (v) {
            if (v == null || v.isEmpty) {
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

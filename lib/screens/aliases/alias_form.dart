import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../widgets/empty_state.dart';

/// Phase 3 — Alias Create/Edit screen.
///
/// Form for creating or editing an alias mapping from input model to downstream
/// output model. Supports downstream selection, output model ID, and regex toggle.
class AliasFormScreen extends ConsumerStatefulWidget {
  /// The alias to edit, or null for a new alias.
  final Alias? existing;

  const AliasFormScreen({super.key, this.existing});

  @override
  ConsumerState<AliasFormScreen> createState() => _AliasFormScreenState();
}

class _AliasFormScreenState extends ConsumerState<AliasFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _outputModelController = TextEditingController();
  final _inputModelController = TextEditingController();

  bool _isLoading = false;
  String? _selectedDownstreamId;
  bool _isRegex = false;

  @override
  void initState() {
    super.initState();
    // Ensure downstreams are loaded for the dropdown
    Future.microtask(() => ref.read(downstreamsProvider.notifier).refresh());
    if (widget.existing != null) {
      final a = widget.existing!;
      _inputModelController.text = a.inputModelId;
      _selectedDownstreamId = a.downstreamId;
      _outputModelController.text = a.outputModelId;
      _isRegex = a.isRegex;
    }
  }

  @override
  void dispose() {
    _outputModelController.dispose();
    _inputModelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNew = widget.existing == null;
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'New Alias' : 'Edit Alias'),
        actions: [
          if (!_isLoading)
            TextButton(
              onPressed: _save,
              style: TextButton.styleFrom(foregroundColor: tresorAccent),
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
                  // Input Model ID (read-only when editing)
                  if (!isNew) ...[
                    _SectionHeader(
                      title: 'Input Model',
                      subtitle: 'Cannot be changed after creation',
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
                  ],

                  // Downstream dropdown
                  _SectionHeader(title: 'Downstream'),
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
                            color: isCurrent ? tresorAccent : null,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedDownstreamId = v;
                          // Reset output model when downstream changes
                          _outputModelController.clear();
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

                  // Output Model ID
                  _SectionHeader(
                    title: 'Output Model ID',
                    subtitle: 'The model ID used when calling this downstream',
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _outputModelController,
                    enabled: _selectedDownstreamId != null,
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
                  ),
                  const SizedBox(height: 24),

                  // Regex toggle
                  _SectionHeader(
                    title: 'Regex Matching',
                    subtitle: 'Use regular expression pattern matching',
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
                            backgroundColor: tresorAccent,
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
                              : Text(isNew ? 'Create' : 'Save'),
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

    final alias = Alias(
      id: widget.existing?.id ?? '',
      inputModelId: widget.existing?.inputModelId ?? '',
      downstreamId: _selectedDownstreamId!,
      downstreamName: widget.existing?.downstreamName,
      outputModelId: _outputModelController.text.trim(),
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
                  ? 'Alias created for "${alias.inputModelId}"'
                  : 'Alias updated for "${alias.inputModelId}"',
            ),
            backgroundColor: tresorAccent,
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
}

/// Section header with title and optional subtitle.
class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: tresorAccent,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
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

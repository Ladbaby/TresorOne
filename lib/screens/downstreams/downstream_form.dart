import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../../models/downstream.dart';
import '../../providers/downstream_provider.dart';

/// Phase 2 — Downstream Create/Edit screen.
///
/// Form for creating or editing a downstream LLM provider configuration.
/// Supports ID generation, URL validation, API format selection, and model ID
/// management via chips.
class DownstreamFormScreen extends ConsumerStatefulWidget {
  /// The downstream to edit, or null for a new downstream.
  final Downstream? existing;

  const DownstreamFormScreen({super.key, this.existing});

  @override
  ConsumerState<DownstreamFormScreen> createState() =>
      _DownstreamFormScreenState();
}

class _DownstreamFormScreenState extends ConsumerState<DownstreamFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _idController = TextEditingController();
  final _nameController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  bool _isLoading = false;
  bool _isApiKeyVisible = false;

  /// Selected API formats
  final Set<String> _selectedFormats = {};

  /// Output model IDs
  final List<String> _modelIds = [];

  // Known API format options
  static const _formatOptions = ['openai', 'anthropic', 'openai_responses'];

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final ds = widget.existing!;
      _idController.text = ds.id;
      _nameController.text = ds.name;
      _baseUrlController.text = ds.baseUrl;
      _apiKeyController.text = ds.apiKey ?? '';
      _selectedFormats.addAll(ds.apiFormats);
      _modelIds.addAll(ds.outputModelIds);
    } else {
      _idController.text = const Uuid().v4();
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNew = widget.existing == null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'New Downstream' : 'Edit Downstream'),
        actions: [
          if (!_isLoading)
            TextButton(
              onPressed: _save,
              style: TextButton.styleFrom(foregroundColor: tresorAccent),
              child: const Text('Save'),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ID field
              TextFormField(
                controller: _idController,
                decoration: const InputDecoration(
                  labelText: 'ID',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.fingerprint),
                  helperText: 'Auto-generated UUID; editable',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'ID is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Name
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.label_outline),
                  hintText: 'e.g. OpenAI, Anthropic, Local LLM',
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Name is required';
                  }
                  if (v.trim().length < 2) {
                    return 'Name must be at least 2 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Base URL
              TextFormField(
                controller: _baseUrlController,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.language_outlined),
                  hintText: 'https://api.openai.com',
                ),
                keyboardType: TextInputType.url,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Base URL is required';
                  }
                  if (Uri.tryParse(v.trim())?.hasScheme != true) {
                    return 'Must be a valid URL (include http:// or https://)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // API Key
              TextFormField(
                controller: _apiKeyController,
                obscureText: !_isApiKeyVisible,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key_outlined),
                  hintText: 'Optional',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _isApiKeyVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _isApiKeyVisible = !_isApiKeyVisible),
                    tooltip: _isApiKeyVisible ? 'Hide key' : 'Show key',
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // API Formats — multi-select chips
              _SectionHeader(
                title: 'API Formats',
                subtitle: 'Select one or more compatible API formats',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _formatOptions.map((format) {
                  final isSelected = _selectedFormats.contains(format);
                  return FilterChip(
                    label: Text(format),
                    labelStyle: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                    selected: isSelected,
                    selectedColor: tresorAccent,
                    backgroundColor: theme.colorScheme.surface,
                    side: BorderSide(
                      color: isSelected
                          ? tresorAccent
                          : theme.colorScheme.outline,
                    ),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedFormats.add(format);
                        } else {
                          _selectedFormats.remove(format);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // Output Model IDs — chips with add/remove
              _SectionHeader(
                title: 'Output Model IDs',
                subtitle: 'Models exposed by this downstream',
              ),
              const SizedBox(height: 8),

              // Existing model chips
              if (_modelIds.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _modelIds.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final modelId = entry.value;
                    return Chip(
                      label: Text(modelId),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () {
                        setState(() => _modelIds.removeAt(idx));
                      },
                    );
                  }).toList(),
                ),

              // Add new model ID
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _modelIdController,
                      decoration: const InputDecoration(
                        labelText: 'Add model ID',
                        border: OutlineInputBorder(),
                        hintText: 'e.g. gpt-4, claude-3-opus',
                      ),
                      onFieldSubmitted: (_) => _addModelId(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _addModelId,
                    child: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // Action buttons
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
      ),
    );
  }

  void _addModelId() {
    final id = _modelIdController.text.trim();
    if (id.isEmpty) return;
    if (_modelIds.contains(id)) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Model ID already added')));
      }
      return;
    }

    setState(() {
      _modelIds.add(id);
    });
    _modelIdController.clear();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final downstream = Downstream(
      id: _idController.text.trim(),
      name: _nameController.text.trim(),
      baseUrl: _baseUrlController.text.trim(),
      apiKey: _apiKeyController.text.trim().isEmpty
          ? null
          : _apiKeyController.text.trim(),
      apiFormats: _selectedFormats.toList(),
      outputModelIds: List.unmodifiable(_modelIds),
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    try {
      if (widget.existing == null) {
        await ref.read(downstreamsProvider.notifier).create(downstream);
      } else {
        await ref.read(downstreamsProvider.notifier).update(downstream);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? '"${downstream.name}" created'
                  : '"${downstream.name}" updated',
            ),
            backgroundColor: tresorAccent,
          ),
        );
        context.pop();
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
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';

import '../../widgets/api_format_icons.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/section_header.dart';
import '../../models/downstream.dart';
import '../../providers/api_client_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../services/downstream_service.dart';

/// Phase 2 — Downstream Create/Edit screen.
///
/// Form for creating or editing a downstream LLM provider configuration.
/// Supports URL validation, API format selection, and model ID management
/// via chips. The downstream ID is auto-generated and never shown to the
/// user. A "Fetch from provider" button discovers available model IDs by
/// calling the provider's /models endpoint via the Tresor daemon.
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
  final _nameController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();

  /// The auto-generated ID. Never shown in the UI.
  String _id = const Uuid().v4();

  /// True while the API key in the controller is the server-masked
  /// placeholder ("***") rather than something the user typed. We must
  /// not send "***" back to the server on update.
  bool _apiKeyIsMasked = false;

  bool _isLoading = false;
  bool _isFetchingModels = false;
  bool _isApiKeyVisible = false;

  /// Selected API formats
  final Set<String> _selectedFormats = {};

  /// Output model IDs
  final List<String> _modelIds = [];

  // Known API format options — display label paired with the wire id.
  static const _formatOptions = <_FormatOption>[
    _FormatOption('openai', 'OpenAI'),
    _FormatOption('anthropic', 'Anthropic'),
    _FormatOption('openai_responses', 'OpenAI Responses'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final ds = widget.existing!;
      _id = ds.id;
      _nameController.text = ds.name;
      _baseUrlController.text = ds.baseUrl;
      final loadedKey = ds.apiKey ?? '';
      // The server masks existing keys with the sentinel — treat that as
      // a placeholder so we don't echo it back on save.
      if (loadedKey == Constants.maskedApiKey) {
        _apiKeyController.text = '';
        _apiKeyIsMasked = true;
      } else {
        _apiKeyController.text = loadedKey;
        _apiKeyIsMasked = false;
      }
      _selectedFormats.addAll(ds.apiFormats);
      _modelIds.addAll(ds.outputModelIds);
    } else {
      _id = const Uuid().v4();
    }
  }

  @override
  void dispose() {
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
              style: TextButton.styleFrom(foregroundColor: context.accent),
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
                decoration: InputDecoration(
                  labelText: 'Base URL',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.language_outlined),
                  hintText: 'https://api.openai.com',
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: HelpIcon(
                      message:
                          "Endpoint of the provider's API. Must include "
                          'the path',
                    ),
                  ),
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
                onChanged: (_) {
                  if (_apiKeyIsMasked) {
                    _apiKeyIsMasked = false;
                  }
                },
                decoration: InputDecoration(
                  labelText: 'API Key',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key_outlined),
                  hintText: isNew
                      ? 'Optional'
                      : (_apiKeyIsMasked
                            ? 'Enter a new key to replace the existing one'
                            : 'Optional'),
                  helperText: !isNew && _apiKeyIsMasked
                      ? 'The current key is hidden by the server. Leave blank to keep it.'
                      : null,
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
              SectionHeader(
                title: 'API Formats',
                subtitle: 'Select one or more compatible API formats',
                tooltip:
                    "Which protocols this provider accepts. (e.g., "
                    "Claude Code uses 'Anthropic', Codex uses 'OpenAI "
                    "Responses', and llama.cpp accepts both 'OpenAI' and "
                    "'Anthropic'.)",
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _formatOptions.map((option) {
                  final format = option.id;
                  final isSelected = _selectedFormats.contains(format);
                  return FilterChip(
                    showCheckmark: false,
                    avatar: ApiFormatIcons(
                      formats: [format],
                      size: 18,
                      spacing: 0,
                    ),
                    label: Text(option.label),
                    labelStyle: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(
                          color: isSelected
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                    selected: isSelected,
                    selectedColor: context.accent,
                    backgroundColor: theme.colorScheme.surface,
                    side: BorderSide(
                      color: isSelected
                          ? context.accent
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

              // Output Model IDs — chips with add/remove + fetch button
              SectionHeader(
                title: 'Output Model IDs',
                subtitle: 'Models exposed by this downstream',
                tooltip:
                    "Models client apps can access from this provider. "
                    "Add IDs manually or use 'Fetch from Provider' "
                    "button (appears after filling out provider's "
                    "information in above fields).",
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
              const SizedBox(height: 12),
              // Fetch models from the provider's /models endpoint.
              // The button probes the upstream once and merges the result
              // into the chips above. Disabled while no API key is set.
              OutlinedButton.icon(
                onPressed: _isFetchingModels ? null : _fetchFromProvider,
                icon: _isFetchingModels
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text(
                  _isFetchingModels
                      ? 'Fetching models…'
                      : 'Fetch from provider',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.accent,
                  side: BorderSide(
                    color: context.accent.withValues(alpha: 0.5),
                  ),
                ),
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

  /// Probe the upstream provider for available model IDs and merge them
  /// into the chips. For saved downstreams we call the server endpoint
  /// that probes the provider using the stored credentials; for new
  /// downstreams we pass the in-form credentials instead.
  Future<void> _fetchFromProvider() async {
    final baseUrl = _baseUrlController.text.trim();
    if (baseUrl.isEmpty || Uri.tryParse(baseUrl)?.hasScheme != true) {
      _showError('Enter a valid Base URL first');
      return;
    }
    final isNew = widget.existing == null;
    final apiKey = _apiKeyController.text.trim();

    // For new downstreams we must send credentials in the request body,
    // so an API key is required. For saved downstreams the server holds
    // the key and we use the dedicated endpoint, so the form key is
    // irrelevant here.
    if (isNew && apiKey.isEmpty) {
      _showError('Enter an API key first');
      return;
    }

    setState(() => _isFetchingModels = true);
    try {
      final client = ref.read(apiClientProvider);
      final service = DownstreamService(client);
      final List<String> discovered;
      if (isNew) {
        discovered = await service.fetchModelsForNew(
          baseUrl: baseUrl,
          apiKey: apiKey,
        );
      } else {
        final updated = await service.fetchModels(widget.existing!.id);
        // The server masks the key with the sentinel on response; we
        // mirror that into local state so a follow-up save doesn't
        // echo the placeholder back.
        _apiKeyIsMasked = (updated.apiKey == Constants.maskedApiKey);
        discovered = updated.outputModelIds
            .where((id) => !_modelIds.contains(id))
            .toList();
      }

      if (discovered.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('No new models found')));
        }
      } else {
        setState(() => _modelIds.addAll(discovered));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Added ${discovered.length} model(s)'),
              backgroundColor: context.accent,
            ),
          );
        }
      }
    } catch (e) {
      _showError('Fetch failed: $e');
    } finally {
      if (mounted) setState(() => _isFetchingModels = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final isNew = widget.existing == null;
    final apiKeyText = _apiKeyController.text.trim();

    // If the user didn't change the masked key, don't send it back —
    // the server would otherwise overwrite the real key with "***".
    final apiKey = (apiKeyText.isEmpty && _apiKeyIsMasked) ? null : apiKeyText;

    final downstream = Downstream(
      id: _id,
      name: _nameController.text.trim(),
      baseUrl: _baseUrlController.text.trim(),
      apiKey: (apiKey == null || apiKey.isEmpty) ? null : apiKey,
      apiFormats: _selectedFormats.toList(),
      outputModelIds: List.unmodifiable(_modelIds),
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    try {
      if (isNew) {
        await ref.read(downstreamsProvider.notifier).create(downstream);
      } else {
        await ref.read(downstreamsProvider.notifier).update(downstream);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isNew
                  ? '"${downstream.name}" created'
                  : '"${downstream.name}" updated',
            ),
            backgroundColor: context.accent,
          ),
        );
        context.pop();
      }
    } catch (e) {
      _showError('Save failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

/// Pairs a wire-format id with its display label for [_formatOptions].
class _FormatOption {
  final String id;
  final String label;
  const _FormatOption(this.id, this.label);
}

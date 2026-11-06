import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';

import '../../widgets/api_format_icons.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/section_header.dart';
import '../../models/downstream.dart';
import '../../providers/api_client_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../services/downstream_service.dart';
import '../../utils/haptic_feedback.dart';

/// Phase 2 — Downstream Create/Edit screen with tabbed sections.
///
/// Form is split into three tabs mirroring the upstream Cherry Studio
/// downstream editor:
///   - **General**: name, base URL, API key
///   - **Models**: output_model_ids + fetch from provider
///   - **API**: which API formats are enabled
///
/// Tab state lives in this widget so deep-links to a specific tab
/// aren't required; the default tab is always General when creating,
/// and the last-edited tab when modifying.
///
/// The downstream ID is auto-generated and never shown to the user.
/// A "Fetch from provider" button discovers available model IDs by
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

  // Setup intent only: OAuth recipes are configured on a saved downstream.
  // Never send an incomplete auth block to the raw API-key discovery route.
  bool _setupOAuthAfterSave = false;

  /// Whether the manual "Add model ID" row is visible. The row is
  /// hidden by default to keep the Models tab compact; users reveal it
  /// by tapping the "Add Model" button next to "Fetch Models".
  bool _showManualModelEntry = false;

  /// Tabs for the form. Drives which section of the form is visible.
  /// Persisted in widget state for the lifetime of the screen only —
  /// the user picks where to start editing and that choice follows
  /// them through Save / Cancel.
  _FormTab _activeTab = _FormTab.general;

  /// Selected API formats
  final Set<String> _selectedFormats = {};

  /// Output model IDs
  final List<String> _modelIds = [];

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Provider chip header so users always see which
            // downstream they're editing.
            if (!isNew)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: Row(
                  children: [
                    // The name is a field being edited, so inferring an icon from
                    // it would make the header glyph change mid-keystroke and drop
                    // the icon the provider recipe declared.
                    ModelIcon.forDeclared(
                      icon: widget.existing!.icon,
                      fallbackName: _nameController.text,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _nameController.text.isEmpty
                            ? '(unnamed)'
                            : _nameController.text,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            // Tab bar — mirrors Cherry Studio's downstream editor
            // (General / Models / API).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: SegmentedButton<_FormTab>(
                segments: const [
                  ButtonSegment(
                    value: _FormTab.general,
                    icon: Icon(Icons.tune, size: 16),
                    label: Text('General'),
                  ),
                  ButtonSegment(
                    value: _FormTab.models,
                    icon: Icon(Icons.model_training_outlined, size: 16),
                    label: Text('Models'),
                  ),
                  ButtonSegment(
                    value: _FormTab.api,
                    icon: Icon(Icons.api, size: 16),
                    label: Text('API'),
                  ),
                ],
                selected: {_activeTab},
                onSelectionChanged: (sel) {
                  setState(() => _activeTab = sel.first);
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: switch (_activeTab) {
                  _FormTab.general => _buildGeneralTab(isNew, theme),
                  _FormTab.models => _buildModelsTab(theme),
                  _FormTab.api => _buildApiTab(theme),
                },
              ),
            ),
            // Action buttons live outside the scrollable form body
            // so they're always reachable.
            _buildActionRow(isNew),
          ],
        ),
      ),
    );
  }

  // ---- General tab -----------------------------------------------------

  Widget _buildGeneralTab(bool isNew, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                    "Endpoint of the provider's API. Don't need to include '/v1' or '/v1beta' at tail.",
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
        if (isNew) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Set up OAuth after saving'),
            subtitle: const Text(
              'Save this provider, configure its OAuth recipe in the detail view, then log in before fetching models. No incomplete OAuth recipe is saved here.',
            ),
            value: _setupOAuthAfterSave,
            onChanged: _isLoading || _isFetchingModels
                ? null
                : (value) => setState(() => _setupOAuthAfterSave = value),
          ),
        ],
        if (_setupOAuthAfterSave)
          const Text(
            'Model discovery is deferred until this provider is saved and its OAuth login is connected.',
          )
        else if (widget.existing?.auth?.isOAuth == true)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.verified_user_outlined),
            title: Text('OAuth authentication'),
            subtitle: Text(
              'Credentials are managed by Tresor. Model discovery uses the '
              'saved provider login, not a static API key. If login is required, '
              'connect this provider in the daemon before fetching models.',
            ),
          )
        else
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
      ],
    );
  }

  // ---- Models tab ------------------------------------------------------

  Widget _buildModelsTab(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Output Model IDs',
          subtitle: 'Models exposed by this downstream',
          tooltip:
              "Models client apps can access from this provider. Add IDs "
              "manually via 'Add Model' or pull the supported list via "
              "'Fetch Models'.",
        ),
        const SizedBox(height: 8),
        if (_modelIds.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _modelIds.asMap().entries.map((entry) {
              final idx = entry.key;
              final modelId = entry.value;
              return Chip(
                avatar: ModelIcon(modelId: modelId, size: 16),
                label: Text(modelId),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () {
                  setState(() => _modelIds.removeAt(idx));
                },
              );
            }).toList(),
          ),
        const SizedBox(height: 12),
        // "Add Model" reveals the manual ID entry row below; "Fetch
        // Models" pulls the ID list from the upstream provider. Both
        // sit on the same row so the Models tab stays compact.
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isFetchingModels
                    ? null
                    : () => setState(
                        () => _showManualModelEntry = !_showManualModelEntry,
                      ),
                icon: Icon(
                  _showManualModelEntry
                      ? Icons.close
                      : Icons.add_circle_outline,
                  size: 18,
                ),
                label: Text(
                  _showManualModelEntry ? 'Hide Add Model' : 'Add Model',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.accent,
                  side: BorderSide(
                    color: context.accent.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isFetchingModels || _setupOAuthAfterSave
                    ? null
                    : _fetchFromProvider,
                icon: _isFetchingModels
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text(
                  _isFetchingModels ? 'Fetching models…' : 'Fetch Models',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.accent,
                  side: BorderSide(
                    color: context.accent.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_showManualModelEntry) ...[
          const SizedBox(height: 12),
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
              FilledButton(onPressed: _addModelId, child: const Text('Add')),
            ],
          ),
        ],
      ],
    );
  }

  // ---- API tab ---------------------------------------------------------

  Widget _buildApiTab(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'API Formats',
          subtitle: 'Select one or more compatible API formats',
          tooltip:
              "Which protocols this provider accepts (Claude models use 'Anthropic', OpenAI uses 'OpenAI Responses', llama.cpp accepts both 'OpenAI' and 'Anthropic').",
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: apiFormatOptions.map((option) {
            final format = option.id;
            final isSelected = _selectedFormats.contains(format);
            return FilterChip(
              showCheckmark: false,
              avatar: ApiFormatIcons(formats: [format], size: 18, spacing: 0),
              label: Text(option.label),
              labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                // Selected chips use the dark-mode-aware accent
                // surface roles so the chip stays tonally consistent
                // with the user's seed color in dark mode instead of
                // rendering as a bright neon pill against the dark
                // surface.
                color: isSelected
                    ? context.onAccentSurface
                    : theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
              selected: isSelected,
              selectedColor: context.accentSurface,
              backgroundColor: theme.colorScheme.surface,
              side: BorderSide(
                color: isSelected
                    ? context.accentSurface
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
      ],
    );
  }

  // ---- Bottom action row ----------------------------------------------

  Widget _buildActionRow(bool isNew) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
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
              style: FilledButton.styleFrom(backgroundColor: context.accent),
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
    final isNew = widget.existing == null;
    if (_setupOAuthAfterSave) {
      _showError(
        'Save the provider, configure OAuth and connect its login before fetching models.',
      );
      return;
    }
    final baseUrl = _baseUrlController.text.trim();
    // Saved discovery uses the daemon's persisted host/auth, not this draft.
    if (isNew &&
        (baseUrl.isEmpty || Uri.tryParse(baseUrl)?.hasScheme != true)) {
      _showError('Enter a valid Base URL first');
      return;
    }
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
          formats: _selectedFormats.toList(),
        );
      } else {
        // POST /fetch-models returns {"model_ids": [...]} of the IDs
        // the provider offers. We merge any new ones into the local
        // _modelIds list (this is the only place the form commits
        // them — the server doesn't auto-persist, mirroring the Tresor
        // Go reference's behaviour).
        final ids = await ref
            .read(downstreamsProvider.notifier)
            .fetchModels(widget.existing!.id);
        discovered = ids.where((id) => !_modelIds.contains(id)).toList();
      }

      if (!mounted) return;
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
    final apiKeyText = _setupOAuthAfterSave
        ? ''
        : _apiKeyController.text.trim();

    // Blank/masked/unchanged values preserve the stored credential. Explicit
    // clearing lives in the confirmed detail action, not an empty draft field.
    final apiKey =
        apiKeyText.isEmpty ||
            apiKeyText == Constants.maskedApiKey ||
            (!isNew && apiKeyText == widget.existing?.apiKey)
        ? null
        : apiKeyText;

    final downstream = Downstream(
      id: _id,
      name: _nameController.text.trim(),
      baseUrl: _baseUrlController.text.trim(),
      apiKey: (apiKey == null || apiKey.isEmpty) ? null : apiKey,
      apiFormats: _selectedFormats.toList(),
      outputModelIds: List.unmodifiable(_modelIds),
      formatUrls: widget.existing?.formatUrls ?? const {},
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    try {
      if (isNew) {
        await ref.read(downstreamsProvider.notifier).create(downstream);
      } else {
        await ref
            .read(downstreamsProvider.notifier)
            .update(
              downstream,
              apiKeyChange: apiKey,
              baseline: widget.existing,
            );
      }

      if (mounted) {
        feedBack();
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

/// Top-level sections of the downstream form. Drives the SegmentedButton
/// in [DownstreamFormScreenState.build]. General is the default.
enum _FormTab { general, models, api }

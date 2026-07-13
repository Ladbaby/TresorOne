import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../core/theme.dart';
import '../../models/downstream.dart';
import '../../providers/downstream_provider.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/model_icon.dart';

/// Right pane of the master-detail Downstreams screen (and the only
/// screen on phone widths when a provider is selected). Shows summary
/// fields plus collapsible Models list, with edit/delete buttons.
class DownstreamDetail extends ConsumerStatefulWidget {
  /// Id of the downstream to render. We re-fetch via the provider on
  /// each build so create/update operations propagate without taking
  /// the user back to the form.
  final String downstreamId;

  const DownstreamDetail({required this.downstreamId, super.key});

  @override
  ConsumerState<DownstreamDetail> createState() => _DownstreamDetailState();
}

class _DownstreamDetailState extends ConsumerState<DownstreamDetail> {
  bool _isApiKeyRevealed = false;
  bool _isFetchingModels = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return downstreamsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Failed to load downstream: $e'),
        ),
      ),
      data: (list) {
        final ds = list
            .where((d) => d.id == widget.downstreamId)
            .cast<Downstream?>()
            .firstWhere((_) => true, orElse: () => null);
        if (ds == null) {
          return const Center(child: Text('Provider not found'));
        }
        return _buildContent(theme, ds);
      },
    );
  }

  Widget _buildContent(ThemeData theme, Downstream ds) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme, ds),
          const SizedBox(height: 24),
          _SectionLabel(
            label: 'API FORMATS',
            tooltip:
                'Which protocols this provider accepts (Claude Code uses '
                "Anthropic, Codex uses OpenAI Responses, llama.cpp accepts "
                "both OpenAI and Anthropic).",
          ),
          const SizedBox(height: 8),
          _buildFormatChips(ds),
          const SizedBox(height: 20),
          _SectionLabel(
            label: 'API KEY',
            tooltip:
                'Authentication credential for this provider. Leave blank to '
                'keep the existing key.',
          ),
          const SizedBox(height: 8),
          _buildApiKeyRow(ds),
          const SizedBox(height: 20),
          _SectionLabel(
            label: 'API HOST',
            tooltip: "Endpoint of the provider's API. Must include the path.",
          ),
          const SizedBox(height: 8),
          _ReadOnlyField(
            value: ds.baseUrl,
            monospace: true,
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 16),
              tooltip: 'Copy URL',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Copied "${ds.baseUrl}"'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          _buildModelsSection(theme, ds),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, Downstream ds) {
    return Row(
      children: [
        ModelIcon(modelId: ds.name, size: 36),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            ds.name,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, size: 22),
          tooltip: 'Delete',
          color: theme.colorScheme.error,
          onPressed: () => _handleDelete(ds),
        ),
      ],
    );
  }

  Widget _buildFormatChips(Downstream ds) {
    if (ds.apiFormats.isEmpty) {
      return const _ReadOnlyField(value: '(none)');
    }
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: ds.apiFormats.map((f) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: f == ds.apiFormats.first
                ? context.accent.withValues(alpha: 0.15)
                : Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: f == ds.apiFormats.first
                  ? context.accent
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ApiFormatIcons(formats: [f], size: 18, spacing: 0),
              const SizedBox(width: 6),
              Text(
                _formatLabel(f),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildApiKeyRow(Downstream ds) {
    final hasKey = ds.apiKey != null && ds.apiKey!.isNotEmpty;
    final displayValue = !hasKey
        ? '(not set)'
        : _isApiKeyRevealed
        ? ds.apiKey!
        : '••••••••••••••••••••••••  (saved — type to replace)';
    return _ReadOnlyField(
      value: displayValue,
      monospace: true,
      trailing: hasKey
          ? IconButton(
              icon: Icon(
                _isApiKeyRevealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
              ),
              onPressed: () =>
                  setState(() => _isApiKeyRevealed = !_isApiKeyRevealed),
              tooltip: _isApiKeyRevealed ? 'Hide key' : 'Show key',
            )
          : null,
    );
  }

  Widget _buildModelsSection(ThemeData theme, Downstream ds) {
    final models = ds.outputModelIds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'MODELS (${models.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: 8),
            HelpIcon(
              message:
                  'Model IDs client apps can access through this provider. '
                  "Edit on the Add Provider form.",
            ),
            const Spacer(),
            OutlinedButton.icon(
              icon: _isFetchingModels
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_download_outlined, size: 14),
              label: Text(
                _isFetchingModels ? 'Fetching…' : 'Fetch Models',
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                side: BorderSide(color: context.accent.withValues(alpha: 0.5)),
                minimumSize: Size.zero,
              ),
              onPressed: _isFetchingModels ? null : () => _fetchModels(ds),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (models.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'No models configured. Click "Add Model" to add one.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: models.map((m) => _ModelChip(modelId: m)).toList(),
          ),
      ],
    );
  }

  Future<void> _fetchModels(Downstream ds) async {
    setState(() => _isFetchingModels = true);
    try {
      await ref.read(downstreamsProvider.notifier).fetchModels(ds.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Model list updated'),
          backgroundColor: context.accent,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: 'Fetch failed: $e',
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isFetchingModels = false);
    }
  }

  Future<void> _handleDelete(Downstream ds) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Downstream',
      message:
          'Are you sure you want to delete "${ds.name}"? This action cannot be undone.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await ref.read(downstreamsProvider.notifier).delete(ds.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"${ds.name}" deleted')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        ErrorSnackbar(
          message: 'Failed to delete: $e',
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  /// Format id -> human label used by the API formats chip row.
  String _formatLabel(String id) {
    switch (id) {
      case 'openai':
        return 'OpenAI';
      case 'openai_responses':
        return 'OpenAI Responses';
      case 'anthropic':
        return 'Anthropic';
      case 'gemini':
        return 'Google Gemini';
      default:
        return id;
    }
  }
}

/// Small chip wrapper used in the models grid. The Slidable action lets
/// users delete the model directly without opening the form.
class _ModelChip extends ConsumerWidget {
  final String modelId;
  const _ModelChip({required this.modelId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Slidable(
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.25,
        children: [
          SlidableAction(
            onPressed: (_) async {
              final confirmed = await showConfirmDialog(
                context: context,
                title: 'Remove model',
                message:
                    'Remove "$modelId" from this downstream on the server?',
                confirmText: 'Remove',
                destructive: true,
              );
              if (!confirmed) return;
              // The form-handler encodes the flow; mirror its model
              // deletion here. We call the underlying service via the
              // provider so the change persists.
              try {
                final id = ref.read(downstreamIdOfModelProvider(modelId)) ?? '';
                if (id.isEmpty) return;
                await ref
                    .read(downstreamsProvider.notifier)
                    .removeModelId(id, modelId);
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Removed $modelId')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed: $e'),
                      backgroundColor: theme.colorScheme.error,
                    ),
                  );
                }
              }
            },
            backgroundColor: theme.colorScheme.error,
            foregroundColor: Colors.white,
            icon: Icons.close,
            label: 'Remove',
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ModelIcon(modelId: modelId, size: 18),
            const SizedBox(width: 8),
            Text(
              modelId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'Consolas',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Read-only field used to render API host / API key / format info.
class _ReadOnlyField extends StatelessWidget {
  final String value;
  final bool monospace;
  final Widget? trailing;
  const _ReadOnlyField({
    required this.value,
    this.monospace = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monospace ? 'Consolas' : null,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Section label with optional tooltip — matches the screenshot's
/// all-caps labels (e.g. "API FORMATS").
class _SectionLabel extends StatelessWidget {
  final String label;
  final String? tooltip;
  const _SectionLabel({required this.label, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        if (tooltip != null) ...[
          const SizedBox(width: 4),
          HelpIcon(message: tooltip!),
        ],
      ],
    );
  }
}

/// Helper for [DownstreamDetail] — looks up the id of the downstream
/// that owns [modelId] by scanning the cached list. Returns null when
/// the model isn't currently known.
final downstreamIdOfModelProvider = Provider.family<String?, String>((
  ref,
  modelId,
) {
  final list = ref.watch(downstreamsProvider).valueOrNull ?? const [];
  for (final d in list) {
    if (d.outputModelIds.contains(modelId)) return d.id;
  }
  return null;
});

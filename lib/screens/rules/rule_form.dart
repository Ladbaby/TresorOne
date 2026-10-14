import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/alias.dart';
import '../../models/downstream.dart';
import '../../models/plugin.dart';
import '../../models/rule.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/plugin_package_provider.dart';
import '../../providers/rule_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/api_format_icons.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/section_header.dart';

int _comparePatternModels(String a, String b) {
  final compared = a.toLowerCase().compareTo(b.toLowerCase());
  return compared == 0 ? a.compareTo(b) : compared;
}

/// Display-only availability marker; rule payloads continue to use IDs.
String ruleDownstreamLabel(Downstream downstream) =>
    '${downstream.name}${downstream.isEnabled ? '' : ' (disabled)'}';

// Native conversion is handled by the daemon, not user pipeline steps.
const _internalConverterIds = {
  'openai2anthropic',
  'anthropic2openai',
  'responses2openai',
  'responses2anthropic',
  'openai2responses',
  'anthropic2responses',
  'openai2gemini',
  'anthropic2gemini',
  'gemini2openai',
  'gemini2anthropic',
  'gemini2responses',
};

/// Phase 4 — Rule Create/Edit screen.
///
/// Form for creating or editing a routing/transformation rule. Supports all
/// rule fields including an ordered, ID-only plugin pipeline.
class RuleFormScreen extends ConsumerStatefulWidget {
  /// The rule to edit, or null for a new rule.
  final Rule? existing;

  const RuleFormScreen({super.key, this.existing});

  @override
  ConsumerState<RuleFormScreen> createState() => _RuleFormScreenState();
}

/// Combined async value for plugins + downstreams.
final _ruleFormDataProvider = Provider<AsyncValue<Map<String, dynamic>>>((ref) {
  final plugins = ref.watch(pluginsProvider);
  final downstreams = ref.watch(downstreamsProvider);

  return plugins.when(
    data: (p) {
      return downstreams.when(
        data: (d) => AsyncValue.data({'plugins': p, 'downstreams': d}),
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      );
    },
    loading: () => const AsyncValue.loading(),
    error: (e, st) => AsyncValue.error(e, st),
  );
});

class _RuleFormScreenState extends ConsumerState<RuleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _pathController = TextEditingController();

  bool _isLoading = false;

  /// Multi-select state
  final _selectedFormats = <String>{};
  final _selectedDownstreamFormats = <String>{};
  final _selectedDownstreams = <String>{};
  final _selectedPatternModels = <String>{};
  Map<String, String>? _downstreamIdToName;

  /// Pipeline steps
  late final List<PipelineStep> _steps;
  late final String _initialPipeline;
  bool _legacyOptions = false;
  bool _invalidPipeline = false;

  // API format options — display label paired with wire id (matches Downstream form)
  static const _formatOptions = <_FormatOption>[
    _FormatOption('openai', 'OpenAI'),
    _FormatOption('openai_responses', 'OpenAI Responses'),
    _FormatOption('anthropic', 'Anthropic'),
    _FormatOption('gemini', 'Google Gemini'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final r = widget.existing!;
      _nameController.text = r.name;
      _pathController.text = r.patternPath;
      _selectedPatternModels.addAll(r.patternModels);
      _selectedFormats.addAll(r.matchFormat);
      _selectedDownstreamFormats.addAll(r.matchDownstreamFormat);
      _selectedDownstreams.addAll(r.matchDownstreams);
      try {
        final raw = jsonDecode(r.pipelineConfig) as List;
        _legacyOptions = raw.any((entry) {
          final map = entry as Map<String, dynamic>;
          final config = map['config'];
          return (config != null && !(config is Map && config.isEmpty)) ||
              (map['failure_policy'] != null &&
                  map['failure_policy'] != 'fail_closed');
        });
        _steps = [
          for (final entry in raw.asMap().entries)
            if (!r.ignoredPipelineSteps.contains(entry.key))
              PipelineStep(
                pluginId: (entry.value as Map)['plugin_id'] as String?,
              ),
        ];
      } catch (_) {
        _invalidPipeline = true;
        _steps = [];
      }
    } else {
      _pathController.text = '*';
      _steps = [];
    }
    _initialPipeline = _serializePipelineConfig(_steps);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    final formDataAsync = ref.watch(_ruleFormDataProvider);
    // Suggestions are optional: alias loading/failure must not block editing.
    final aliasGroups = ref.watch(aliasesProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'New Rule' : 'Edit Rule')),
      body: formDataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => EmptyState(
          title: 'Error loading data',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (data) {
          final plugins = (data['plugins'] as List<Plugin>)
              .where((p) => !_internalConverterIds.contains(p.id))
              .toList();
          final downstreams = data['downstreams'] as List<Downstream>;
          final enabledIds = {
            for (final d in downstreams)
              if (d.isEnabled) d.id,
          };
          final disabledIds = {
            for (final d in downstreams)
              if (!d.isEnabled) d.id,
          };
          final downstreamNames = {
            ...enabledIds,
            ..._selectedDownstreams.where((id) => !disabledIds.contains(id)),
          }.toList();
          final downstreamIconNames = {
            for (final downstream in downstreams)
              downstream.id: downstream.name,
          };
          _downstreamIdToName = {
            for (final d in downstreams) d.id: ruleDownstreamLabel(d),
          };

          // Mirror Tresor's rule suggestions: a model remains available if
          // any enabled provider (or active alias target) advertises it.
          final availableModels = <String>{};
          final disabledModels = <String>{};
          for (final downstream in downstreams) {
            (downstream.isEnabled ? availableModels : disabledModels).addAll(
              downstream.outputModelIds,
            );
          }
          for (final group in aliasGroups ?? <AliasGroup>[]) {
            final active = group.options
                .where(
                  (option) => option.id == group.activeId || option.isActive,
                )
                .firstOrNull;
            final target =
                active != null && enabledIds.contains(active.downstreamId)
                ? availableModels
                : disabledModels;
            target.add(group.inputModelId);
            if (group.options.any((option) => option.isRegex)) {
              target.addAll(group.announcedNames);
            }
          }
          final hiddenModels = disabledModels.difference(availableModels);
          final knownModelIds =
              availableModels.where((id) => id.isNotEmpty).toList()
                ..sort(_comparePatternModels);

          return _buildForm(
            context,
            _formKey,
            isNew,
            plugins,
            downstreamNames,
            downstreamIconNames,
            knownModelIds,
            hiddenModels,
          );
        },
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    GlobalKey<FormState> formKey,
    bool isNew,
    List<Plugin> plugins,
    List<String> downstreamNames,
    Map<String, String> downstreamIconNames,
    List<String> knownModelIds,
    Set<String> hiddenModels,
  ) {
    return Form(
      key: formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Basic Configuration ---
            SectionHeader(title: 'Basic Configuration'),
            const SizedBox(height: 16),

            // Name
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.title),
                hintText: 'My routing rule',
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

            // Pattern Path
            TextFormField(
              controller: _pathController,
              decoration: InputDecoration(
                labelText: 'Pattern Path',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.route),
                hintText: '/chat/*',
                helperText: 'Use * as wildcard (e.g. /chat/*)',
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: HelpIcon(
                    message:
                        'URL path that must match (e.g., '
                        '/v1/chat/completions). Use * to match all paths.',
                  ),
                ),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Pattern path is required';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Pattern Models
            SectionHeader(
              title: 'Pattern Models',
              tooltip:
                  'Limit this rule to specific models. Leave empty '
                  'to match any model.',
            ),
            const SizedBox(height: 8),
            _PatternModelChips(
              options: knownModelIds,
              selected: _selectedPatternModels
                  .where((id) => !hiddenModels.contains(id))
                  .toSet(),
              onToggle: (option) {
                setState(() {
                  if (_selectedPatternModels.contains(option)) {
                    _selectedPatternModels.remove(option);
                  } else {
                    _selectedPatternModels.add(option);
                  }
                });
              },
            ),
            const SizedBox(height: 32),

            // --- Match Format ---
            SectionHeader(
              title: 'Match Input Format',
              tooltip:
                  'Only apply when the incoming client request uses '
                  'this format. Leave empty to match any.',
            ),
            const SizedBox(height: 8),
            _FormatChips(
              options: _formatOptions,
              selected: _selectedFormats,
              onToggle: (option) {
                setState(() {
                  if (_selectedFormats.contains(option)) {
                    _selectedFormats.remove(option);
                  } else {
                    _selectedFormats.add(option);
                  }
                });
              },
            ),
            const SizedBox(height: 32),

            // --- Match Downstream Format ---
            SectionHeader(
              title: 'Match Downstream Format',
              tooltip:
                  'Only apply when the target downstream speaks this '
                  'format. Leave empty to match any.',
            ),
            const SizedBox(height: 8),
            _FormatChips(
              options: _formatOptions,
              selected: _selectedDownstreamFormats,
              onToggle: (option) {
                setState(() {
                  if (_selectedDownstreamFormats.contains(option)) {
                    _selectedDownstreamFormats.remove(option);
                  } else {
                    _selectedDownstreamFormats.add(option);
                  }
                });
              },
            ),
            const SizedBox(height: 32),

            // --- Match Downstreams ---
            SectionHeader(
              title: 'Match Downstreams',
              tooltip:
                  'Limit this rule to specific providers. Leave empty '
                  'to match any downstream.',
            ),
            const SizedBox(height: 8),
            _MultiSelectChips(
              options: downstreamNames,
              selected: _selectedDownstreams,
              labelBuilder: (id) =>
                  _downstreamIdToName![id] ?? 'Unavailable downstream',
              iconBuilder: (id) =>
                  ModelIcon(modelId: downstreamIconNames[id] ?? id, size: 18),
              onToggle: (id) {
                setState(() {
                  if (_selectedDownstreams.contains(id)) {
                    _selectedDownstreams.remove(id);
                  } else {
                    _selectedDownstreams.add(id);
                  }
                });
              },
            ),
            const SizedBox(height: 32),

            // --- Pipeline Configuration ---
            SectionHeader(
              title: 'Pipeline Configuration',
              tooltip:
                  'Ordered list of plugins that transform the '
                  'request/response. Order matters.',
            ),
            if (widget.existing?.ignoredPipelineSteps.isNotEmpty ?? false)
              const Text(
                'Legacy converter steps are excluded below. Saving removes them; other steps keep their order.',
              ),
            if (_legacyOptions)
              const Text(
                'Legacy configuration is preserved for metadata-only edits. Changing the pipeline requires confirmation to remove it.',
              ),
            if (_invalidPipeline)
              const Text(
                'Stored pipeline could not be read. Metadata-only edits preserve it; changing it requires confirmation to replace it.',
              ),
            const SizedBox(height: 12),
            _PipelineConfigEditor(
              steps: _steps,
              plugins: plugins,
              onAddStep: () {
                setState(() => _steps.add(PipelineStep()));
              },
              onRemoveStep: (index) {
                setState(() => _steps.removeAt(index));
              },
              onStepChanged: (index, step) {
                setState(() => _steps[index] = step);
              },
            ),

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
                        : Text(isNew ? 'Create' : 'Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final pipelineConfig = _serializePipelineConfig(_steps);
    final includePipeline =
        widget.existing == null ||
        pipelineConfig != _initialPipeline ||
        widget.existing!.ignoredPipelineSteps.isNotEmpty;
    if (includePipeline) {
      final plugins = ref.read(pluginsProvider).value ?? <Plugin>[];
      if (_steps.any(
        (s) =>
            s.pluginId == null ||
            _internalConverterIds.contains(s.pluginId) ||
            !plugins.any((p) => p.id == s.pluginId),
      )) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Select an available plugin for every step, or remove unavailable steps before saving a changed pipeline.',
            ),
          ),
        );
        return;
      }
      if (_legacyOptions || _invalidPipeline) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace legacy pipeline?'),
            content: const Text(
              'Saving this pipeline removes legacy configuration and failure policies. Older daemons may still use them. Cancel to preserve the stored pipeline.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace pipeline'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
    }
    setState(() => _isLoading = true);

    final rule = Rule(
      id: widget.existing?.id ?? '',
      name: _nameController.text.trim(),
      patternPath: _pathController.text.trim(),
      patternModels: List.unmodifiable(_selectedPatternModels),
      matchFormat: List.unmodifiable(_selectedFormats),
      matchDownstreamFormat: List.unmodifiable(_selectedDownstreamFormats),
      matchDownstreams: List.unmodifiable(_selectedDownstreams),
      pipelineConfig: includePipeline
          ? pipelineConfig
          : widget.existing!.pipelineConfig,
      isEnabled: widget.existing?.isEnabled ?? true,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    try {
      if (widget.existing == null) {
        await ref.read(rulesProvider.notifier).create(rule);
      } else {
        await ref
            .read(rulesProvider.notifier)
            .update(rule, includePipeline: includePipeline);
      }

      if (mounted) {
        feedBack();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? '${rule.name} created'
                  : '${rule.name} updated',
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
}

// --- Pipeline step model ---
class PipelineStep {
  final String? pluginId;

  PipelineStep({this.pluginId});
}

String _serializePipelineConfig(List<PipelineStep> steps) =>
    jsonEncode(steps.map((s) => {'plugin_id': s.pluginId}).toList());

// --- Reusable widgets ---

/// Multi-select chips widget. When [iconBuilder] is provided, each
/// chip uses the returned widget as its avatar — used by the
/// "Match Downstreams" picker so each downstream renders a vendor
/// `ModelIcon` next to its name (mirrors `_FormatChips` and the new
/// `_PatternModelChips` style introduced alongside the
/// `pattern_models` rename).
class _MultiSelectChips extends StatelessWidget {
  final List<String> options;
  final Set<String> selected;
  final void Function(String) onToggle;
  final Widget Function(String option)? iconBuilder;
  final String Function(String option)? labelBuilder;

  const _MultiSelectChips({
    required this.options,
    required this.selected,
    required this.onToggle,
    this.iconBuilder,
    this.labelBuilder,
  });

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return Text(
        'No options available',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: Colors.grey),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = selected.contains(option);
        return FilterChip(
          key: ValueKey('$option-$isSelected'),
          showCheckmark: iconBuilder == null,
          avatar: iconBuilder?.call(option),
          label: Text(labelBuilder?.call(option) ?? option),
          labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: isSelected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          selected: isSelected,
          selectedColor: context.accent,
          backgroundColor: Theme.of(context).colorScheme.surface,
          side: BorderSide(
            color: isSelected
                ? context.accent
                : Theme.of(context).colorScheme.outline,
          ),
          onSelected: (v) => onToggle(option),
        );
      }).toList(),
    );
  }
}

/// Pairs a wire-format id with its display label.
class _FormatOption {
  final String id;
  final String label;
  const _FormatOption(this.id, this.label);
}

/// Format selection chips with vendor icons (matches Downstream API tab style).
class _FormatChips extends StatelessWidget {
  final List<_FormatOption> options;
  final Set<String> selected;
  final void Function(String) onToggle;

  const _FormatChips({
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return Text(
        'No options available',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: Colors.grey),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final format = option.id;
        final isSelected = selected.contains(format);
        return FilterChip(
          key: ValueKey('$format-$isSelected'),
          showCheckmark: false,
          avatar: ApiFormatIcons(formats: [format], size: 18, spacing: 0),
          label: Text(option.label),
          labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: isSelected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          selected: isSelected,
          selectedColor: context.accent,
          backgroundColor: Theme.of(context).colorScheme.surface,
          side: BorderSide(
            color: isSelected
                ? context.accent
                : Theme.of(context).colorScheme.outline,
          ),
          onSelected: (v) => onToggle(format),
        );
      }).toList(),
    );
  }
}

/// Pattern Models multi-select. Each chip carries a [ModelIcon] avatar
/// so the user can identify a provider/model at a glance — mirrors the
/// `_FormatChips` style and the new `.model-tag .model-icon` pill in
/// the Tresor web popup (commit 838b9a1).
///
/// Renders every option *plus* every selected model that isn't in
/// [options]. The latter case covers an existing rule whose pattern
/// models reference a model id that downstreams or aliases no longer
/// advertise (e.g. an alias was removed since the rule was saved).
/// Without this, the pre-selected state would silently disappear in
/// the edit view. Unselected "orphan" ids still render so the user
/// can see and uncheck them.
class _PatternModelChips extends StatelessWidget {
  final List<String> options;
  final Set<String> selected;
  final void Function(String) onToggle;

  const _PatternModelChips({
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    // Union of options and any selected-but-unknown ids, deduped.
    // Sort so pre-selected orphans land in a stable place among the
    // known options instead of always appearing first/last.
    final all = <String>[
      ...options,
      ...selected.where((id) => !options.contains(id)),
    ]..sort(_comparePatternModels);

    if (all.isEmpty) {
      return Text(
        'No known models available.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: Colors.grey),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: all.map((option) {
        final isSelected = selected.contains(option);
        final isOrphan = !options.contains(option);
        return FilterChip(
          key: ValueKey('pattern-$option-$isSelected'),
          showCheckmark: false,
          avatar: ModelIcon(modelId: option, size: 18),
          label: Text(option),
          labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: isSelected
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          selected: isSelected,
          selectedColor: context.accent,
          backgroundColor: isOrphan && !isSelected
              ? Theme.of(
                  context,
                ).colorScheme.errorContainer.withValues(alpha: 0.3)
              : Theme.of(context).colorScheme.surface,
          side: BorderSide(
            color: isSelected
                ? context.accent
                : isOrphan
                ? Theme.of(context).colorScheme.error.withValues(alpha: 0.5)
                : Theme.of(context).colorScheme.outline,
          ),
          onSelected: (_) => onToggle(option),
        );
      }).toList(),
    );
  }
}

/// Pipeline configuration editor with add/remove steps.
class _PipelineConfigEditor extends StatefulWidget {
  final List<PipelineStep> steps;
  final List<Plugin> plugins;
  final void Function() onAddStep;
  final void Function(int) onRemoveStep;
  final void Function(int, PipelineStep) onStepChanged;

  const _PipelineConfigEditor({
    required this.steps,
    required this.plugins,
    required this.onAddStep,
    required this.onRemoveStep,
    required this.onStepChanged,
  });

  @override
  State<_PipelineConfigEditor> createState() => _PipelineConfigEditorState();
}

class _PipelineConfigEditorState extends State<_PipelineConfigEditor> {
  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) {
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.outline.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.production_quantity_limits,
                  size: 48,
                  color: Colors.grey,
                ),
                const SizedBox(height: 8),
                Text(
                  'No pipeline steps configured',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (widget.plugins.isEmpty)
            const Text(
              'No selectable plugins available. An empty pipeline is valid.',
            ),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Add Step'),
            onPressed: widget.plugins.isEmpty ? null : widget.onAddStep,
          ),
        ],
      );
    }

    return Column(
      children: [
        // List of steps
        ...widget.steps.asMap().entries.map((entry) {
          final index = entry.key;
          final step = entry.value;
          return _PipelineStepCard(
            key: ValueKey('$index-${step.pluginId}'),
            index: index,
            step: step,
            plugins: widget.plugins,
            canDelete: true,
            onRemove: () => widget.onRemoveStep(index),
            onChanged: (updated) => widget.onStepChanged(index, updated),
          );
        }),

        const SizedBox(height: 12),

        // Add step button
        FilledButton.tonalIcon(
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Add Step'),
          onPressed: widget.plugins.isEmpty ? null : widget.onAddStep,
          style: FilledButton.styleFrom(
            backgroundColor: context.accent.withValues(alpha: 0.12),
            foregroundColor: context.accent,
          ),
        ),
      ],
    );
  }
}

/// A single pipeline step card.
class _PipelineStepCard extends ConsumerStatefulWidget {
  final int index;
  final PipelineStep step;
  final List<Plugin> plugins;
  final bool canDelete;
  final VoidCallback onRemove;
  final void Function(PipelineStep) onChanged;

  const _PipelineStepCard({
    super.key,
    required this.index,
    required this.step,
    required this.plugins,
    required this.canDelete,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  ConsumerState<_PipelineStepCard> createState() => _PipelineStepCardState();
}

class _PipelineStepCardState extends ConsumerState<_PipelineStepCard> {
  late String? _pluginId;

  @override
  void initState() {
    super.initState();
    _pluginId = widget.step.pluginId;
  }

  @override
  void didUpdateWidget(_PipelineStepCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step.pluginId != widget.step.pluginId) {
      _pluginId = widget.step.pluginId;
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _availabilityMessage() {
    final inventory = ref.watch(pluginPackagesProvider);
    final versions = inventory.packages
        .where((p) => p.id == _pluginId)
        .toList();
    const action =
        ' Remove or replace this step; metadata-only edits preserve its ID.';
    if (inventory.capability == PackageCapability.supported &&
        versions.isNotEmpty) {
      final active = versions.where((p) => p.active).toList();
      if (active.isEmpty) return 'Installed package is disabled.$action';
      final package = active.first;
      if (!package.compatible || !package.executable)
        return '${package.diagnostic ?? 'Enabled package is incompatible or cannot execute.'}$action';
    }
    return 'Plugin unavailable: it may be disabled, deleted, or incompatible.$action';
  }

  void _notifyChanged() {
    widget.onChanged(PipelineStep(pluginId: _pluginId));
  }

  @override
  Widget build(BuildContext context) {
    final unavailable =
        _pluginId != null && !widget.plugins.any((p) => p.id == _pluginId);
    final items = <DropdownMenuItem<String>>[
      if (unavailable)
        DropdownMenuItem(
          value: _pluginId,
          enabled: false,
          child: Text(
            '$_pluginId (unavailable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ...widget.plugins.map(
        (p) => DropdownMenuItem(
          value: p.id,
          child: Text(p.id, overflow: TextOverflow.ellipsis),
        ),
      ),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Step header
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: context.accent,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${widget.index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Step ${widget.index + 1}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: context.accent,
                  ),
                ),
              ),
              if (widget.canDelete)
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: widget.onRemove,
                  tooltip: 'Remove step',
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Plugin dropdown
          DropdownButtonFormField<String>(
            initialValue: _pluginId,
            hint: const Text('Select a plugin'),
            isDense: true,
            isExpanded: true,
            key: ValueKey('$_pluginId-$unavailable'),
            items: items,
            onChanged: widget.plugins.isEmpty
                ? null
                : (v) {
                    setState(() => _pluginId = v);
                    _notifyChanged();
                  },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.extension, size: 20),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (unavailable)
            Text(
              _internalConverterIds.contains(_pluginId)
                  ? 'Internal converter: format conversion is automatic. Remove this step to change the pipeline.'
                  : _availabilityMessage(),
            ),
        ],
      ),
    );
  }
}

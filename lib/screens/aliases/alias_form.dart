import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../models/alias_template.dart';
import '../../models/downstream.dart';
import '../../providers/alias_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/alias_group_widgets.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/section_header.dart';
import '../../core/fonts.dart';

/// Phase 3 — Alias Create screen.
///
/// Form for creating a new alias group, or adding an alias to an existing
/// group. Supports downstream selection and output model ID.
///
/// The form supports two modes:
/// - New alias group: no `prefilledInputModelId` — user types a new input
///   model id and picks a downstream + output model.
/// - Add to existing group: `prefilledInputModelId` is set — input model is
///   read-only and pre-filled with the group's id, so the new alias is added
///   to that group on save.
class AliasFormScreen extends ConsumerStatefulWidget {
  /// When non-null, the form starts in "add to existing group" mode:
  /// the input model field is pre-filled and read-only.
  final String? prefilledInputModelId;

  /// When non-null, the form starts filled in from an alias template: the
  /// input model id, one option per pick (in the template's order) and the
  /// template's routing mode. Saving writes the group as the user edited it.
  final AliasTemplate? template;

  const AliasFormScreen({super.key, this.prefilledInputModelId, this.template});

  @override
  ConsumerState<AliasFormScreen> createState() => _AliasFormScreenState();
}

class _AliasFormScreenState extends ConsumerState<AliasFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _inputModelController = TextEditingController();

  bool _isLoading = false;
  String? _selectedDownstreamId;

  /// Treat the input model ID as a regular expression. Only offered when
  /// creating a brand-new group: an existing group's regex flag is owned by
  /// the daemon and inherited by every option added to it.
  bool _isRegex = false;

  /// Selected output model IDs. Supports multi-select so a single
  /// group can fan out to several downstream models in one shot (the
  /// daemon still stores one alias per `output_model_id`, so on save
  /// we create one alias per selected id). Empty set means the user
  /// hasn't picked anything yet.
  final Set<String> _selectedOutputModelIds = <String>{};

  /// The template's options, in its priority order, when the form was opened
  /// from a template card. Empty otherwise: a free-form group has no priority
  /// until the user orders it.
  ///
  /// This list *is* the selection in template mode — [AliasTemplatePick.key]
  /// names a provider and a model together, because the same model id on two
  /// providers is two options.
  List<AliasTemplatePick> _templatePicks = const [];

  /// The template's routing mode, applied when the template's group is saved.
  AliasRouteMode _routeMode = AliasRouteMode.defaultMode;

  /// True when the form was opened from a template card, whose picks replace
  /// the provider dropdown and output-model grid.
  bool get _fromTemplate => _templatePicks.isNotEmpty;

  /// True when there is something to save: the template's picks, or the
  /// free-form selection.
  bool get _hasSelection => _fromTemplate || _selectedOutputModelIds.isNotEmpty;

  /// True when the input model id is fixed (add-to-group mode).
  bool get _inputModelIsLocked =>
      widget.prefilledInputModelId?.isNotEmpty ?? false;

  /// True when the form is bound to an existing group via its "Add"
  /// button (new alias + prefilled input model id).
  bool get _isAddToGroup => _inputModelIsLocked;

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
    if (_inputModelIsLocked) {
      _inputModelController.text = widget.prefilledInputModelId!;
    }
    final template = widget.template;
    if (template != null) {
      _inputModelController.text = template.inputModelId;
      _templatePicks = template.picks;
      _routeMode = template.routeMode;
    }
  }

  @override
  void dispose() {
    _inputModelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isAddToGroup = _isAddToGroup;
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isAddToGroup ? l10n.aliasAddToGroup : l10n.aliasNewAlias),
      ),
      body: downstreamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: l10n.downstreamErrorLoading,
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (downstreams) {
          if (downstreams.isEmpty) {
            return EmptyState(
              title: l10n.aliasNoProvidersTitle,
              message: l10n.aliasNoProvidersMessage,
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
                  // Input Model ID — read-only in add-to-group mode (pre-filled
                  // from the group); free-form for a brand-new group.
                  if (isAddToGroup) ...[
                    SectionHeader(
                      title: l10n.aliasInputModelTitle,
                      subtitle: l10n.aliasInputModelPrefilled,
                      tooltip: l10n.aliasInputModelHelp,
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
                      title: l10n.aliasInputModelTitle,
                      subtitle: l10n.aliasInputModelSubtitle,
                      tooltip: l10n.aliasInputModelHelp,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _inputModelController,
                      decoration: InputDecoration(
                        labelText: l10n.aliasInputModelField,
                        prefixIcon: const Icon(Icons.input),
                        border: const OutlineInputBorder(),
                        hintText: _isRegex
                            ? l10n.aliasInputHintRegex
                            : l10n.aliasInputHintPlain,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return l10n.aliasInputRequired;
                        }
                        if (_isRegex) {
                          try {
                            RegExp(v.trim());
                          } on FormatException {
                            return l10n.aliasInvalidRegex;
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    // Regex toggle — mirrors the daemon web UI's "Regex
                    // Pattern" checkbox. New groups only; the daemon inherits
                    // the flag for options added to an existing group.
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.aliasRegexPattern),
                      subtitle: Text(l10n.aliasRegexPatternSubtitle),
                      value: _isRegex,
                      onChanged: (v) => setState(() => _isRegex = v),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Provider dropdown
                  SectionHeader(title: l10n.aliasProviderSection),
                  const SizedBox(height: 8),
                  if (_fromTemplate) ...[
                    // The template's picks are the group's options, each with
                    // its own provider, so there is no provider dropdown and
                    // no output-model grid to fill in.
                    _buildTemplatePicks(context),
                  ] else ...[
                    DropdownButtonFormField<String>(
                      initialValue: _selectedDownstreamId,
                      hint: Text(l10n.aliasSelectProvider),
                      isDense: true,
                      items: downstreams.map((d) {
                        final isCurrent = d.id == _selectedDownstreamId;
                        return DropdownMenuItem(
                          value: d.id,
                          enabled: d.isEnabled,
                          child: Text(
                            d.isEnabled
                                ? d.name
                                : '${d.name}${l10n.aliasDisabledSuffix}',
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
                          return l10n.aliasSelectProviderRequired;
                        }
                        final current = ref.read(downstreamsProvider).value;
                        if (current == null ||
                            !current.any((d) => d.id == v && d.isEnabled)) {
                          return l10n.aliasProviderUnavailable;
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
                      title: l10n.aliasOutputModelTitle,
                      subtitle: l10n.aliasOutputModelSubtitle,
                      tooltip: l10n.aliasOutputModelTooltip,
                    ),
                    const SizedBox(height: 8),
                    _buildOutputModelField(
                      selectedDownstreamId: _selectedDownstreamId,
                      downstreams: downstreams,
                    ),
                  ],

                  // Action buttons. The confirm button only appears once the
                  // user has picked at least one model, so an empty selection
                  // can never be saved.
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => context.pop(),
                          child: Text(l10n.actionCancel),
                        ),
                      ),
                      if (_hasSelection) ...[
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
                                    isAddToGroup
                                        ? l10n.widgetAdd
                                        : l10n.widgetCreate,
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
        ? widget.prefilledInputModelId!
        : _inputModelController.text.trim();

    // Create one alias row per selected output model. The daemon stores one
    // Alias per (input_model_id, output_model_id) pair, so a multi-select
    // translates to multiple POSTs in the same group. groupOrder matches the
    // existing option's order so the new rows land in a sensible position in
    // the list.
    final isAddToGroup = _inputModelIsLocked;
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

      // From a template the options are the template's picks, in its order:
      // each pick keeps its own provider instead of sharing one dropdown.
      final templatePicks = _fromTemplate
          ? _templatePicks
          : const <AliasTemplatePick>[];

      // Track the id of the first created alias so we can activate it
      // if the group is brand new. The daemon doesn't automatically
      // mark the first row of a fresh group as active (a new group
      // can have multiple aliases created at once, and the daemon
      // leaves `active_id` null until the user picks one). Without an
      // explicit activate, the new group's options all render in the
      // inactive style and the user has to tap one to select it.
      String? firstCreatedId;
      if (templatePicks.isNotEmpty) {
        for (var i = 0; i < templatePicks.length; i++) {
          final pick = templatePicks[i];
          final created = await notifier.create(
            Alias(
              id: '',
              inputModelId: inputModelId,
              downstreamId: pick.downstreamId,
              downstreamName: pick.providerName,
              outputModelId: pick.modelId,
              isActive: false,
              isRegex: false,
              groupOrder: baseGroupOrder + 1 + i,
              createdAt: DateTime.now(),
            ),
          );
          if (i == 0) firstCreatedId = created?.id;
        }
        if (_routeMode != AliasRouteMode.defaultMode) {
          await notifier.updateGroup(inputModelId, routeMode: _routeMode);
        }
      } else {
        final downstreamId = _selectedDownstreamId!;
        // The form's multi-select set is the source of truth. For the
        // text-field fallback (downstream has no `output_model_ids`) the
        // user types one model per line; we split, trim, and dedupe.
        final outputModelIds = _selectedOutputModelIds
            .where((id) => id.isNotEmpty)
            .toList(growable: false);
        for (var i = 0; i < outputModelIds.length; i++) {
          final alias = Alias(
            id: '',
            inputModelId: inputModelId,
            downstreamId: downstreamId,
            downstreamName: null,
            outputModelId: outputModelIds[i],
            isActive:
                i == 0, // hint, but server may ignore — see activate below
            // Existing groups inherit their flag daemon-side; the toggle only
            // applies to a brand-new group.
            isRegex: !isAddToGroup && _isRegex,
            groupOrder: baseGroupOrder + 1 + i,
            createdAt: DateTime.now(),
          );
          final created = await notifier.create(alias);
          if (i == 0) firstCreatedId = created?.id;
        }
      }

      // If this created a brand-new group, activate the first option
      // so the daemon routes requests to it and the list view renders
      // it in the active style. We do this for the *first* option
      // regardless of how many were created: for a single-alias group
      // there's no other choice, and for a multi-create on a fresh
      // group the user has just chosen a set of models and the first
      // is a reasonable default until they pick a different active.
      // Non-default route modes have no active option at all, so the
      // daemon would reject the call.
      if (!groupExists &&
          _routeMode == AliasRouteMode.defaultMode &&
          firstCreatedId != null &&
          firstCreatedId.isNotEmpty) {
        await notifier.activate(firstCreatedId);
      }

      if (!mounted) return;
      feedBack();
      final l10n = context.l10n;
      final count = templatePicks.isNotEmpty
          ? templatePicks.length
          : _selectedOutputModelIds.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAddToGroup
                ? l10n.aliasAddedToGroup(count, inputModelId)
                : l10n.aliasCreatedFor(count, inputModelId),
          ),
          backgroundColor: context.accent,
        ),
      );
      context.pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.aliasSaveFailed('$e')),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// The template's options, one row per provider and model, in the order the
  /// group will route them.
  Widget _buildTemplatePicks(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final picks = _templatePicks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < picks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.colorScheme.outline.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    '${i + 1}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ModelIcon(modelId: picks[i].modelId, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          picks[i].modelId,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFamily: monoFontFamily,
                            fontFamilyFallback: kMonoFontFamilyFallback,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          picks[i].providerName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.aliasTemplateRemoveOption(picks[i].modelId),
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: _isLoading
                        ? null
                        : () => setState(() {
                            _templatePicks = [
                              for (final pick in _templatePicks)
                                if (pick.key != picks[i].key) pick,
                            ];
                          }),
                  ),
                ],
              ),
            ),
          ),
        // Routing mode the template saves with, shown rather than hidden so
        // the user knows what "Create" will write.
        Row(
          children: [
            Text(
              l10n.aliasRoutingLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              aliasRouteModeLabel(l10n, _routeMode),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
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

    // Past `hasOptions` a downstream is guaranteed, and holding it in a
    // non-nullable local keeps that guarantee readable inside the card builder
    // below, which is a closure the compiler cannot promote through.
    final Downstream downstream = selected;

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
                        // Multi-select: tap toggles membership.
                        if (isSelected) {
                          _selectedOutputModelIds.remove(id);
                        } else {
                          _selectedOutputModelIds.add(id);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        // Muted accent tint, not the raw seed color: painting
                        // `context.accent` here produced a saturated block that
                        // white text could not sit on comfortably.
                        color: isSelected
                            ? context.accentSurface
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
                                    fontFamily: monoFontFamily,
                                    fontFamilyFallback: kMonoFontFamilyFallback,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? context.onAccentSurface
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
                              ModelIcon.forDeclared(
                                icon: downstream.icon,
                                fallbackName: downstream.name,
                                size: 16,
                                opacity: 0.7,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  downstream.name,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isSelected
                                        ? context.onAccentSurface.withValues(
                                            alpha: 0.8,
                                          )
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.65),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          // Row 3: marks the card as a multi-selectable
                          // option.
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_box
                                    : Icons.check_box_outline_blank,
                                size: 14,
                                color: isSelected
                                    ? context.onAccentSurface
                                    : theme.colorScheme.onSurface.withValues(
                                        alpha: 0.45,
                                      ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isSelected
                                    ? context.l10n.aliasCardSelected
                                    : context.l10n.aliasCardTapToSelect,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isSelected
                                      ? context.onAccentSurface.withValues(
                                          alpha: 0.8,
                                        )
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.55,
                                        ),
                                ),
                              ),
                            ],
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
        // Hint that summarizes the current selection. Surfaces "no
        // selection" prominently and reflects multi-select vs. single
        // count so the user can verify what they're about to save.
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _selectedOutputModelIds.isEmpty
                ? context.l10n.aliasSelectModelsAbove
                : context.l10n.aliasSelectedCount(
                    _selectedOutputModelIds.length,
                    _selectedOutputModelIds.join(", "),
                  ),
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
              context.l10n.aliasAlreadyInGroup(existing.join(", ")),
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
              return context.l10n.aliasOutputRequired;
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
    final l10n = context.l10n;
    return TextFormField(
      controller: _controller,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.model_training_outlined),
        border: const OutlineInputBorder(),
        hintText: l10n.aliasOutputHint,
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) {
          return l10n.aliasOutputRequired;
        }
        return null;
      },
    );
  }
}

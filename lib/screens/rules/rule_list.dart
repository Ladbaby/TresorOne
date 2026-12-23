import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/rule.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/downstream_provider.dart';
import '../../providers/plugin_package_provider.dart';
import '../../providers/plugin_provider.dart';
import 'plugin_discover_section.dart';
import 'plugin_install_section.dart';
import 'plugin_package_section.dart';
import '../../providers/rule_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/help_icon.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/status_badge.dart';
import '../../core/fonts.dart';

/// Phase 4 — Rules screen.
///
/// Displays routing/transformation rules and the catalog of available
/// plugins. Rules are listed first (the primary content); the plugin
/// catalog is appended below as a read-only reference (plugins are
/// managed by the server).
class RuleListScreen extends ConsumerStatefulWidget {
  const RuleListScreen({super.key});

  @override
  ConsumerState<RuleListScreen> createState() => _RuleListScreenState();
}

class _RuleListScreenState extends ConsumerState<RuleListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(rulesProvider.notifier).refresh();
      ref.read(pluginsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final rulesAsync = ref.watch(rulesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(l10n.navRules),
            const SizedBox(width: 8),
            HelpIcon(message: l10n.ruleListHelp),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.actionRefresh,
            onPressed: () {
              ref.read(rulesProvider.notifier).refresh();
              ref.read(pluginsProvider.notifier).refresh();
              ref.read(pluginPackagesProvider.notifier).refresh();
              ref.read(pluginsCatalogProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Rules section
            rulesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, st) => EmptyState(
                title: l10n.ruleListError,
                message: '$e',
                icon: Icons.error_outline,
              ),
              data: (rules) {
                if (rules.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: EmptyState(
                      title: l10n.ruleListEmptyTitle,
                      message: l10n.ruleListEmptyMessage,
                      icon: Icons.rule_folder_outlined,
                    ),
                  );
                }
                return _RulesBody(rules: rules, theme: theme);
              },
            ),

            // Divider between sections
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            const PluginPackageSection(),

            const SizedBox(height: 24),
            const PluginDiscoverSection(),

            const SizedBox(height: 24),
            const PluginInstallSection(),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'rule_fab',
        onPressed: () {
          feedBack();
          context.push('/rules/new');
        },
        tooltip: l10n.ruleAdd,
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// Rules list — DataTable on wide screens, card list on narrow.
class _RulesBody extends ConsumerWidget {
  final List<Rule> rules;
  final ThemeData theme;

  const _RulesBody({required this.rules, required this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final downstreamsAsync = ref.watch(downstreamsProvider);
    final idToName = downstreamsAsync.when(
      data: (ds) {
        final map = <String, String>{};
        for (final d in ds) {
          map[d.id] = d.isEnabled
              ? d.name
              : l10n.downstreamDisabledName(d.name);
        }
        return map;
      },
      loading: () => <String, String>{},
      error: (_, __) => <String, String>{},
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < Constants.mobileBreakpoint) {
          return Column(
            children: rules
                .map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _RuleCard(rule: r, theme: theme, idToName: idToName),
                  ),
                )
                .toList(),
          );
        }
        // Wide: full-width DataTable, no horizontal scroll. Tighter column
        // spacing so all six columns fit comfortably even on narrower
        // windows. Long cell values are constrained to ellipsize so
        // they never force the table wider than the viewport.
        return DataTable(
          headingRowColor: WidgetStateProperty.resolveWith((states) {
            return context.accent.withValues(alpha: 0.08);
          }),
          horizontalMargin: 12,
          columnSpacing: 12,
          columns: [
            DataColumn(label: Text(l10n.ruleColumnName)),
            DataColumn(label: Text(l10n.ruleColumnPath)),
            DataColumn(label: Text(l10n.ruleColumnModel)),
            DataColumn(label: Text(l10n.ruleColumnProviders)),
            DataColumn(label: Text(l10n.ruleColumnEnabled)),
            DataColumn(label: Text(l10n.ruleColumnActions)),
          ],
          rows: rules
              .map(
                (rule) => DataRow(
                  key: ValueKey(rule.id),
                  color: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.hovered)) {
                      return context.accent.withValues(alpha: 0.05);
                    }
                    return null;
                  }),
                  cells: [
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          rule.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          rule.patternPath,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFamily: monoFontFamily,
                            fontFamilyFallback: kMonoFontFamilyFallback,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        // Tight cap: the cell shows one pill plus a
                        // small +N hint. Without this the DataTable
                        // row grew tall enough to overlap the next
                        // section.
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: rule.patternModels.isEmpty
                            ? Text(
                                '—',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: _PatternModelPill(
                                      modelId: rule.patternModels.first,
                                    ),
                                  ),
                                  if (rule.patternModels.length > 1) ...[
                                    const SizedBox(width: 4),
                                    _PatternModelOverflowCount(
                                      count: rule.patternModels.length - 1,
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          rule.matchDownstreams.isEmpty
                              ? l10n.ruleAllProvidersShort
                              : rule.matchDownstreams
                                    .map((id) => idToName[id] ?? id)
                                    .join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DataCell(
                      _InlineToggle(enabled: rule.isEnabled, ruleId: rule.id),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 20,
                              color: context.accent,
                            ),
                            tooltip: l10n.actionEdit,
                            onPressed: () =>
                                context.push('/rules/${rule.id}', extra: rule),
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: theme.colorScheme.error,
                            ),
                            tooltip: l10n.actionDelete,
                            onPressed: () => _handleDelete(context, rule),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
              .toList(),
        );
      },
    );
  }

  Future<void> _handleDelete(BuildContext context, Rule rule) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.ruleDeleteTitle,
      message: l10n.ruleDeleteMessage(rule.name),
      confirmText: l10n.actionDelete,
      cancelText: l10n.actionCancel,
      destructive: true,
    );

    if (!confirmed) return;
    if (!context.mounted) return;

    final container = ProviderScope.containerOf(context);
    try {
      await container.read(rulesProvider.notifier).delete(rule.id);
      if (context.mounted) {
        feedBack();
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text(l10n.ruleDeleted(rule.name)),
            backgroundColor: theme.colorScheme.secondaryContainer,
            actions: [
              TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                child: Text(l10n.actionDismiss),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          ErrorSnackbar(
            message: l10n.ruleDeleteFailed('$e'),
            backgroundColor: theme.colorScheme.error,
            onRetry: () => _handleDelete(context, rule),
            retryLabel: l10n.actionRetry,
          ),
        );
      }
    }
  }
}

/// Card view of a single rule (used on narrow screens).
class _RuleCard extends StatelessWidget {
  final Rule rule;
  final ThemeData theme;
  final Map<String, String> idToName;

  const _RuleCard({
    required this.rule,
    required this.theme,
    required this.idToName,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: InkWell(
        onTap: () => context.push('/rules/${rule.id}', extra: rule),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Name + toggle row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      rule.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  _InlineToggle(enabled: rule.isEnabled, ruleId: rule.id),
                  const SizedBox(width: 8),
                  StatusBadge(enabled: rule.isEnabled),
                ],
              ),
              const SizedBox(height: 8),

              // Path
              Row(
                children: [
                  Icon(
                    Icons.route,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      rule.patternPath,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: monoFontFamily,
                        fontFamilyFallback: kMonoFontFamilyFallback,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),

              // Models
              if (rule.patternModels.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.model_training_outlined,
                      size: 16,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: _PatternModelPill(
                              modelId: rule.patternModels.first,
                            ),
                          ),
                          if (rule.patternModels.length > 1) ...[
                            const SizedBox(width: 6),
                            _PatternModelOverflowCount(
                              count: rule.patternModels.length - 1,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

              // Providers
              Row(
                children: [
                  Icon(
                    Icons.cloud_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      rule.matchDownstreams.isEmpty
                          ? context.l10n.ruleAllProviders
                          : rule.matchDownstreams
                                .map((id) => idToName[id] ?? id)
                                .join(', '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Action buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: context.accent,
                    ),
                    label: Text(
                      context.l10n.actionEdit,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: context.accent),
                    ),
                    onPressed: () =>
                        context.push('/rules/${rule.id}', extra: rule),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: Icon(
                      Icons.delete_outlined,
                      size: 18,
                      color: theme.colorScheme.error,
                    ),
                    label: Text(
                      context.l10n.actionDelete,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    onPressed: () => _handleDelete(context, rule),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleDelete(BuildContext context, Rule rule) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.ruleDeleteTitle,
      message: l10n.ruleDeleteMessage(rule.name),
      confirmText: l10n.actionDelete,
      cancelText: l10n.actionCancel,
      destructive: true,
    );

    if (!confirmed) return;
    if (!context.mounted) return;

    final container = ProviderScope.containerOf(context);
    try {
      await container.read(rulesProvider.notifier).delete(rule.id);
      if (context.mounted) {
        feedBack();
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text(l10n.ruleDeleted(rule.name)),
            backgroundColor: theme.colorScheme.secondaryContainer,
            actions: [
              TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                child: Text(l10n.actionDismiss),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          ErrorSnackbar(
            message: l10n.ruleDeleteFailed('$e'),
            backgroundColor: theme.colorScheme.error,
            onRetry: () => _handleDelete(context, rule),
            retryLabel: l10n.actionRetry,
          ),
        );
      }
    }
  }
}

/// Inline toggle switch for enabling/disabling a rule without opening the form.
class _InlineToggle extends ConsumerWidget {
  final bool enabled;
  final String ruleId;

  const _InlineToggle({required this.enabled, required this.ruleId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Switch(
      value: enabled,
      onChanged: (_) {
        feedBack();
        ref.read(rulesProvider.notifier).setEnabled(ruleId, !enabled);
      },
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return context.accent;
        return null;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return context.accent.withValues(alpha: 0.5);
        }
        return null;
      }),
    );
  }
}

/// Compact model pill used inside the rule list. Mirrors the new
/// `.model-tag .model-icon` style in the Tresor web popup (commit
/// 838b9a1): 18 px icon with the new ModelIcon defaults (white bg,
/// radius 6, no border) plus a monospace model id inside a fully
/// rounded pill surface. The pill itself only ever contains the
/// model id — an overflow count is rendered as a separate sibling
/// element so it doesn't read as part of the id.
class _PatternModelPill extends StatelessWidget {
  final String modelId;
  const _PatternModelPill({required this.modelId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ModelIcon(modelId: modelId, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              modelId,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact "+N" indicator shown next to a [_PatternModelPill] when a
/// rule has more pattern models than the cell renders. Rendered as
/// a small subdued text element, never inside the pill itself.
class _PatternModelOverflowCount extends StatelessWidget {
  final int count;
  const _PatternModelOverflowCount({required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      '+$count',
      style: theme.textTheme.bodySmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
      ),
    );
  }
}

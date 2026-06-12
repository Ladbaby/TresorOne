import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/rule.dart';
import '../../providers/rule_provider.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/status_badge.dart';

/// Phase 4 — Rules List screen.
///
/// Displays all routing/transformation rules in a DataTable (wide) or card list
/// (narrow). Supports inline enable/disable toggle, delete with confirmation,
/// and tap-to-edit.
class RuleListScreen extends ConsumerStatefulWidget {
  const RuleListScreen({super.key});

  @override
  ConsumerState<RuleListScreen> createState() => _RuleListScreenState();
}

class _RuleListScreenState extends ConsumerState<RuleListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => ref.read(rulesProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rulesAsync = ref.watch(rulesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rules'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.read(rulesProvider.notifier).refresh(),
          ),
        ],
      ),
      body: rulesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => EmptyState(
          title: 'Error loading rules',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (rules) {
          if (rules.isEmpty) {
            return const EmptyState(
              title: 'No rules yet',
              message:
                  'Create your first rule to define request routing and transformation pipelines.',
              icon: Icons.rule_folder_outlined,
            );
          }

          return _RuleList(rules: rules, theme: theme);
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/rules/new'),
        tooltip: 'Add rule',
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// Responsive list: DataTable on wide screens, card list on narrow.
class _RuleList extends ConsumerWidget {
  final List<Rule> rules;
  final ThemeData theme;

  const _RuleList({required this.rules, required this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return _RuleCardList(rules: rules, theme: theme);
        }

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              headingRowColor: WidgetStateProperty.resolveWith((states) {
                return tresorAccent.withValues(alpha: 0.08);
              }),
              horizontalMargin: 16,
              columnSpacing: 16,
              columns: const [
                DataColumn(label: Text('Name')),
                DataColumn(label: Text('Path')),
                DataColumn(label: Text('Model')),
                DataColumn(label: Text('Downstreams')),
                DataColumn(label: Text('Enabled')),
                DataColumn(label: Text('Actions')),
              ],
              rows: rules.map((rule) {
                return DataRow(
                  key: ValueKey(rule.id),
                  color: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.hovered)) {
                      return tresorAccent.withValues(alpha: 0.05);
                    }
                    return null;
                  }),
                  cells: [
                    DataCell(
                      Text(
                        rule.name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        rule.patternPath,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: 'Consolas',
                        ),
                      ),
                    ),
                    DataCell(Text(rule.patternModel ?? '—')),
                    DataCell(
                      Text(
                        rule.matchDownstreams.isEmpty
                            ? 'All'
                            : rule.matchDownstreams.join(', '),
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
                              color: tresorAccent,
                            ),
                            tooltip: 'Edit',
                            onPressed: () => context.push(
                              '/rules/${rule.id}',
                              extra: rule,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: theme.colorScheme.error,
                            ),
                            tooltip: 'Delete',
                            onPressed: () => _handleDelete(context, ref, rule),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    Rule rule,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Rule',
      message:
          'Are you sure you want to delete "${rule.name}"? This action cannot be undone.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
    );

    if (!confirmed) return;

    try {
      await ref.read(rulesProvider.notifier).delete(rule.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text('"${rule.name}" deleted'),
            backgroundColor: theme.colorScheme.secondaryContainer,
            actions: [
              TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          ErrorSnackbar(
            message: 'Failed to delete: $e',
            backgroundColor: theme.colorScheme.error,
            onRetry: () => _handleDelete(context, ref, rule),
          ),
        );
      }
    }
  }
}

/// Card-based list for narrow screens.
class _RuleCardList extends ConsumerWidget {
  final List<Rule> rules;
  final ThemeData theme;

  const _RuleCardList({required this.rules, required this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: rules.length,
      separatorBuilder: (index, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final rule = rules[index];
        return _RuleCard(rule: rule, theme: theme);
      },
    );
  }
}

/// Individual rule card for narrow screens.
class _RuleCard extends ConsumerWidget {
  final Rule rule;
  final ThemeData theme;

  const _RuleCard({required this.rule, required this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                        fontFamily: 'Consolas',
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

              // Model
              if (rule.patternModel != null)
                Row(
                  children: [
                    Icon(
                      Icons.model_training_outlined,
                      size: 16,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        rule.patternModel!,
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

              // Downstreams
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
                          ? 'All downstreams'
                          : rule.matchDownstreams.join(', '),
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
                      color: tresorAccent,
                    ),
                    label: Text(
                      'Edit',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tresorAccent),
                    ),
                    onPressed: () =>
                        context.push('/rules/${rule.id}', extra: rule),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: theme.colorScheme.error,
                    ),
                    label: Text(
                      'Delete',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    onPressed: () => _handleDelete(context, ref, rule),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    Rule rule,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Rule',
      message:
          'Are you sure you want to delete "${rule.name}"? This action cannot be undone.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
    );

    if (!confirmed) return;

    try {
      await ref.read(rulesProvider.notifier).delete(rule.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text('"${rule.name}" deleted'),
            backgroundColor: theme.colorScheme.secondaryContainer,
            actions: [
              TextButton(
                onPressed: () =>
                    ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          ErrorSnackbar(
            message: 'Failed to delete: $e',
            backgroundColor: theme.colorScheme.error,
            onRetry: () => _handleDelete(context, ref, rule),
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
        ref.read(rulesProvider.notifier).setEnabled(ruleId, !enabled);
      },
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return tresorAccent;
        return null;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tresorAccent.withValues(alpha: 0.5);
        }
        return null;
      }),
    );
  }
}

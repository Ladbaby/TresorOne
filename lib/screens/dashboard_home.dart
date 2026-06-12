import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/log_entry.dart';
import '../../providers/connection_provider.dart';
import '../../providers/downstream_provider.dart';
import '../../providers/alias_provider.dart';
import '../../providers/rule_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../providers/log_provider.dart';
import '../../widgets/empty_state.dart';

/// Dashboard home overview screen.
///
/// Displays system health metrics, quick action buttons,
/// and recent log entries at a glance.
class DashboardHome extends ConsumerStatefulWidget {
  const DashboardHome({super.key});

  @override
  ConsumerState<DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends ConsumerState<DashboardHome> {
  @override
  void initState() {
    super.initState();
    // Trigger initial data load once, not on every rebuild.
    // This avoids the infinite loop caused by calling refresh() in build()
    // (refresh() sets state to AsyncLoading which triggers rebuild).
    // Skip if the connection is not active (e.g., stale persisted token).
    Future.microtask(() {
      final connection = ref.read(connectionNotifierProvider);
      if (!connection.isConnected) return;
      ref.read(downstreamsProvider.notifier).refresh();
      ref.read(aliasesProvider.notifier).refresh();
      ref.read(rulesProvider.notifier).refresh();
      ref.read(pluginsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final connection = ref.watch(connectionNotifierProvider);
    final downstreams = ref.watch(downstreamsProvider);
    final aliases = ref.watch(aliasesProvider);
    final rules = ref.watch(rulesProvider);
    final plugins = ref.watch(pluginsProvider);
    final logState = ref.watch(logNotifierProvider);

    // Compute metrics from data
    int totalDownstreams = 0;
    int totalAliases = 0;
    int activeAliases = 0;
    int totalRules = 0;
    int enabledRules = 0;
    int totalPlugins = 0;
    int recentErrors = 0;
    double avgLatency = 0;

    downstreams.whenData((list) => totalDownstreams = list.length);
    aliases.whenData((groups) {
      final allAliases = groups.expand((g) => g.options).toList();
      totalAliases = allAliases.length;
      activeAliases = allAliases.where((a) => a.isActive).length;
    });
    rules.whenData((list) {
      totalRules = list.length;
      enabledRules = list.where((r) => r.isEnabled).length;
    });
    plugins.whenData((list) => totalPlugins = list.length);

    final entries = logState.entries;
    if (entries.isNotEmpty) {
      recentErrors = entries
          .where((e) => e.status >= 400 || e.error != null)
          .length;
      avgLatency =
          entries.fold(0.0, (sum, e) => sum + e.duration) / entries.length;
    }

    final recentEntries = entries.take(5).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section: System Overview
          _sectionTitle(context, 'System Overview'),
          const SizedBox(height: 12),
          _metricsGrid(
            context,
            metrics: [
              _MetricCard(
                label: 'Downstreams',
                value: '$totalDownstreams',
                icon: Icons.swap_horiz_outlined,
                color: Colors.blue,
              ),
              _MetricCard(
                label: 'Aliases',
                value: '$totalAliases',
                subtitle: '$activeAliases active',
                icon: Icons.label_outline,
                color: Colors.purple,
              ),
              _MetricCard(
                label: 'Rules',
                value: '$totalRules',
                subtitle: '$enabledRules enabled',
                icon: Icons.tune_outlined,
                color: Colors.orange,
              ),
              _MetricCard(
                label: 'Plugins',
                value: '$totalPlugins',
                icon: Icons.extension_outlined,
                color: Colors.teal,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Section: Request Metrics
          _sectionTitle(context, 'Request Metrics'),
          const SizedBox(height: 12),
          _metricsGrid(
            context,
            metrics: [
              _MetricCard(
                label: 'Total Requests',
                value: '${entries.length}',
                icon: Icons.show_chart,
                color: Colors.green,
              ),
              _MetricCard(
                label: 'Error Rate',
                value: entries.isEmpty
                    ? '0%'
                    : '${(recentErrors / entries.length * 100).toStringAsFixed(1)}%',
                icon: Icons.warning_amber_outlined,
                color: recentErrors > 0 ? Colors.red : Colors.green,
              ),
              _MetricCard(
                label: 'Avg Latency',
                value: _formatDuration(avgLatency),
                icon: Icons.timer_outlined,
                color: avgLatency > 1.0 ? Colors.orange : Colors.blue,
              ),
              _MetricCard(
                label: 'Active Connections',
                value: connection.isConnected ? '1' : '0',
                icon: Icons.wifi,
                color: connection.isConnected ? Colors.green : Colors.red,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Section: Quick Actions
          _sectionTitle(context, 'Quick Actions'),
          const SizedBox(height: 12),
          _quickActions(context, ref),
          const SizedBox(height: 24),

          // Section: Recent Logs
          _sectionTitle(context, 'Recent Logs'),
          const SizedBox(height: 12),
          _recentLogs(context, recentEntries, ref),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: tresorAccent,
      ),
    );
  }

  Widget _metricsGrid(
    BuildContext context, {
    required List<_MetricCard> metrics,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 600 ? metrics.length : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.3,
          children: metrics.map((m) => _buildMetricCard(context, m)).toList(),
        );
      },
    );
  }

  Widget _buildMetricCard(BuildContext context, _MetricCard m) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: m.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(m.icon, color: m.color, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    m.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              m.value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: m.color,
              ),
            ),
            if (m.subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                m.subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _quickActions(BuildContext context, WidgetRef ref) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _QuickActionTile(
            label: 'Add Downstream',
            icon: Icons.add_circle_outline,
            color: Colors.blue,
            onTap: () => context.push('/downstreams/new'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickActionTile(
            label: 'Add Alias',
            icon: Icons.add_circle_outline,
            color: Colors.purple,
            onTap: () => context.push('/aliases/new'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickActionTile(
            label: 'Add Rule',
            icon: Icons.add_circle_outline,
            color: Colors.orange,
            onTap: () => context.push('/rules/new'),
          ),
        ),
      ],
    );
  }

  Widget _recentLogs(
    BuildContext context,
    List<LogEntry> entries,
    WidgetRef ref,
  ) {
    if (entries.isEmpty) {
      return const EmptyState(
        title: 'No recent logs',
        message: 'Logs will appear here when requests are processed',
        icon: Icons.article_outlined,
      );
    }

    return Card(
      child: Column(
        children: [
          // Header row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(
                        'Time',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Method',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: Text(
                    'Path',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 60,
                  child: Text(
                    'Status',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 60,
                  child: Text(
                    'Duration',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...entries.map((entry) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: _rowColor(entry),
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(
                      context,
                    ).colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text(
                          _formatTime(entry.timestamp),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontFamily: 'Consolas'),
                        ),
                        const SizedBox(width: 12),
                        _MethodBadge(method: entry.method),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 120,
                    child: Text(
                      entry.path,
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 60,
                    child: _StatusBadge(status: entry.status),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 60,
                    child: Text(
                      _formatDuration(entry.duration),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'Consolas',
                        color: entry.duration > 1.0 ? Colors.orange : null,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          // View all logs button
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextButton(
              onPressed: () => context.go('/logs'),
              child: Text(
                'View all logs',
                style: TextStyle(color: tresorAccent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _rowColor(LogEntry entry) {
    if (entry.error != null) return Colors.red.withValues(alpha: 0.1);
    if (entry.status >= 500) return Colors.red.withValues(alpha: 0.08);
    if (entry.status >= 400) return Colors.amber.withValues(alpha: 0.08);
    return Colors.green.withValues(alpha: 0.04);
  }

  String _formatTime(DateTime timestamp) {
    return '${timestamp.hour.toString().padLeft(2, '0')}:'
        '${timestamp.minute.toString().padLeft(2, '0')}:'
        '${timestamp.second.toString().padLeft(2, '0')}';
  }

  String _formatDuration(double seconds) {
    final ms = (seconds * 1000).round();
    if (ms < 1000) return '${ms}ms';
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }
}

/// Metric card data model.
class _MetricCard {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
  });
}

/// Quick action tile widget.
class _QuickActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 6),
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Method badge with color coding.
class _MethodBadge extends StatelessWidget {
  final String method;

  const _MethodBadge({required this.method});

  Color get _color {
    switch (method.toUpperCase()) {
      case 'GET':
        return Colors.green;
      case 'POST':
        return Colors.blue;
      case 'PUT':
        return Colors.orange;
      case 'DELETE':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        method,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: _color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Status badge with color coding.
class _StatusBadge extends StatelessWidget {
  final int status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status >= 500
        ? Colors.red
        : status >= 400
        ? Colors.amber
        : Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$status',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

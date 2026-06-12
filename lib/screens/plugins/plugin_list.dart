import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/plugin.dart';
import '../../providers/plugin_provider.dart';
import '../../widgets/empty_state.dart';

/// Phase 4 — Plugins Read-Only List screen.
///
/// Displays plugin ID, name, and description. No create/edit/delete actions
/// since plugins are managed by the server.
class PluginListScreen extends ConsumerStatefulWidget {
  const PluginListScreen({super.key});

  @override
  ConsumerState<PluginListScreen> createState() => _PluginListScreenState();
}

class _PluginListScreenState extends ConsumerState<PluginListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => ref.read(pluginsProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pluginsAsync = ref.watch(pluginsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plugins'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.read(pluginsProvider.notifier).refresh(),
          ),
        ],
      ),
      body: pluginsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => EmptyState(
          title: 'Error loading plugins',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (plugins) {
          if (plugins.isEmpty) {
            return const EmptyState(
              title: 'No plugins available',
              message: 'No plugins are currently installed or registered.',
              icon: Icons.extension_outlined,
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: plugins.length,
            separatorBuilder: (index, _) => const SizedBox(height: 12),
            findItemIndexCallback: (id) {
              final key = id as ValueKey<String>;
              return plugins.indexWhere((p) => p.id == key.value);
            },
            itemBuilder: (context, index) {
              final plugin = plugins[index];
              return _PluginCard(
                key: ValueKey(plugin.id),
                plugin: plugin,
                theme: theme,
              );
            },
          );
        },
      ),
    );
  }
}

/// Individual plugin card showing ID and description.
class _PluginCard extends StatelessWidget {
  final Plugin plugin;
  final ThemeData theme;

  const _PluginCard({super.key, required this.plugin, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Plugin ID row with icon
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: tresorAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.extension, color: tresorAccent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    plugin.id,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Description
            if (plugin.description.isNotEmpty) ...[
              Row(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      plugin.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

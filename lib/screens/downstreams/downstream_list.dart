import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../models/downstream.dart';
import '../../providers/downstream_provider.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';

/// Phase 2 — Downstreams List screen.
///
/// Displays all configured downstream LLM providers in a card-based layout.
/// Supports create, edit, and delete operations.
class DownstreamListScreen extends ConsumerStatefulWidget {
  const DownstreamListScreen({super.key});

  @override
  ConsumerState<DownstreamListScreen> createState() =>
      _DownstreamListScreenState();
}

class _DownstreamListScreenState extends ConsumerState<DownstreamListScreen> {
  @override
  void initState() {
    super.initState();
    // Load once, not on every build, to avoid infinite refresh loops
    Future.microtask(() => ref.read(downstreamsProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downstreamsAsync = ref.watch(downstreamsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downstreams'),
        actions: [
          // Refresh button
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.read(downstreamsProvider.notifier).refresh(),
          ),
        ],
      ),
      body: downstreamsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          title: 'Error loading downstreams',
          message: error.toString(),
          icon: Icons.error_outline,
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              title: 'No downstreams configured',
              message: 'Tap + to add your first downstream provider',
              icon: Icons.cloud_outlined,
            );
          }

          return _DownstreamCardList(downstreams: list, theme: theme);
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/downstreams/new'),
        tooltip: 'Add downstream',
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// Card-based list of downstreams.
class _DownstreamCardList extends StatelessWidget {
  final List<Downstream> downstreams;
  final ThemeData theme;

  const _DownstreamCardList({required this.downstreams, required this.theme});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: downstreams.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final ds = downstreams[index];
        return _DownstreamCard(downstream: ds, theme: theme);
      },
    );
  }
}

/// Individual downstream card.
class _DownstreamCard extends ConsumerWidget {
  final Downstream downstream;
  final ThemeData theme;

  const _DownstreamCard({required this.downstream, required this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      elevation: 1,
      child: InkWell(
        onTap: () =>
            context.push('/downstreams/${downstream.id}', extra: downstream),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Name row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      downstream.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  // Format badges
                  ..._buildFormatBadges(context, downstream.apiFormats),
                  const SizedBox(width: 8),
                ],
              ),
              const SizedBox(height: 8),

              // Base URL
              Row(
                children: [
                  Icon(
                    Icons.link,
                    size: 16,
                    color: theme.colorScheme.onSurface.withOpacity(0.5),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      downstream.baseUrl,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.7),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Model count
              Row(
                children: [
                  Icon(
                    Icons.model_training_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurface.withOpacity(0.5),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${downstream.outputModelIds.length} model${downstream.outputModelIds.length == 1 ? '' : 's'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.7),
                    ),
                  ),
                  const Spacer(),

                  // Action icons
                  // Edit
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: tresorAccent,
                    ),
                    tooltip: 'Edit',
                    onPressed: () => context.push(
                      '/downstreams/${downstream.id}',
                      extra: downstream,
                    ),
                  ),
                  // Delete
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: theme.colorScheme.error,
                    ),
                    tooltip: 'Delete',
                    onPressed: () => _handleDelete(context, ref),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFormatBadges(BuildContext context, List<String> formats) {
    if (formats.isEmpty) return const [];

    return formats.map((format) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Chip(
          label: Text(
            format,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _formatColor(format, Theme.of(context)),
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: _formatColor(
            format,
            Theme.of(context),
          ).withOpacity(0.1),
          visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
    }).toList();
  }

  Color _formatColor(String format, ThemeData theme) {
    switch (format.toLowerCase()) {
      case 'openai':
      case 'openai_responses':
        return const Color(0xFF000000);
      case 'anthropic':
        return const Color(0xFFd97757);
      default:
        return theme.colorScheme.primary;
    }
  }

  Future<void> _handleDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Downstream',
      message:
          'Are you sure you want to delete "${downstream.name}"? This action cannot be undone.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
      destructive: true,
    );

    if (!confirmed) return;

    try {
      await ref.read(downstreamsProvider.notifier).delete(downstream.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text('"${downstream.name}" deleted'),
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
            onRetry: () => _handleDelete(context, ref),
          ),
        );
      }
    }
  }
}

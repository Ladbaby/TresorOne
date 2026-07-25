import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../providers/local_mode_provider.dart';

/// Progress dialog shown when switching to local mode.
/// Handles binary download and daemon startup states.
/// Triggers the download automatically when shown; after download completes,
/// proceeds to start the daemon.
class LocalModeProgressDialog extends ConsumerWidget {
  final LocalModeNotifier localModeNotifier;

  const LocalModeProgressDialog({required this.localModeNotifier, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(localModeNotifierProvider);
    final theme = Theme.of(context);

    // Capture state values at build time to avoid race conditions in the
    // microtask closure (state could change between build and microtask execution).
    final hasBinary = state.hasBinary;
    final isDownloading = state.isDownloading;
    final isStarting = state.isStarting;
    final isRunning = state.isRunning;

    // Trigger download/start if not already in progress or done.
    // Deferred via [Future.microtask] to avoid "modifying a provider while
    // the widget tree was building" errors.
    if (!isDownloading && state.error == null && !isStarting && !isRunning) {
      Future.microtask(() {
        if (hasBinary)
          localModeNotifier.start();
        else
          localModeNotifier.download();
      });
    }

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        // Prevent dismissing during download/start
        if (didPop) return;
        if (state.isDownloading || state.isStarting) return;
        Navigator.of(context).pop();
      },
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Local Mode',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.accent,
                ),
              ),
              const SizedBox(height: 16),

              if (state.isDownloading) ...[
                Text(
                  'Downloading Tresor binary...',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: state.downloadProgress,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.3),
                  valueColor: AlwaysStoppedAnimation<Color>(context.accent),
                ),
                const SizedBox(height: 8),
                Text(
                  '${(state.downloadProgress * 100).toStringAsFixed(0)}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ] else if (state.isStarting) ...[
                const SizedBox(height: 16),
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(context.accent),
                ),
                const SizedBox(height: 16),
                Text('Starting Tresor...', style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Text(
                  'Waiting for daemon to become ready',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ] else if (state.isRunning) ...[
                const SizedBox(height: 16),
                Icon(Icons.check_circle, size: 48, color: Colors.green),
                const SizedBox(height: 12),
                Text(
                  'Tresor daemon started successfully',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.go('/downstreams');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: context.accent,
                    minimumSize: const Size(double.infinity, 44),
                  ),
                  child: const Text('Continue'),
                ),
              ] else if (state.error != null) ...[
                const SizedBox(height: 16),
                Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 12),
                Text(
                  _errorTitle(state),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  state.error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
                // Show process output if available
                if (state.processOutput != null &&
                    state.processOutput!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Process output:\n${state.processOutput}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                      maxLines: 5,
                      overflow: TextOverflow.fade,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          localModeNotifier.download();
                          if (context.mounted) {
                            _showDialog(context, localModeNotifier);
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: context.accent,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Retry'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Returns an appropriate error title based on the error message.
  static String _errorTitle(LocalModeState state) {
    if (state.error!.contains('health check timed out'))
      return 'Daemon failed to start';
    if (state.error!.contains('Download failed')) return 'Download failed';
    if (state.error!.contains('No available port'))
      return 'No available port found';
    if (state.error!.contains('binary not downloaded'))
      return 'Binary not found';
    return 'Failed to start local mode';
  }

  static void _showDialog(BuildContext context, LocalModeNotifier notifier) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => LocalModeProgressDialog(localModeNotifier: notifier),
    );
  }
}

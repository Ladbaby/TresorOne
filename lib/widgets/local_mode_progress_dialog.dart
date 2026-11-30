import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../providers/local_mode_provider.dart';
import '../core/fonts.dart';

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
                context.l10n.connectLocalMode,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.accent,
                ),
              ),
              const SizedBox(height: 16),

              if (state.isDownloading) ...[
                Text(
                  context.l10n.localModeDownloading,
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
                Text(
                  context.l10n.localModeStarting,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.localModeWaitingForDaemon,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ] else if (state.isRunning) ...[
                const SizedBox(height: 16),
                const Icon(Icons.check_circle, size: 48, color: Colors.green),
                const SizedBox(height: 12),
                Text(
                  context.l10n.localModeStartedSuccessfully,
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
                  child: Text(context.l10n.localModeContinue),
                ),
              ] else if (state.error != null) ...[
                const SizedBox(height: 16),
                Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 12),
                Text(
                  _errorTitle(state, context.l10n),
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
                      context.l10n.localModeProcessOutput(state.processOutput!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: monoFontFamily,
                        fontFamilyFallback: kMonoFontFamilyFallback,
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
                        child: Text(context.l10n.actionCancel),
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
                        child: Text(context.l10n.actionRetry),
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

  /// Returns an appropriate localized error title based on the error message.
  static String _errorTitle(LocalModeState state, AppLocalizations l10n) {
    if (state.error!.contains('health check timed out'))
      return l10n.localModeErrorDaemonFailedToStart;
    if (state.error!.contains('Download failed'))
      return l10n.localModeErrorDownloadFailed;
    if (state.error!.contains('No available port'))
      return l10n.localModeErrorNoAvailablePort;
    if (state.error!.contains('binary not downloaded'))
      return l10n.localModeErrorBinaryNotFound;
    return l10n.localModeErrorFailedToStart;
  }

  static void _showDialog(BuildContext context, LocalModeNotifier notifier) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => LocalModeProgressDialog(localModeNotifier: notifier),
    );
  }
}

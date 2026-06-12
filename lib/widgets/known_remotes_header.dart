import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/remote_config.dart';
import '../providers/api_client_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../services/auth_service.dart';
import 'connection_indicator.dart';

/// Tappable app header showing "TresorOne" + connection indicator.
///
/// When connected to a remote, tapping the header opens a dialog listing
/// known remotes for quick switching.
class KnownRemotesHeader extends ConsumerWidget {
  final double? iconSize;
  final EdgeInsets? padding;

  KnownRemotesHeader({
    super.key,
    this.iconSize,
    this.padding,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);

    final isRemote = connection.isConnected && !connection.config.isLocalMode;

    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tresorAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.security_outlined,
              size: iconSize ?? 20,
              color: tresorAccent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: isRemote
                    ? () => _showRemotesDialog(context, ref, connection)
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TresorOne',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: tresorAccent,
                      ),
                    ),
                    ConnectionIndicator(
                      host: connection.config.baseUrl,
                      isConnected: connection.isConnected,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showRemotesDialog(
    BuildContext context,
    WidgetRef ref,
    ConnectionState connection,
  ) {
    final remotesAsync = ref.read(remoteConnectionHistoryProvider);

    remotesAsync.when(
      data: (remotes) {
        if (!context.mounted) return;

        final currentEndpoint =
            connection.config.endpoint ?? connection.config.baseUrl;

        final otherRemotes =
            remotes.where((r) => r.endpoint != currentEndpoint).toList();

        if (otherRemotes.isEmpty) {
          // No other remotes to switch to — show a simple info dialog
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Known Remotes'),
              content: Text(
                'No other saved remotes.\n\n'
                'Connect to a remote and it will be saved for quick access.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return;
        }

        // Show a dialog listing the current remote + other known remotes
        showDialog(
          context: context,
          builder: (ctx) => _RemotesDialog(
            currentEndpoint: currentEndpoint,
            otherRemotes: otherRemotes,
            ref: ref,
          ),
        );
      },
      loading: () {},
      error: (e, st) {
        // If loading fails silently, don't show the dialog
      },
    );
  }

 }

/// Dialog listing known remotes for quick switching.
class _RemotesDialog extends StatelessWidget {
  final String currentEndpoint;
  final List<RemoteConfig> otherRemotes;
  final WidgetRef ref;

  const _RemotesDialog({
    required this.currentEndpoint,
    required this.otherRemotes,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_outlined, size: 22, color: tresorAccent),
          const SizedBox(width: 8),
          const Text('Known Remotes'),
        ],
      ),
      content: SizedBox(
        width: 400,
        height: 320,
        child: ListView(
          children: [
            // Current remote (disabled)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RemoteListTile(
                remote: RemoteConfig(
                  endpoint: currentEndpoint,
                  label: Uri.parse(currentEndpoint).host,
                ),
                isCurrent: true,
                theme: theme,
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 4),
            // Other remotes (tappable)
            ...otherRemotes.map((remote) => Padding(
                  key: ValueKey(remote.endpoint),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: _RemoteListTile(
                    remote: remote,
                    isCurrent: false,
                    theme: theme,
                    onTap: () => _handleRemoteTap(context, ref, remote),
                  ),
                )),
          ],
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: tresorAccent),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
      actionsPadding: const EdgeInsets.fromLTRB(0, 12, 24, 16),
    );
  }

  Future<void> _handleRemoteTap(
    BuildContext context,
    WidgetRef ref,
    RemoteConfig remote,
  ) async {
    // Pop the dialog immediately for responsive feel
    if (!context.mounted) return;
    Navigator.of(context).pop();

    // Perform the switch
    await _doSwitch(ref, context, remote);
  }

  Future<void> _doSwitch(
    WidgetRef ref,
    BuildContext context,
    RemoteConfig remote,
  ) async {
    final notifier = ref.read(connectionNotifierProvider.notifier);

    await notifier.connectRemote(
      endpoint: remote.endpoint,
      adminPassword: remote.adminPassword,
    );

    final conn = ref.read(connectionNotifierProvider);
    final client = ref.read(apiClientProvider);
    client.setBaseUrl(conn.config.baseUrl);

    if (remote.adminPassword != null && remote.adminPassword!.isNotEmpty) {
      try {
        final authService = AuthService(client);
        final token = await authService.login(remote.adminPassword!);
        await notifier.setToken(token);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to connect to ${remote.displayName}: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
        return;
      }
    }

    await ref
        .read(remoteConnectionHistoryProvider.notifier)
        .addOrUpdate(remote);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connected to ${remote.displayName}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}

/// List tile for a known remote in the dialog.
class _RemoteListTile extends StatelessWidget {
  final RemoteConfig remote;
  final bool isCurrent;
  final ThemeData theme;
  final VoidCallback? onTap;

  const _RemoteListTile({
    required this.remote,
    required this.isCurrent,
    required this.theme,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = !isCurrent;

    return InkWell(
      onTap: isEnabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? tresorAccent.withValues(alpha: 0.1)
              : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCurrent ? Icons.radio_button_checked : Icons.cloud_outlined,
              size: 20,
              color: isCurrent
                  ? tresorAccent
                  : theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    remote.displayName,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: isCurrent
                          ? tresorAccent
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    remote.endpoint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: 0.5),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isCurrent)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  'Current',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tresorAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

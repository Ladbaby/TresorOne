import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/remote_config.dart';
import '../providers/connection_provider.dart';
import '../providers/remote_connection_history_provider.dart';

/// Dialog for connecting to a remote Tresor daemon. Shows known
/// remotes for quick connect and a manual form for new endpoints.
/// Used both when switching modes (local → remote) and when the user
/// taps the sidebar header to manage connections.
class RemoteConnectDialog extends ConsumerStatefulWidget {
  const RemoteConnectDialog({super.key});

  @override
  RemoteConnectDialogState createState() => RemoteConnectDialogState();
}

class RemoteConnectDialogState extends ConsumerState<RemoteConnectDialog> {
  final _endpointController = TextEditingController(
    text: 'http://127.0.0.1:11510',
  );
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _endpointController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remotesAsync = ref.watch(remoteConnectionHistoryProvider);
    final connection = ref.watch(connectionNotifierProvider);
    final canDisconnect =
        connection.isConnected && !connection.config.isLocalMode;

    return AlertDialog(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_outlined, size: 22, color: context.accent),
          const SizedBox(width: 8),
          Text(context.l10n.widgetConnectToRemote),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Known remotes section
              remotesAsync.when(
                data: (remotes) {
                  if (remotes.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.l10n.widgetKnownRemotes,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...remotes.map(
                        (r) => Padding(
                          key: ValueKey(r.endpoint),
                          padding: const EdgeInsets.only(bottom: 2),
                          child: _RemoteConnectTile(
                            remote: r,
                            theme: theme,
                            onTap: () => _connectToRemote(r),
                            onDelete: _isLoading
                                ? null
                                : () => _removeRemote(r),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 12),
                    ],
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (e, st) => const SizedBox.shrink(),
              ),
              // Manual connection form
              Text(
                context.l10n.widgetNewConnection,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _endpointController,
                decoration: InputDecoration(
                  labelText: context.l10n.connectEndpointLabel,
                  hintText: context.l10n.connectEndpointHint,
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.language_outlined),
                  isDense: true,
                ),
                keyboardType: TextInputType.url,
                onFieldSubmitted: (_) async => await _connectRemote(),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: context.l10n.connectPasswordLabel,
                  hintText: context.l10n.connectPasswordHint,
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key_outlined),
                  isDense: true,
                ),
                onFieldSubmitted: (_) async => await _connectRemote(),
              ),
              const SizedBox(height: 8),
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    _errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _isLoading
                    ? null
                    : () async => await _connectRemote(),
                child: _isLoading
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(context.l10n.connectConnecting),
                        ],
                      )
                    : Text(context.l10n.connectConnect),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (canDisconnect)
          TextButton.icon(
            onPressed: _isLoading ? null : _disconnectToConnectScreen,
            icon: const Icon(Icons.logout),
            label: Text(context.l10n.widgetDisconnect),
          ),
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.actionCancel),
        ),
      ],
    );
  }

  Future<void> _removeRemote(RemoteConfig remote) async {
    await ref
        .read(remoteConnectionHistoryProvider.notifier)
        .remove(remote.endpoint);
  }

  Future<void> _disconnectToConnectScreen() async {
    await ref.read(connectionNotifierProvider.notifier).disconnect();
    if (!mounted) return;
    Navigator.of(context).pop();
    context.go('/connect');
  }

  Future<void> _connectRemote() async {
    final endpointText = _endpointController.text.trim();
    if (endpointText.isEmpty ||
        (!endpointText.startsWith('http://') &&
            !endpointText.startsWith('https://'))) {
      setState(() {
        _errorMessage = context.l10n.connectInvalidEndpoint;
      });
      return;
    }

    final password = _passwordController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectAndLogin(
            endpoint: endpointText,
            adminPassword: password.isEmpty ? null : password,
          );

      setState(() => _isLoading = false);

      if (mounted) {
        Navigator.of(context).pop();
        // Navigate to dashboard
        context.go('/downstreams');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _connectToRemote(RemoteConfig remote) async {
    final password = remote.adminPassword;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(connectionNotifierProvider.notifier)
          .connectAndLogin(endpoint: remote.endpoint, adminPassword: password);

      setState(() => _isLoading = false);

      if (mounted) {
        Navigator.of(context).pop();
        context.go('/downstreams');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }
}

/// List tile for a known remote in the connection dialog.
class _RemoteConnectTile extends StatelessWidget {
  final RemoteConfig remote;
  final ThemeData theme;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _RemoteConnectTile({
    required this.remote,
    required this.theme,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.3,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 18,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    remote.displayName,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    remote.endpoint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
              tooltip: context.l10n.widgetRemoveRemote,
              visualDensity: VisualDensity.compact,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

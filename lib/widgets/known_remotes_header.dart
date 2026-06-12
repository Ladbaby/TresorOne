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
/// When connected to a remote, tapping the header opens a popup menu of
/// known remotes for quick switching.
class KnownRemotesHeader extends ConsumerWidget {
  final double? iconSize;
  final EdgeInsets? padding;

  KnownRemotesHeader({
    super.key,
    this.iconSize,
    this.padding,
  });

  // GlobalKey for computing popup position
  final GlobalKey _headerKey = GlobalKey();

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
                key: _headerKey,
                borderRadius: BorderRadius.circular(8),
                onTap: isRemote
                    ? () => _showRemotesMenu(context, ref, connection)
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

  void _showRemotesMenu(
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
          // No other remotes to switch to
          return;
        }

        final menuItems = otherRemotes.map((remote) {
          return PopupMenuItem<RemoteConfig>(
            value: remote,
            child: _RemoteMenuItem(
              remote: remote,
              theme: Theme.of(context),
            ),
          );
        }).toList();

        showMenu<RemoteConfig>(
          context: context,
          positionBuilder: (BuildContext ctx, BoxConstraints constraints) {
            final renderBox = _headerKey.currentContext!.findRenderObject()!
                as RenderBox;
            final globalPos = renderBox.localToGlobal(Offset.zero);
            final rect = Rect.fromLTWH(
              globalPos.dx,
              globalPos.dy,
              renderBox.size.width,
              renderBox.size.height,
            );
            return RelativeRect.fromRect(
              rect,
              Rect.fromLTWH(
                0,
                0,
                MediaQuery.of(ctx).size.width,
                MediaQuery.of(ctx).size.height,
              ),
            );
          },
          items: menuItems,
        ).then((selected) {
          if (selected != null && context.mounted) {
            _switchToRemote(context, ref, selected);
          }
        });
      },
      loading: () {},
      error: (e, st) {
        // If loading fails silently, don't show the menu
      },
    );
  }

  Future<void> _switchToRemote(
    BuildContext context,
    WidgetRef ref,
    RemoteConfig remote,
  ) async {
    final notifier = ref.read(connectionNotifierProvider.notifier);

    // Set the new connection config
    await notifier.connectRemote(
      endpoint: remote.endpoint,
      adminPassword: remote.adminPassword,
    );

    // Update API client base URL
    final conn = ref.read(connectionNotifierProvider);
    final client = ref.read(apiClientProvider);
    client.setBaseUrl(conn.config.baseUrl);

    // Attempt login if password provided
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

    // Update last_connected timestamp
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

/// Menu item for a known remote in the popup.
class _RemoteMenuItem extends StatelessWidget {
  final RemoteConfig remote;
  final ThemeData theme;

  const _RemoteMenuItem({required this.remote, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.cloud_outlined,
          size: 20,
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
      ],
    );
  }
}

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../providers/connection_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../widgets/connection_indicator.dart';
import '../widgets/remote_connect_dialog.dart';

/// Tappable app header showing "TresorOne" + connection indicator.
///
/// When connected to a remote, tapping the header opens the unified
/// connection dialog (known remotes + manual entry form).
class KnownRemotesHeader extends ConsumerWidget {
  final double? iconSize;
  final EdgeInsets? padding;

  KnownRemotesHeader({super.key, this.iconSize, this.padding});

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
              color: context.accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Image.asset(
              'assets/images/logo_TresorOne.png',
              width: iconSize ?? 20,
              height: iconSize ?? 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: isRemote ? () => _showRemotesDialog(context, ref) : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.appTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.accent,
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

  void _showRemotesDialog(BuildContext context, WidgetRef ref) {
    // Ensure history is loaded so the Known Remotes section can render.
    ref.read(remoteConnectionHistoryProvider.notifier).load();

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const RemoteConnectDialog(),
    );
  }
}

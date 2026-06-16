import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../models/remote_config.dart';
import '../providers/api_client_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../services/auth_service.dart';
import '../widgets/connection_indicator.dart';
import '../widgets/known_remotes_header.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/local_mode_progress_dialog.dart';

/// Navigation tab for the dashboard shell.
enum DashboardTab {
  home('Home', Icons.dashboard_outlined),
  downstreams('Downstreams', Icons.swap_horiz_outlined),
  aliases('Aliases', Icons.label_outline),
  rules('Rules', Icons.tune_outlined),
  plugins('Plugins', Icons.extension_outlined),
  logs('Logs', Icons.list_alt_outlined),
  settings('Settings', Icons.settings_outlined),
  about('About', Icons.info_outline);

  const DashboardTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Mobile primary tabs shown in bottom nav.
const List<DashboardTab> _mobilePrimaryTabs = [
  DashboardTab.home,
  DashboardTab.downstreams,
  DashboardTab.aliases,
  DashboardTab.rules,
  DashboardTab.logs,
];

/// Mobile secondary tabs accessed via overflow menu.
const List<DashboardTab> _mobileSecondaryTabs = [
  DashboardTab.plugins,
  DashboardTab.settings,
  DashboardTab.about,
];

/// Main dashboard shell widget with responsive navigation.
///
/// Plain StatefulWidget (NOT ConsumerWidget) — only handles layout switching
/// via LayoutBuilder. GlobalKey on each layout preserves State across rebuilds
/// so the navigationShell's Navigators are never destroyed.
class DashboardScreen extends StatefulWidget {
  final StatefulNavigationShell? navigationShell;

  // Static GlobalKeys survive widget recreation (e.g., when TresorApp
  // rebuilds due to themeModeProvider changes, creating a new MaterialApp
  // and new DashboardScreen instances). Static keys ensure Flutter matches
  // the new layout widgets to existing elements, preserving State.
  static final _desktopKey = GlobalKey();
  static final _tabletKey = GlobalKey();
  static final _mobileKey = GlobalKey();

  DashboardScreen({required this.navigationShell, super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          return _DashboardDesktopLayout(
            key: DashboardScreen._desktopKey,
            navigationShell: widget.navigationShell,
          );
        } else if (constraints.maxWidth >= 600) {
          return _DashboardTabletLayout(
            key: DashboardScreen._tabletKey,
            navigationShell: widget.navigationShell,
          );
        } else {
          return _DashboardMobileLayout(
            key: DashboardScreen._mobileKey,
            navigationShell: widget.navigationShell,
          );
        }
      },
    );
  }
}

/// Lightweight reconnect banner.
class _ReconnectBanner extends ConsumerWidget {
  const _ReconnectBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionNotifierProvider);

    if (connection.isConnected) return const SizedBox.shrink();

    return MaterialBanner(
      backgroundColor: Theme.of(context).colorScheme.errorContainer,
      elevation: 0,
      content: Row(
        children: [
          const Icon(Icons.wifi_off, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Connection lost. Tap to reconnect.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final success = await ref
                .read(connectionNotifierProvider.notifier)
                .tryReconnect();
            if (!success && context.mounted) {
              context.pushReplacement('/connect');
            }
          },
          child: Text('Reconnect', style: TextStyle(color: tresorAccent)),
        ),
        TextButton(
          onPressed: () =>
              ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
          child: Text(
            'Dismiss',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}

/// Build the sidebar navigation.
Widget _buildSidebar(
  BuildContext context,
  WidgetRef ref,
  ConnectionState connection,
  LocalModeState localMode,
  int currentIndex,
  StatefulNavigationShell? navigationShell,
) {
  final theme = Theme.of(context);

  return SizedBox(
    width: 240,
    child: Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
      child: Column(
        children: [
          KnownRemotesHeader(),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              children: DashboardTab.values.map((tab) {
                final index = DashboardTab.values.indexOf(tab);
                final isSelected = index == currentIndex;

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? tresorAccent.withValues(alpha: 0.12)
                          : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListTile(
                      leading: Icon(
                        tab.icon,
                        color: isSelected
                            ? tresorAccent
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                        size: 22,
                      ),
                      title: Text(
                        tab.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isSelected
                              ? tresorAccent
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      onTap: () {
                        navigationShell?.goBranch(index);
                      },
                      horizontalTitleGap: 12,
                      minTileHeight: 44,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),
          _buildModeToggle(context, ref, connection, localMode),
        ],
      ),
    ),
  );
}

/// Build the mode toggle footer.
Widget _buildModeToggle(
  BuildContext context,
  WidgetRef ref,
  ConnectionState connection,
  LocalModeState localMode,
) {
  final theme = Theme.of(context);
  final isLocalMode = connection.config.isLocalMode;

  return Padding(
    padding: const EdgeInsets.all(12.0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Mode',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: !isLocalMode
                    ? tresorAccent.withValues(alpha: 0.15)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.08,
                      ),
                foregroundColor: !isLocalMode
                    ? tresorAccent
                    : theme.colorScheme.onSurface,
                side: BorderSide(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                minimumSize: const Size(80, 32),
              ),
              onPressed: () => _switchToRemote(context, ref, connection),
              child: const Text(
                'Remote',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 1),
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: isLocalMode
                    ? tresorAccent.withValues(alpha: 0.15)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.08,
                      ),
                foregroundColor: isLocalMode
                    ? tresorAccent
                    : theme.colorScheme.onSurface,
                side: BorderSide(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                minimumSize: const Size(80, 32),
              ),
              onPressed: () => _switchToLocal(context, ref, localMode),
              child: const Text(
                'Local',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Future<void> _switchToRemote(
  BuildContext context,
  WidgetRef ref,
  ConnectionState connection,
) async {
  // Capture the root Navigator context before any async work.
  // The [context] parameter is from the build method and becomes unmounted
  // after provider state changes trigger widget rebuilds.
  // The root Navigator context persists across widget rebuilds because it's
  // owned by go_router at the app level, not by the dashboard widget.
  final stableContext = Navigator.of(context, rootNavigator: true).context;

  // Read live state from providers — the [connection] parameter is captured
  // in the onPressed closure at build time and may be stale.
  final liveConnection = ref.read(connectionNotifierProvider);
  final liveLocalMode = ref.read(localModeNotifierProvider);

  // If already in remote mode (disconnected or connected), just show the
  // connection dialog without stopping anything.
  if (!liveConnection.config.isLocalMode) {
    if (liveConnection.isConnected) {
      final confirmed = await showConfirmDialog(
        context: stableContext,
        title: 'Switch Remote Connection',
        message: 'This will disconnect from the current remote. Are you sure?',
        confirmText: 'Switch',
        cancelText: 'Cancel',
        destructive: true,
      );
      if (!confirmed) return;

      await ref.read(connectionNotifierProvider.notifier).disconnect();
    }
    if (stableContext.mounted) {
      _showRemoteConnectDialog(stableContext, ref);
    }
    return;
  }

  // Switching from local mode — confirm first
  final confirmed = await showConfirmDialog(
    context: stableContext,
    title: 'Switch to Remote Mode',
    message: 'This will stop the local Tresor daemon. Are you sure?',
    confirmText: 'Switch',
    cancelText: 'Cancel',
    destructive: true,
  );
  if (!confirmed) return;

  // Stop the daemon process without disconnecting the connection provider.
  // The remote connect dialog will handle setting up the new connection.
  if (liveLocalMode.isRunning) {
    await ref.read(localModeNotifierProvider.notifier).stopDaemon();
  }

  // Set a clean remote-mode default config (disconnected).
  await ref.read(connectionNotifierProvider.notifier).switchToRemote();

  if (stableContext.mounted) {
    _showRemoteConnectDialog(stableContext, ref);
  }
}

void _showRemoteConnectDialog(BuildContext context, WidgetRef ref) {
  // Load remotes if not already loaded
  ref.read(remoteConnectionHistoryProvider.notifier).load();

  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => const _RemoteConnectDialog(),
  );
}

/// Dialog for connecting to a remote Tresor daemon from the dashboard.
/// Shows known remotes for quick connect and a manual form for new endpoints.
class _RemoteConnectDialog extends ConsumerStatefulWidget {
  const _RemoteConnectDialog();

  @override
  _RemoteConnectDialogState createState() => _RemoteConnectDialogState();
}

class _RemoteConnectDialogState extends ConsumerState<_RemoteConnectDialog> {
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

    return AlertDialog(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_outlined, size: 22, color: tresorAccent),
          const SizedBox(width: 8),
          const Text('Connect to Remote'),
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
                        'Known Remotes',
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
                'New Connection',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _endpointController,
                decoration: const InputDecoration(
                  labelText: 'Endpoint',
                  hintText: 'http://127.0.0.1:11510',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.language_outlined),
                  isDense: true,
                ),
                keyboardType: TextInputType.url,
                onFieldSubmitted: (_) async => await _connectRemote(),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  hintText: 'Optional unless required by server',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.key_outlined),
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
                          const Text('Connecting…'),
                        ],
                      )
                    : const Text('Connect'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Future<void> _connectRemote() async {
    final endpointText = _endpointController.text.trim();
    if (endpointText.isEmpty ||
        (!endpointText.startsWith('http://') &&
            !endpointText.startsWith('https://'))) {
      setState(() {
        _errorMessage = 'Enter a valid endpoint (e.g. http://host:port)';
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
          .connectRemote(
            endpoint: endpointText,
            adminPassword: password.isEmpty ? null : password,
          );

      final conn = ref.read(connectionNotifierProvider);
      final client = ref.read(apiClientProvider);
      client.setBaseUrl(conn.config.baseUrl);

      if (password.isNotEmpty) {
        final authService = AuthService(client);
        final token = await authService.login(password);
        await ref.read(connectionNotifierProvider.notifier).setToken(token);
      }

      final remote = RemoteConfig(
        endpoint: endpointText,
        adminPassword: password.isEmpty ? null : password,
      );
      await ref
          .read(remoteConnectionHistoryProvider.notifier)
          .addOrUpdate(remote);

      setState(() => _isLoading = false);

      if (mounted) {
        Navigator.of(context).pop();
        // Navigate to dashboard home
        context.go('/home');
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
          .connectRemote(endpoint: remote.endpoint, adminPassword: password);

      final conn = ref.read(connectionNotifierProvider);
      final client = ref.read(apiClientProvider);
      client.setBaseUrl(conn.config.baseUrl);

      if (password != null && password.isNotEmpty) {
        final authService = AuthService(client);
        final token = await authService.login(password);
        await ref.read(connectionNotifierProvider.notifier).setToken(token);
      }

      await ref
          .read(remoteConnectionHistoryProvider.notifier)
          .addOrUpdate(remote);

      setState(() => _isLoading = false);

      if (mounted) {
        Navigator.of(context).pop();
        context.go('/home');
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

  const _RemoteConnectTile({
    required this.remote,
    required this.theme,
    required this.onTap,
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
          ],
        ),
      ),
    );
  }
}

Future<void> _switchToLocal(
  BuildContext context,
  WidgetRef ref,
  LocalModeState localMode,
) async {
  final notifier = ref.read(localModeNotifierProvider.notifier);
  // Read live state — the parameters may be stale
  final liveConnection = ref.read(connectionNotifierProvider);
  final liveLocalMode = ref.read(localModeNotifierProvider);

  // Already in local mode
  if (liveConnection.config.isLocalMode) {
    if (liveLocalMode.isRunning) {
      // Daemon is already running — nothing to do
      return;
    }
    // Daemon is not running — start it
    if (!context.mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return LocalModeProgressDialog(localModeNotifier: notifier);
      },
    );
    return;
  }

  // Switching from remote mode — confirm first
  final confirmed = await showConfirmDialog(
    context: context,
    title: 'Switch to Local Mode',
    message:
        'This will disconnect from the current remote and start a local Tresor daemon. Are you sure?',
    confirmText: 'Switch',
    cancelText: 'Cancel',
    destructive: true,
  );
  if (!confirmed) return;

  // Disconnect from current remote if connected
  if (liveConnection.isConnected) {
    await ref.read(connectionNotifierProvider.notifier).disconnect();
  }

  if (!context.mounted) return;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return LocalModeProgressDialog(localModeNotifier: notifier);
    },
  );
}

/// Build the mobile mode toggle.
Widget _buildMobileModeToggle(
  BuildContext context,
  WidgetRef ref,
  ConnectionState connection,
  LocalModeState localMode,
) {
  final isLocalMode = connection.config.isLocalMode;
  return PopupMenuButton<String>(
    icon: Icon(
      isLocalMode ? Icons.storage : Icons.cloud_outlined,
      size: 20,
      color: isLocalMode ? tresorAccent : null,
    ),
    tooltip: isLocalMode ? 'Local mode' : 'Remote mode',
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'remote', child: Text('Remote')),
      const PopupMenuItem(value: 'local', child: Text('Local')),
    ],
    onSelected: (value) {
      if (value == 'remote') {
        _switchToRemote(context, ref, connection);
      } else {
        _switchToLocal(context, ref, localMode);
      }
    },
  );
}

/// Desktop layout: persistent sidebar + navigationShell content.
/// ConsumerStatefulWidget with GlobalKey — State survives provider rebuilds,
/// keeping the navigationShell element (and its Navigators) intact.
class _DashboardDesktopLayout extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  _DashboardDesktopLayout({required this.navigationShell, super.key});

  @override
  ConsumerState<_DashboardDesktopLayout> createState() =>
      _DashboardDesktopLayoutState();
}

class _DashboardDesktopLayoutState
    extends ConsumerState<_DashboardDesktopLayout> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);

    return Scaffold(
      body: Column(
        children: [
          const _ReconnectBanner(),
          Expanded(
            child: Row(
              children: [
                _buildSidebar(
                  context,
                  ref,
                  connection,
                  localMode,
                  widget.navigationShell!.currentIndex,
                  widget.navigationShell,
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(vertical: 16),
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                ),
                if (widget.navigationShell != null)
                  Expanded(child: widget.navigationShell!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tablet layout: collapsible sidebar + navigationShell content.
class _DashboardTabletLayout extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  _DashboardTabletLayout({required this.navigationShell, super.key});

  @override
  ConsumerState<_DashboardTabletLayout> createState() =>
      _DashboardTabletLayoutState();
}

class _DashboardTabletLayoutState
    extends ConsumerState<_DashboardTabletLayout> {
  bool _sidebarOpen = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);
    final currentIndex = widget.navigationShell!.currentIndex;
    final activeTab = DashboardTab.values[currentIndex];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => setState(() => _sidebarOpen = !_sidebarOpen),
        ),
        title: Text(
          activeTab.label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: tresorAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          ConnectionIndicator(
            host: connection.config.baseUrl,
            isConnected: connection.isConnected,
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          const _ReconnectBanner(),
          Expanded(
            child: Row(
              children: [
                if (_sidebarOpen) ...[
                  _buildSidebar(
                    context,
                    ref,
                    connection,
                    localMode,
                    currentIndex,
                    widget.navigationShell,
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(vertical: 16),
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.3,
                    ),
                  ),
                ],
                if (widget.navigationShell != null)
                  Expanded(child: widget.navigationShell!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile layout: bottom nav + navigationShell content.
class _DashboardMobileLayout extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  _DashboardMobileLayout({required this.navigationShell, super.key});

  @override
  ConsumerState<_DashboardMobileLayout> createState() =>
      _DashboardMobileLayoutState();
}

class _DashboardMobileLayoutState
    extends ConsumerState<_DashboardMobileLayout> {
  int _currentIndex = 0;

  void _onTabChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    widget.navigationShell?.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);
    final activeTab = _mobilePrimaryTabs[_currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          activeTab.label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: tresorAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          ConnectionIndicator(
            host: connection.config.baseUrl,
            isConnected: connection.isConnected,
          ),
          const SizedBox(width: 8),
          _buildMobileModeToggle(context, ref, connection, localMode),
          PopupMenuButton<DashboardTab>(
            icon: const Icon(Icons.more_vert),
            itemBuilder: (_) => _mobileSecondaryTabs.map((tab) {
              return PopupMenuItem(
                value: tab,
                child: Row(
                  children: [
                    Icon(tab.icon, size: 20, color: tresorAccent),
                    const SizedBox(width: 8),
                    Text(tab.label),
                  ],
                ),
              );
            }).toList(),
            onSelected: (tab) {
              final index = DashboardTab.values.indexOf(tab);
              _onTabChanged(index);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          const _ReconnectBanner(),
          if (widget.navigationShell != null)
            Expanded(child: widget.navigationShell!),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabChanged,
        indicatorColor: tresorAccent.withValues(alpha: 0.15),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: _mobilePrimaryTabs.map((tab) {
          return NavigationDestination(
            icon: Icon(
              tab.icon,
              color: _mobilePrimaryTabs.indexOf(tab) == _currentIndex
                  ? tresorAccent
                  : null,
            ),
            label: tab.label,
          );
        }).toList(),
      ),
    );
  }
}

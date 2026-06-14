import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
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
          onPressed: () {
            ref.read(connectionNotifierProvider.notifier).disconnect();
            if (context.mounted) {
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
        ToggleButtons(
          borderRadius: BorderRadius.circular(8),
          selectedColor: tresorAccent,
          fillColor: tresorAccent.withValues(alpha: 0.1),
          constraints: const BoxConstraints(minWidth: 80, minHeight: 32),
          isSelected: [!isLocalMode, isLocalMode],
          onPressed: (index) {
            if (index == 0) {
              _switchToRemote(context, ref);
            } else {
              _switchToLocal(context, ref, localMode);
            }
          },
          children: const [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Remote',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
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

Future<void> _switchToRemote(BuildContext context, WidgetRef ref) async {
  final confirmed = await showConfirmDialog(
    context: context,
    title: 'Switch to Remote Mode',
    message: 'This will stop the local Tresor daemon. Are you sure?',
    confirmText: 'Switch',
    cancelText: 'Cancel',
    destructive: true,
  );
  if (!confirmed) return;

  await ref.read(localModeNotifierProvider.notifier).stop();
  await ref.read(connectionNotifierProvider.notifier).switchToRemote();
  if (context.mounted) {
    context.go('/connect');
  }
}

Future<void> _switchToLocal(
  BuildContext context,
  WidgetRef ref,
  LocalModeState localMode,
) async {
  final notifier = ref.read(localModeNotifierProvider.notifier);

  if (localMode.isRunning) {
    await notifier.start();
    return;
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
        _switchToRemote(context, ref);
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

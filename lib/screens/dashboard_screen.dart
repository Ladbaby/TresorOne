import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../widgets/connection_indicator.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/local_mode_progress_dialog.dart';
import 'about/about_screen.dart';
import 'dashboard_home.dart';
import 'downstreams/downstream_list.dart';
import 'aliases/alias_list.dart';
import 'rules/rule_list.dart';
import 'plugins/plugin_list.dart';
import 'logs/log_viewer.dart';
import 'settings/settings_screen.dart';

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

/// Main dashboard shell widget with responsive navigation.
///
/// Layout breakpoints:
/// - Desktop (>800px): persistent sidebar (240px) + content area
/// - Tablet (600-800px): collapsible sidebar via hamburger menu
/// - Mobile (<600px): bottom navigation bar with 5 primary tabs
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          return _DashboardDesktopLayout(currentIndex: 0, onTabChanged: (_) {});
        } else if (constraints.maxWidth >= 600) {
          return _DashboardTabletLayout(currentIndex: 0, onTabChanged: (_) {});
        } else {
          return _DashboardMobileLayout(currentIndex: 0, onTabChanged: (_) {});
        }
      },
    );
  }
}

/// Persistent reconnect banner shown when connection is lost.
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

/// Desktop layout: persistent sidebar (240px) + scrollable content area.
class _DashboardDesktopLayout extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const _DashboardDesktopLayout({
    required this.currentIndex,
    required this.onTabChanged,
  });

  @override
  ConsumerState<_DashboardDesktopLayout> createState() =>
      _DashboardDesktopLayoutState();
}

class _DashboardDesktopLayoutState
    extends ConsumerState<_DashboardDesktopLayout> {
  static const double _sidebarWidth = 240;

  int _currentIndex = 0;

  @override
  void didUpdateWidget(_DashboardDesktopLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    _currentIndex = widget.currentIndex;
  }

  void _onTabChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    widget.onTabChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);

    return Scaffold(
      body: Column(
        children: [
          // Reconnect banner (shown when disconnected)
          _ReconnectBanner(),
          // Main content
          Expanded(
            child: Row(
              children: [
                // Persistent sidebar
                _buildSidebar(
                  context,
                  ref,
                  _currentIndex,
                  _onTabChanged,
                  connection,
                  localMode,
                  collapsible: false,
                ),
                // Vertical divider
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(vertical: 16),
                  color: theme.colorScheme.surfaceContainerHighest.withOpacity(
                    0.3,
                  ),
                ),
                // Content area
                Expanded(child: _buildContentArea(context, ref, _currentIndex)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    WidgetRef ref,
    int currentIndex,
    ValueChanged<int> onTabChanged,
    ConnectionState connection,
    LocalModeState localMode, {
    bool collapsible = false,
  }) {
    final theme = Theme.of(context);

    return SizedBox(
      width: _sidebarWidth,
      child: Container(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.15),
        child: Column(
          children: [
            // App header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tresorAccent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.security_outlined,
                      size: 20,
                      color: tresorAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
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
                ],
              ),
            ),
            const Divider(height: 1),

            // Navigation tabs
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
                            ? tresorAccent.withOpacity(0.12)
                            : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListTile(
                        leading: Icon(
                          tab.icon,
                          color: isSelected
                              ? tresorAccent
                              : theme.colorScheme.onSurface.withOpacity(0.6),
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
                        onTap: () => onTabChanged(index),
                        horizontalTitleGap: 12,
                        minTileHeight: 44,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            const Divider(height: 1),

            // Footer: mode toggle
            _buildModeToggle(context, ref, connection, localMode),
          ],
        ),
      ),
    );
  }

  Widget _buildContentArea(
    BuildContext context,
    WidgetRef ref,
    int currentIndex,
  ) {
    return IndexedStack(index: currentIndex, children: _buildTabContents(ref));
  }

  List<Widget> _buildTabContents(WidgetRef ref) {
    return DashboardTab.values.map((t) {
      return _buildTabContent(t, ref);
    }).toList();
  }

  Widget _buildTabContent(DashboardTab tab, WidgetRef ref) {
    switch (tab) {
      case DashboardTab.home:
        return const DashboardHome();
      case DashboardTab.downstreams:
        return const DownstreamListScreen();
      case DashboardTab.aliases:
        return const AliasListScreen();
      case DashboardTab.rules:
        return const RuleListScreen();
      case DashboardTab.plugins:
        return const PluginListScreen();
      case DashboardTab.logs:
        return const LogViewer();
      case DashboardTab.settings:
        return const SettingsScreen();
      case DashboardTab.about:
        return const AboutScreen();
    }
  }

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

    ref.read(localModeNotifierProvider.notifier).stop();
    ref.read(connectionNotifierProvider.notifier).switchToRemote();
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

    // Show dialog — it triggers download on build and auto-starts after
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return LocalModeProgressDialog(localModeNotifier: notifier);
      },
    );
  }
}

/// Tablet layout
class _DashboardTabletLayout extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const _DashboardTabletLayout({
    required this.currentIndex,
    required this.onTabChanged,
  });

  @override
  ConsumerState<_DashboardTabletLayout> createState() =>
      _DashboardTabletLayoutState();
}

class _DashboardTabletLayoutState
    extends ConsumerState<_DashboardTabletLayout> {
  bool _sidebarOpen = true;
  int _currentIndex = 0;

  @override
  void didUpdateWidget(_DashboardTabletLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    _currentIndex = widget.currentIndex;
  }

  void _onTabChanged(int index) {
    setState(() {
      _currentIndex = index;
      _sidebarOpen = false;
    });
    widget.onTabChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);
    final activeTab = DashboardTab.values[_currentIndex];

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
          // Reconnect banner
          _ReconnectBanner(),
          Expanded(
            child: Row(
              children: [
                if (_sidebarOpen) ...[
                  _buildSidebar(
                    context,
                    ref,
                    _currentIndex,
                    _onTabChanged,
                    connection,
                    localMode,
                    collapsible: true,
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(vertical: 16),
                    color: theme.colorScheme.surfaceContainerHighest
                        .withOpacity(0.3),
                  ),
                ],
                Expanded(child: _buildContentArea(context, ref, _currentIndex)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    WidgetRef ref,
    int currentIndex,
    ValueChanged<int> onTabChanged,
    ConnectionState connection,
    LocalModeState localMode, {
    bool collapsible = false,
  }) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 240,
      child: Container(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.15),
        child: Column(
          children: [
            // App header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tresorAccent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.security_outlined,
                      size: 20,
                      color: tresorAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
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
                ],
              ),
            ),
            const Divider(height: 1),

            // Navigation tabs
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
                            ? tresorAccent.withOpacity(0.12)
                            : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListTile(
                        leading: Icon(
                          tab.icon,
                          color: isSelected
                              ? tresorAccent
                              : theme.colorScheme.onSurface.withOpacity(0.6),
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
                        onTap: () => onTabChanged(index),
                        horizontalTitleGap: 12,
                        minTileHeight: 44,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            const Divider(height: 1),

            // Footer: mode toggle
            _buildModeToggle(context, ref, connection, localMode),
          ],
        ),
      ),
    );
  }

  Widget _buildContentArea(
    BuildContext context,
    WidgetRef ref,
    int currentIndex,
  ) {
    return IndexedStack(index: currentIndex, children: _buildTabContents(ref));
  }

  List<Widget> _buildTabContents(WidgetRef ref) {
    return DashboardTab.values.map((t) {
      return _buildTabContent(t, ref);
    }).toList();
  }

  Widget _buildTabContent(DashboardTab tab, WidgetRef ref) {
    switch (tab) {
      case DashboardTab.home:
        return const DashboardHome();
      case DashboardTab.downstreams:
        return const DownstreamListScreen();
      case DashboardTab.aliases:
        return const AliasListScreen();
      case DashboardTab.rules:
        return const RuleListScreen();
      case DashboardTab.plugins:
        return const PluginListScreen();
      case DashboardTab.logs:
        return const LogViewer();
      case DashboardTab.settings:
        return const SettingsScreen();
      case DashboardTab.about:
        return const AboutScreen();
    }
  }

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

    ref.read(localModeNotifierProvider.notifier).stop();
    ref.read(connectionNotifierProvider.notifier).switchToRemote();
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

    // Show dialog — it triggers download on build and auto-starts after
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return LocalModeProgressDialog(localModeNotifier: notifier);
      },
    );
  }
}

/// Mobile layout: bottom navigation bar with 5 primary tabs.
/// Detail views (edit forms) are pushed as separate pages via go_router.
class _DashboardMobileLayout extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const _DashboardMobileLayout({
    required this.currentIndex,
    required this.onTabChanged,
  });

  @override
  ConsumerState<_DashboardMobileLayout> createState() =>
      _DashboardMobileLayoutState();
}

class _DashboardMobileLayoutState
    extends ConsumerState<_DashboardMobileLayout> {
  int _currentIndex = 0;

  // Primary tabs shown in bottom nav (most used)
  static const List<DashboardTab> _primaryTabs = [
    DashboardTab.home,
    DashboardTab.downstreams,
    DashboardTab.aliases,
    DashboardTab.rules,
    DashboardTab.logs,
  ];

  // Secondary tabs accessed via overflow menu
  static const List<DashboardTab> _secondaryTabs = [
    DashboardTab.plugins,
    DashboardTab.settings,
    DashboardTab.about,
  ];

  @override
  void didUpdateWidget(_DashboardMobileLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    _currentIndex = widget.currentIndex;
  }

  void _onTabChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    widget.onTabChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);
    final activeTab = _primaryTabs[_currentIndex];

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
          // Mode toggle
          _buildMobileModeToggle(context, ref, connection, localMode),
          // Overflow menu for secondary tabs
          PopupMenuButton<DashboardTab>(
            icon: const Icon(Icons.more_vert),
            itemBuilder: (_) => _secondaryTabs.map((tab) {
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
          // Reconnect banner
          _ReconnectBanner(),
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: _primaryTabs.map((t) {
                return _buildTabContent(t, ref);
              }).toList(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabChanged,
        indicatorColor: tresorAccent.withOpacity(0.15),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: _primaryTabs.map((tab) {
          return NavigationDestination(
            icon: Icon(
              tab.icon,
              color: _primaryTabs.indexOf(tab) == _currentIndex
                  ? tresorAccent
                  : null,
            ),
            label: tab.label,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTabContent(DashboardTab tab, WidgetRef ref) {
    switch (tab) {
      case DashboardTab.home:
        return const DashboardHome();
      case DashboardTab.downstreams:
        return const DownstreamListScreen();
      case DashboardTab.aliases:
        return const AliasListScreen();
      case DashboardTab.rules:
        return const RuleListScreen();
      case DashboardTab.logs:
        return const LogViewer();
      case DashboardTab.plugins:
        return const PluginListScreen();
      case DashboardTab.settings:
        return const SettingsScreen();
      case DashboardTab.about:
        return const AboutScreen();
    }
  }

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

    ref.read(localModeNotifierProvider.notifier).stop();
    ref.read(connectionNotifierProvider.notifier).switchToRemote();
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

    // Show dialog — it triggers download on build and auto-starts after
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return LocalModeProgressDialog(localModeNotifier: notifier);
      },
    );
  }
}

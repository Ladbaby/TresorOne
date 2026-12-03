import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../providers/alias_provider.dart';
import '../providers/downstream_provider.dart';
import '../providers/plugin_package_provider.dart';
import '../providers/plugin_provider.dart';
import '../providers/quota_provider.dart';
import '../providers/rule_provider.dart';
import '../providers/stats_provider.dart';
import '../providers/window_visible_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../providers/log_provider.dart';
import '../providers/remote_connection_history_provider.dart';
import '../utils/haptic_feedback.dart';
import '../widgets/connection_indicator.dart';
import '../widgets/custom_window_title_bar.dart';
import '../widgets/known_remotes_header.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/local_mode_progress_dialog.dart';
import '../widgets/remote_connect_dialog.dart';

/// Navigation tab for the dashboard shell.
///
/// [labelOf] resolves the display name through [AppLocalizations] — const
/// enum fields cannot hold localized strings. English values intentionally
/// match the existing `nav*` ARB keys, so tests asserting English tab names
/// keep passing.
enum DashboardTab {
  dashboard(Icons.dashboard_outlined),
  downstreams(Icons.swap_horiz_outlined),
  aliases(Icons.label_outline),
  rules(Icons.tune_outlined),
  settings(Icons.settings_outlined),
  logs(Icons.list_alt_outlined),
  about(Icons.info_outline);

  const DashboardTab(this.icon);

  final IconData icon;

  String labelOf(AppLocalizations l10n) => switch (this) {
    DashboardTab.dashboard => l10n.navDashboard,
    DashboardTab.downstreams => l10n.navProviders,
    DashboardTab.aliases => l10n.navAliases,
    DashboardTab.rules => l10n.navRules,
    DashboardTab.settings => l10n.navSettings,
    DashboardTab.logs => l10n.navLogs,
    DashboardTab.about => l10n.navAbout,
  };
}

/// Mobile primary tabs shown in bottom nav.
const List<DashboardTab> _mobilePrimaryTabs = [
  DashboardTab.dashboard,
  DashboardTab.downstreams,
  DashboardTab.aliases,
  DashboardTab.rules,
  DashboardTab.settings,
];

/// Main dashboard shell widget with responsive navigation.
///
/// ConsumerStatefulWidget only to watch the allowance-poll trigger for the
/// selected tab; layout switching still goes through LayoutBuilder. GlobalKey
/// on each layout preserves State across rebuilds so the navigationShell's
/// Navigators are never destroyed.
class DashboardScreen extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  const DashboardScreen({required this.navigationShell, super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final tab = widget.navigationShell == null
        ? null
        : DashboardTab.values[widget.navigationShell!.currentIndex];
    // Allowance readings refresh only while the provider list is on screen.
    // Entering the tab reads now; the interval is only the keep-fresh nudge.
    ref.watch(quotaPollingProvider(tab?.name));
    return DashboardAutoRefresh(
      tab: tab,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            return _DashboardDesktopLayout(
              navigationShell: widget.navigationShell,
            );
          } else if (constraints.maxWidth >= Constants.mobileBreakpoint) {
            return _DashboardTabletLayout(
              navigationShell: widget.navigationShell,
            );
          } else {
            return _DashboardMobileLayout(
              navigationShell: widget.navigationShell,
            );
          }
        },
      ),
    );
  }
}

/// A single timer for the selected shell branch, independent of window focus.
/// The wrapper preserves the navigation subtree across responsive rebuilds.
class DashboardAutoRefresh extends ConsumerStatefulWidget {
  final DashboardTab? tab;
  final Widget child;

  const DashboardAutoRefresh({
    required this.tab,
    required this.child,
    super.key,
  });

  @override
  ConsumerState<DashboardAutoRefresh> createState() =>
      _DashboardAutoRefreshState();
}

class _DashboardAutoRefreshState extends ConsumerState<DashboardAutoRefresh>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _refreshing = false;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null) didChangeAppLifecycleState(lifecycle);
    _timer = Timer.periodic(
      Constants.statsAutoRefreshInterval,
      (_) => unawaited(_refreshSelectedTab()),
    );
  }

  @override
  void didUpdateWidget(covariant DashboardAutoRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switching to a tab should show current data immediately instead of
    // whatever the last interval refresh left behind (or an empty list on the
    // first visit). This is the "initial + refocus" path; the periodic timer
    // above keeps it fresh while the tab stays selected.
    // Deferred: refreshing writes provider state, which is illegal while the
    // tree is building (didUpdateWidget runs mid-build).
    if (oldWidget.tab != widget.tab) {
      Future.microtask(() {
        if (mounted) unawaited(_refreshSelectedTab());
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` can mean a still-visible desktop window losing focus.
    _appVisible =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
  }

  Future<void> _refreshSelectedTab() async {
    if (_refreshing ||
        !_appVisible ||
        !ref.read(windowVisibleProvider) ||
        !ref.read(connectionNotifierProvider).isConnected) {
      return;
    }
    _refreshing = true;
    try {
      switch (widget.tab) {
        case DashboardTab.dashboard:
          await ref.read(statsProvider.notifier).refresh();
        case DashboardTab.downstreams:
          await ref.read(downstreamsProvider.notifier).refresh();
        case DashboardTab.aliases:
          await ref.read(aliasesProvider.notifier).refresh();
        case DashboardTab.rules:
          await Future.wait([
            ref.read(rulesProvider.notifier).refresh(),
            ref.read(pluginsProvider.notifier).refresh(),
            ref.read(pluginPackagesProvider.notifier).refresh(),
          ]);
        default:
          break;
      }
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Lightweight reconnect banner.
class _ReconnectBanner extends ConsumerWidget {
  const _ReconnectBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionNotifierProvider);

    if (connection.isConnected) return const SizedBox.shrink();

    // Drives the inline spinner + "Reconnecting…" label, and disables
    // the button so the user can't double-tap during a retry (the
    // notifier's own re-entrancy guard would no-op anyway, but disabling
    // gives immediate visual feedback).
    final isReconnecting = connection.isReconnecting;

    return MaterialBanner(
      backgroundColor: Theme.of(context).colorScheme.errorContainer,
      elevation: 0,
      content: Row(
        children: [
          const Icon(Icons.wifi_off, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.dashConnectionLost,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: isReconnecting
              ? null
              : () async {
                  final success = await ref
                      .read(connectionNotifierProvider.notifier)
                      .tryReconnect();
                  if (!success && context.mounted) {
                    context.pushReplacement('/connect');
                  }
                },
          child: isReconnecting
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(context.l10n.dashReconnecting),
                  ],
                )
              : Text(
                  context.l10n.dashReconnect,
                  style: TextStyle(color: context.accent),
                ),
        ),
        TextButton(
          onPressed: () =>
              ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
          child: Text(
            context.l10n.actionDismiss,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}

void _selectDashboardBranch(
  WidgetRef ref,
  StatefulNavigationShell? navigationShell,
  int index,
) {
  if (navigationShell == null) return;
  final logsIndex = DashboardTab.logs.index;
  final previousIndex = navigationShell.currentIndex;
  if (previousIndex == logsIndex && index != logsIndex) {
    ref.read(logStreamEnabledProvider.notifier).state = false;
  } else if (index == logsIndex) {
    ref.read(logStreamEnabledProvider.notifier).state = true;
  }
  navigationShell.goBranch(index);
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
  final l10n = context.l10n;

  return SizedBox(
    width: 240,
    child: Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
      child: Material(
        color: Colors.transparent,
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
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        selected: isSelected,
                        tileColor: isSelected
                            ? context.accent.withValues(alpha: 0.12)
                            : null,
                        leading: Icon(
                          tab.icon,
                          color: isSelected
                              ? context.accent
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                          size: 22,
                        ),
                        title: Text(
                          tab.labelOf(l10n),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: isSelected
                                ? context.accent
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        onTap: () {
                          feedBack();
                          _selectDashboardBranch(ref, navigationShell, index);
                        },
                        horizontalTitleGap: 12,
                        minTileHeight: 44,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (ref.watch(localModeSupportedProvider)) ...[
              const Divider(height: 1),
              _buildModeToggle(context, ref, connection, localMode),
            ],
          ],
        ),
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
          context.l10n.dashModeLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Local button (first — highlighted when in local mode).
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: isLocalMode
                    ? context.accent.withValues(alpha: 0.15)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.08,
                      ),
                foregroundColor: isLocalMode
                    ? context.accent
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
              child: Text(
                context.l10n.dashModeLocal,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 1),
            // Remote button (second — highlighted when not in local mode).
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: !isLocalMode
                    ? context.accent.withValues(alpha: 0.15)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.08,
                      ),
                foregroundColor: !isLocalMode
                    ? context.accent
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
              child: Text(
                context.l10n.dashModeRemote,
                style: const TextStyle(fontWeight: FontWeight.w500),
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
        title: context.l10n.dashSwitchRemoteConnectionTitle,
        message: context.l10n.dashSwitchRemoteConnectionMessage,
        confirmText: context.l10n.dashActionSwitch,
        cancelText: context.l10n.actionCancel,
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
    title: context.l10n.dashSwitchToRemoteModeTitle,
    message: context.l10n.dashSwitchToRemoteModeMessage,
    confirmText: context.l10n.dashActionSwitch,
    cancelText: context.l10n.actionCancel,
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
    builder: (ctx) => const RemoteConnectDialog(),
  );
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
    title: context.l10n.dashSwitchToLocalModeTitle,
    message: context.l10n.dashSwitchToLocalModeMessage,
    confirmText: context.l10n.dashActionSwitch,
    cancelText: context.l10n.actionCancel,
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
      color: isLocalMode ? context.accent : null,
    ),
    tooltip: isLocalMode
        ? context.l10n.dashLocalModeTooltip
        : context.l10n.dashRemoteModeTooltip,
    itemBuilder: (_) => [
      PopupMenuItem(value: 'local', child: Text(context.l10n.dashModeLocal)),
      PopupMenuItem(value: 'remote', child: Text(context.l10n.dashModeRemote)),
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
class _DashboardDesktopLayout extends ConsumerStatefulWidget {
  final StatefulNavigationShell? navigationShell;

  const _DashboardDesktopLayout({required this.navigationShell});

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
          // A wide viewport is not a desktop OS: an iPad in landscape or a
          // tablet-sized Android window uses this layout too, and mounting the
          // desktop title bar there renders minimize/maximize/close buttons
          // backed by window_manager's unimplemented method channel.
          if (isDesktopOS) const CustomWindowTitleBar(),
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

  const _DashboardTabletLayout({required this.navigationShell});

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
          activeTab.labelOf(context.l10n),
          style: theme.textTheme.titleSmall?.copyWith(
            color: context.accent,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          ConnectionIndicator(
            host: connection.config.baseUrl,
            isConnected: connection.isConnected,
            onTap: () => _showRemoteConnectDialog(context, ref),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          // Same reasoning as _DashboardDesktopLayout: tablet width on iOS/
          // Android must not get the desktop window chrome.
          if (isDesktopOS) const CustomWindowTitleBar(),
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

  const _DashboardMobileLayout({required this.navigationShell});

  @override
  ConsumerState<_DashboardMobileLayout> createState() =>
      _DashboardMobileLayoutState();
}

class _DashboardMobileLayoutState
    extends ConsumerState<_DashboardMobileLayout> {
  void _onTabChanged(int index) {
    feedBack();
    _selectDashboardBranch(ref, widget.navigationShell, index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider);
    final localMode = ref.watch(localModeNotifierProvider);
    final currentIndex = widget.navigationShell!.currentIndex;
    final activeTab = DashboardTab.values[currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          activeTab.labelOf(context.l10n),
          style: theme.textTheme.titleSmall?.copyWith(
            color: context.accent,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          ConnectionIndicator(
            host: connection.config.baseUrl,
            isConnected: connection.isConnected,
            onTap: () => _showRemoteConnectDialog(context, ref),
          ),
          const SizedBox(width: 8),
          if (ref.watch(localModeSupportedProvider)) ...[
            _buildMobileModeToggle(context, ref, connection, localMode),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: Column(
        children: [
          const _ReconnectBanner(),
          if (widget.navigationShell != null)
            Expanded(child: widget.navigationShell!),
        ],
      ),
      bottomNavigationBar: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: theme.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
        ),
        // NavigationBar paints its bottom safe-area inset as well, so the
        // transparent Android gesture area shares exactly the same surface.
        child: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: _onTabChanged,
          indicatorColor: context.accent.withValues(alpha: 0.15),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: _mobilePrimaryTabs.map((tab) {
            return NavigationDestination(
              icon: Icon(
                tab.icon,
                color: _mobilePrimaryTabs.indexOf(tab) == currentIndex
                    ? context.accent
                    : null,
              ),
              label: tab.labelOf(context.l10n),
            );
          }).toList(),
        ),
      ),
    );
  }
}

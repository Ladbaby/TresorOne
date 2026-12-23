import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/app_data_dir.dart';
import 'core/platform.dart';
import 'models/theme_props.dart';
import 'providers/connection_provider.dart';
import 'providers/haptic_feedback_provider.dart';
import 'providers/auto_launch_provider.dart';
import 'providers/get_started_provider.dart';
import 'providers/locale_settings_provider.dart';
import 'providers/silent_launch_provider.dart';
import 'providers/skills_provider.dart';
import 'providers/mcp_servers_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/remote_connection_history_provider.dart';
import 'providers/theme_settings_provider.dart';
import 'utils/default_tab.dart';
import 'widgets/system_tray_widget.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  } else if (Platform.isIOS) {
    // iOS has no navigation-bar overlay style to touch; edge-to-edge is
    // already the embedder default here, and explicitly asserting it keeps
    // the Flutter surface under the notch/home indicator so Scaffold's
    // SafeArea insets (AppBar, NavigationBar) are what decide the padding —
    // exactly like the Android build.
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  final isDesktop = isDesktopOS;

  if (isDesktop) {
    await windowManager.ensureInitialized();

    // window_manager 0.5.1 only creates its native ITaskbarList3 COM object
    // inside waitUntilReadyToShow(). Without this, every setSkipTaskbar()
    // call dereferences a null COM pointer and crashes the process — the
    // tray-restore path (onTrayIconMouseDown) always hits it, which is why
    // reopening the window from the tray after closing hard-crashed the app.
    try {
      await windowManager.waitUntilReadyToShow();
    } catch (e) {
      debugPrint('[main] waitUntilReadyToShow failed: $e');
    }

    if (Platform.isWindows || Platform.isLinux) {
      // Hide the OS-native title bar so our CustomWindowTitleBar can render
      // in its place. macOS is excluded — its traffic-light buttons live in
      // the native title bar and removing decorations there breaks UX.
      try {
        await windowManager.setAsFrameless();
      } catch (e) {
        debugPrint('[main] setAsFrameless failed: $e');
      }
      // `setAsFrameless()` strips the OS-native title bar (and its
      // built-in resize affordance) but the platform default for
      // frameless windows is *non-resizable*. Without this call the
      // user sees no resize cursor at the window border and cannot
      // drag the edge to resize. We re-enable resizing here so the
      // `DragToResizeArea` overlay in `app.dart` can hand off drag
      // gestures to the native resizer.
      try {
        await windowManager.setResizable(true);
      } catch (e) {
        debugPrint('[main] setResizable failed: $e');
      }
    }
    try {
      await windowManager.setPreventClose(true);
    } catch (e) {
      debugPrint('[main] setPreventClose failed: $e');
    }
  }

  // Pre-load theme settings BEFORE runApp so the very first frame already
  // reflects the user's saved theme. Without this, the connect screen
  // would render with the brand teal + system theme on the first frame and
  // then flash to the user's saved theme once AppInitializer's
  // postFrameCallback resolves loadPersisted(). Mirrors the migration
  // logic in ThemeSettingsNotifier.loadPersisted for legacy keys.
  final initialTheme = await _loadInitialTheme();
  final initialSilentLaunch = await _loadInitialSilentLaunch();
  final initialLanguage = await loadInitialAppLanguage();
  // Seeded before runApp: the router's redirect is synchronous and needs the
  // landing tab without awaiting SharedPreferences.
  await seedDefaultTabPath();

  // Coordinate first-frame window visibility with the native runner
  // BEFORE runApp. On Windows/Linux the native runner unconditionally
  // shows the window on the first painted Flutter frame
  // (flutter_window.cpp / my_application.cc) — without this the window
  // flashes the connect screen even when the user has enabled silent
  // launch, and the post-frame `applyWindowState(hide:true)` can only
  // hide it after a visible delay. macOS hides the window natively at
  // launch, so this helper is a no-op there.
  if (isDesktop) {
    await prepareSilentLaunchWindow(
      silent: initialSilentLaunch,
      isWindowsOrLinux: Platform.isWindows || Platform.isLinux,
    );
  }

  runApp(
    ProviderScope(
      overrides: [
        themeSettingsProvider.overrideWith(
          () => ThemeSettingsNotifier.withInitial(initialTheme),
        ),
        silentLaunchProvider.overrideWith(
          () => SilentLaunchNotifier.withInitial(initialSilentLaunch),
        ),
        localeSettingsProvider.overrideWith(
          () => LocaleSettingsNotifier.withInitial(initialLanguage),
        ),
        // `<exe dir>/skills`, resolved once at startup. Nothing awaits here:
        // the library is scanned lazily when the Skills page opens.
        if (isDesktop)
          skillsLibraryDirProvider.overrideWithValue(tresorSkillsDir()),
        // `<exe dir>/mcp`, the same reasoning as the skills folder above.
        if (isDesktop) mcpLibraryDirProvider.overrideWithValue(tresorMcpDir()),
      ],
      child: isDesktop
          ? SystemTrayWidget(child: AppInitializer(child: const TresorApp()))
          : const AppInitializer(child: TresorApp()),
    ),
  );
}

/// Read the persisted theme (or migrate legacy keys) synchronously enough
/// to seed [themeSettingsProvider] before `runApp`. SharedPreferences is
/// the only async step — after `WidgetsFlutterBinding.ensureInitialized()`
/// the platform channel is ready, so the first call is fast.
Future<ThemeProps> _loadInitialTheme() async {
  final prefs = await SharedPreferences.getInstance();
  final jsonStr = prefs.getString('theme_settings');
  if (jsonStr != null) {
    try {
      return ThemeProps.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);
    } catch (_) {
      // Corrupted JSON — fall through to legacy migration
    }
  }
  final legacyMode = prefs.getString('theme_mode');
  final legacySeed = prefs.getInt('accent_seed');
  return ThemeProps(
    themeMode: _parseLegacyMode(legacyMode),
    primaryColor: legacySeed,
    primaryColors: legacySeed != null ? [legacySeed] : const [0xFF1E88E5],
    schemeVariant: 'tonal_spot',
    pureBlack: false,
    textScaleFactor: 1.0,
  );
}

/// Read the persisted silent-launch preference synchronously enough
/// to seed [silentLaunchProvider] before `runApp`.
Future<bool> _loadInitialSilentLaunch() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool('silent_launch_enabled') ?? false;
}

/// Map the legacy `theme_mode` string to a [ThemeMode].
ThemeMode _parseLegacyMode(String? value) {
  switch (value) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

/// Application widget that initializes providers on startup.
///
/// Loads persisted state (connection, theme, known remotes, local binary)
/// after the first frame so the router redirect can re-evaluate once state
/// is restored.
class AppInitializer extends ConsumerStatefulWidget {
  final Widget child;

  const AppInitializer({
    required this.child,
    super.key,
    this.localModeSupported,
  });

  /// Optional capability override for isolated startup tests.
  final bool? localModeSupported;

  @override
  ConsumerState<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends ConsumerState<AppInitializer> {
  @override
  void initState() {
    super.initState();
    // Defer async initialization once per mount to avoid
    // "modifying a provider during build" errors in Riverpod.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Apply silent-launch AFTER the native runner has been told to skip
      // the first-frame show (see main()'s prepareSilentLaunchWindow call).
      // On Windows/Linux the window is already hidden by the time we get
      // here; this block now mostly serves to flip `setSkipTaskbar(true)`
      // once the tray is ready, plus a safety re-show if the tray never
      // becomes available (so the user is never stranded with a hidden
      // window and no recovery surface).
      final isDesktop = isDesktopOS;
      if (isDesktop) {
        final isSilent = ref.read(silentLaunchProvider);
        final applied = await ref
            .read(windowStateControllerProvider)
            .applyWindowState(hide: isSilent);
        if (isSilent && !applied) {
          // Tray never became ready — the window is already hidden
          // pre-first-frame, so re-show it rather than stranding the user
          // with no UI surface and no recovery icon.
          debugPrint(
            '[main] Silent launch: tray not ready — showing window instead',
          );
          await ref
              .read(windowStateControllerProvider)
              .applyWindowState(hide: false);
        }
      }

      // Load persisted connection config
      await ref.read(connectionNotifierProvider.notifier).loadPersisted();

      // Load persisted theme settings (replaces themeModeProvider + accentSeedProvider)
      await ref.read(themeSettingsProvider.notifier).loadPersisted();

      // Load persisted haptic-feedback preference
      await ref.read(hapticFeedbackProvider.notifier).loadPersisted();

      // Load persisted auto-launch preference (desktop only) is handled
      // inside AutoLaunchNotifier.loadPersisted() which guards on Platform.
      await ref.read(autoLaunchProvider.notifier).loadPersisted();

      // Load persisted silent-launch preference
      await ref.read(silentLaunchProvider.notifier).loadPersisted();

      // Load the per-server "Get started" guide dismissals
      await ref.read(getStartedHiddenServersProvider.notifier).loadPersisted();

      // Load known remotes
      ref.read(remoteConnectionHistoryProvider.notifier).load();

      final supportsLocalMode = widget.localModeSupported ?? isDesktop;
      // Unsupported platforms must not probe native executable storage.
      if (supportsLocalMode) {
        await ref.read(localModeNotifierProvider.notifier).checkBinary();
      }

      // If a connection was restored, navigate to the dashboard.
      // This handles the case where go_router's redirect fired before
      // loadPersisted completed, landing on /connect.
      final conn = ref.read(connectionNotifierProvider);
      final landingPath = await resolveDefaultTabPath();

      if (conn.isConnected) {
        // Migrate a pre-per-server dismissal onto the restored server.
        await ref
            .read(getStartedHiddenServersProvider.notifier)
            .adoptLegacyDismissal(conn.config.serverIdentity);
        // Remote connection restored — go to the user's default tab
        appRouter.go(landingPath);
        return;
      }

      if (!supportsLocalMode) return;
      final localState = ref.read(localModeNotifierProvider);

      // Local mode: if binary exists and daemon is running, navigate
      if (localState.isRunning) {
        final currentConn = ref.read(connectionNotifierProvider);
        await ref
            .read(getStartedHiddenServersProvider.notifier)
            .adoptLegacyDismissal(currentConn.config.serverIdentity);
        appRouter.go(landingPath);
        return;
      }

      // Local mode: if binary exists but daemon is not running, auto-start
      if (localState.hasBinary && conn.config.isLocalMode) {
        await ref.read(localModeNotifierProvider.notifier).start();
        if (context.mounted && ref.read(localModeNotifierProvider).isRunning) {
          final currentConn = ref.read(connectionNotifierProvider);
          await ref
              .read(getStartedHiddenServersProvider.notifier)
              .adoptLegacyDismissal(currentConn.config.serverIdentity);
          appRouter.go(landingPath);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

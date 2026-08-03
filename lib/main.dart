import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'models/theme_props.dart';
import 'providers/connection_provider.dart';
import 'providers/haptic_feedback_provider.dart';
import 'providers/auto_launch_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/remote_connection_history_provider.dart';
import 'providers/theme_settings_provider.dart';
import 'widgets/system_tray_widget.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  if (isDesktop) {
    await windowManager.ensureInitialized();
    if (Platform.isWindows || Platform.isLinux) {
      // Hide the OS-native title bar so our CustomWindowTitleBar can render
      // in its place. macOS is excluded — its traffic-light buttons live in
      // the native title bar and removing decorations there breaks UX.
      try {
        await windowManager.setAsFrameless();
      } catch (e) {
        debugPrint('[main] setAsFrameless failed: $e');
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

  runApp(
    ProviderScope(
      overrides: [
        themeSettingsProvider.overrideWith(
          () => ThemeSettingsNotifier.withInitial(initialTheme),
        ),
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
      return ThemeProps.fromJson(
        jsonDecode(jsonStr) as Map<String, dynamic>,
      );
    } catch (_) {
      // Corrupted JSON — fall through to legacy migration
    }
  }
  final legacyMode = prefs.getString('theme_mode');
  final legacySeed = prefs.getInt('accent_seed');
  return ThemeProps(
    themeMode: _parseLegacyMode(legacyMode),
    primaryColor: legacySeed,
    primaryColors: legacySeed != null
        ? [legacySeed]
        : const [0xFF00897B],
    schemeVariant: 'vibrant',
    pureBlack: false,
    textScaleFactor: 1.0,
  );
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
class AppInitializer extends ConsumerWidget {
  final Widget child;

  const AppInitializer({required this.child, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Defer async initialization to after the first frame to avoid
    // "modifying a provider during build" errors in Riverpod.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Load persisted connection config
      await ref.read(connectionNotifierProvider.notifier).loadPersisted();

      // Load persisted theme settings (replaces themeModeProvider + accentSeedProvider)
      await ref.read(themeSettingsProvider.notifier).loadPersisted();

      // Load persisted haptic-feedback preference
      await ref.read(hapticFeedbackProvider.notifier).loadPersisted();

      // Load persisted auto-launch preference (desktop only) is handled
      // inside AutoLaunchNotifier.loadPersisted() which guards on Platform.
      await ref.read(autoLaunchProvider.notifier).loadPersisted();

      // Load known remotes
      ref.read(remoteConnectionHistoryProvider.notifier).load();

      // Check if local binary exists
      ref.read(localModeNotifierProvider.notifier).checkBinary();

      // If a connection was restored, navigate to the dashboard.
      // This handles the case where go_router's redirect fired before
      // loadPersisted completed, landing on /connect.
      final conn = ref.read(connectionNotifierProvider);
      final localState = ref.read(localModeNotifierProvider);

      if (conn.isConnected) {
        // Remote connection restored — go to dashboard
        appRouter.go('/downstreams');
        return;
      }

      // Local mode: if binary exists and daemon is running, navigate
      if (localState.isRunning) {
        appRouter.go('/downstreams');
        return;
      }

      // Local mode: if binary exists but daemon is not running, auto-start
      if (localState.hasBinary && conn.config.isLocalMode) {
        await ref.read(localModeNotifierProvider.notifier).start();
        if (context.mounted) {
          appRouter.go('/downstreams');
        }
      }
    });

    return child;
  }
}

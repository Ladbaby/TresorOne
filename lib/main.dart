import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'providers/accent_seed_provider.dart';
import 'providers/connection_provider.dart';
import 'providers/haptic_feedback_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/remote_connection_history_provider.dart';
import 'providers/theme_provider.dart';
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

  runApp(
    ProviderScope(
      child: isDesktop
          ? SystemTrayWidget(child: AppInitializer(child: const TresorApp()))
          : const AppInitializer(child: TresorApp()),
    ),
  );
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

      // Load persisted theme preference
      ref.read(themeModeProvider.notifier).loadPersisted();

      // Load persisted accent seed
      await ref.read(accentSeedProvider.notifier).loadPersisted();

      // Load persisted haptic-feedback preference
      await ref.read(hapticFeedbackProvider.notifier).loadPersisted();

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

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../l10n/app_localizations.dart';
import '../providers/connection_provider.dart';
import '../providers/local_mode_provider.dart';
import '../providers/silent_launch_provider.dart';
import '../providers/tray_ready_provider.dart';
import '../providers/window_visible_provider.dart';

/// Root-level widget that manages system tray and window lifecycle.
///
/// Wraps the app tree and passes [child] through unchanged.
///
/// - Intercepts [onWindowClose] to minimize to tray instead of exiting
/// - Shows the tray icon with a context menu (Show / Exit)
/// - Left-click on tray icon restores the window
/// - "Exit" fully cleans up (kills local daemon, removes tray, exits process)
class SystemTrayWidget extends ConsumerStatefulWidget {
  final Widget child;

  const SystemTrayWidget({required this.child, super.key});

  @override
  ConsumerState<SystemTrayWidget> createState() => _SystemTrayWidgetState();
}

class _SystemTrayWidgetState extends ConsumerState<SystemTrayWidget>
    with WindowListener, TrayListener, WidgetsBindingObserver {
  bool _trayReady = false;
  bool _reconnectAfterResume = false;
  Timer? _exitSafetyTimer;
  int _visibilityRevision = 0;

  /// Localized tray-menu labels captured when the menu is built. The tray
  /// lives outside the widget tree, so clicks are matched against these
  /// exact strings (label matching is more reliable than `key` across the
  /// platform channel). They are resolved from the effective locale via
  /// [lookupAppLocalizations]: the in-app override when set, otherwise the
  /// platform locale. English values stay byte-identical to the originals.
  late final String _trayShowLabel;
  late final String _trayExitLabel;

  /// Resolve [AppLocalizations] for the tray without a widget-tree
  /// Localizations scope. `Localizations` pushes the effective (possibly
  /// overridden) locale to the platform dispatcher, so reading
  /// `PlatformDispatcher.instance.locale` reflects the in-app language
  /// setting; anything unsupported falls back to English.
  AppLocalizations _trayLocalizations() {
    final locale = PlatformDispatcher.instance.locale;
    return locale.languageCode == 'zh'
        ? lookupAppLocalizations(const Locale('zh'))
        : lookupAppLocalizations(const Locale('en'));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Explicit controller/title-bar writes also invalidate any in-flight
    // native query, so an earlier snapshot cannot undo a hide/show action.
    ref.listenManual<bool>(windowVisibleProvider, (_, _) {
      _visibilityRevision++;
    });
    windowManager.addListener(this);
    trayManager.addListener(this);
    _initTray();
    // One-time visibility sync: silent launch may hide the window before
    // first frame, so seed the provider with the real current state.
    Future.microtask(_syncVisibility);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    _exitSafetyTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionNotifierProvider, (previous, next) {
      if (_reconnectAfterResume && !next.isResuming) {
        _reconnectAfterResume = false;
        // Defer provider writes until the startup state update has finished.
        Future.microtask(_maybeAutoReconnect);
      }
    });
    return widget.child;
  }

  // ── Tray initialization ──────────────────────────────────────────

  Future<void> _initTray() async {
    // Pass asset path directly — tray_manager resolves it internally by
    // prepending <exe_dir>/data/flutter_assets/. Windows uses .ico, other
    // platforms use .png.
    try {
      final iconPath = Platform.isWindows
          ? 'assets/images/logo_small_TresorOne.ico'
          : 'assets/images/logo_small_TresorOne.png';

      await trayManager.setIcon(iconPath);

      final l10n = _trayLocalizations();
      _trayShowLabel = l10n.trayShow;
      _trayExitLabel = l10n.trayExit;

      // tray_manager's Linux plugin implements only `destroy`, `setIcon`,
      // `setTitle`, and `setContextMenu`; every other method returns
      // not_implemented, which surfaces here as MissingPluginException.
      // setToolTip is implemented on Windows and macOS but NOT Linux, so
      // calling it there used to abort _initTray() before setContextMenu()
      // ran — leaving _trayReady false and the tray with no menu at all.
      if (Platform.isWindows || Platform.isMacOS) {
        try {
          await trayManager.setToolTip('TresorOne');
        } catch (e) {
          // A missing tooltip must never prevent the menu from being set.
          debugPrint('[SystemTray] setToolTip failed: $e');
        }
      }

      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(label: _trayShowLabel),
            MenuItem.separator(),
            MenuItem(label: _trayExitLabel),
          ],
        ),
      );

      _trayReady = true;
      // Flip the Riverpod flag so callers (silent-launch toggle,
      // startup silent-launch path) can wait for the tray icon before
      // hiding the window — otherwise the user has no UI surface to
      // recover with.
      if (mounted) {
        // ignore: use_build_context_synchronously
        ref.read(trayReadyProvider.notifier).state = true;
      }
    } catch (e) {
      debugPrint('[SystemTray] Failed to initialize tray: $e');
      // Don't flip the flag on failure — callers' timeout fallback will
      // handle the missing tray.
    }
  }

  // ── WindowListener ───────────────────────────────────────────────

  void _setVisibility(bool visible) {
    _visibilityRevision++;
    if (mounted) ref.read(windowVisibleProvider.notifier).state = visible;
  }

  Future<void> _syncVisibility() async {
    final revision = ++_visibilityRevision;
    try {
      final visible = await windowManager.isVisible();
      final minimized = await windowManager.isMinimized();
      if (mounted && revision == _visibilityRevision) {
        ref.read(windowVisibleProvider.notifier).state = visible && !minimized;
        if (!visible || minimized) {
          ref.read(windowActiveProvider.notifier).state = false;
        }
      }
    } catch (_) {
      // Explicit hide/show and later lifecycle events will reconcile state.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    final active = lifecycleState == AppLifecycleState.resumed;
    if (mounted) {
      ref.read(windowActiveProvider.notifier).state = active;
    }
    // Desktop `inactive` includes a visible window losing focus. Query native
    // visibility rather than pausing tab refresh just because of an alt-tab.
    unawaited(_syncVisibility());
  }

  @override
  void onWindowClose() async {
    // User clicked the X button — hide to tray instead of closing
    try {
      await windowManager.hide();
      if (mounted) {
        _setVisibility(false);
        ref.read(windowActiveProvider.notifier).state = false;
      }
    } catch (e) {
      debugPrint('[SystemTray] hide on close failed: $e');
    }
  }

  @override
  void onWindowFocus() {
    unawaited(_syncVisibility());
    if (mounted) {
      ref.read(windowActiveProvider.notifier).state = true;
    }
    // Fires when the window gains focus (alt-tab, click on taskbar).
    // Auto-reconnect if the connection has dropped while the window was
    // hidden — gives the user a seamless experience when they bring the
    // app back to the foreground. No-op when already connected or when
    // a reconnect attempt is already in flight.
    _maybeAutoReconnect();
  }

  @override
  void onWindowBlur() {
    // Blur can follow a native hide; reconcile without assuming loss of focus
    // means loss of visibility.
    unawaited(_syncVisibility());
    if (mounted) {
      ref.read(windowActiveProvider.notifier).state = false;
    }
  }

  @override
  void onWindowMinimize() {
    _setVisibility(false);
    // Window minimized to taskbar — treat it as inactive so background work
    // (SSE stream, health checks) pauses.
    if (mounted) {
      ref.read(windowActiveProvider.notifier).state = false;
    }
  }

  @override
  void onWindowRestore() {
    unawaited(_syncVisibility());
    // Restore does not imply focus; onWindowFocus marks the app active.
    _maybeAutoReconnect();
  }

  /// Trigger an auto-reconnect if the connection is down. Reads the
  /// current connection state synchronously and short-circuits when
  /// already connected or already reconnecting — the latter is the
  /// re-entrancy guard so concurrent focus events (e.g. fast alt-tab)
  /// don't fire duplicate network round-trips.
  void _maybeAutoReconnect() {
    if (!mounted) return;
    final conn = ref.read(connectionNotifierProvider);
    if (conn.isConnected || conn.isReconnecting) return;
    if (conn.isResuming) {
      // A tray activation during startup verification must not be lost.
      _reconnectAfterResume = true;
      return;
    }
    if (conn.config.adminPassword?.isNotEmpty != true) return;
    // Fire-and-forget — the notifier's own flag prevents re-entry.
    unawaited(ref.read(connectionNotifierProvider.notifier).tryReconnect());
  }

  // ── TrayListener ─────────────────────────────────────────────────

  @override
  void onTrayIconMouseDown() {
    // Left-click on tray icon → restore window. Delegated to
    // WindowStateController so the show → focus → setSkipTaskbar(false)
    // sequence is serialized and each native call is error-handled.
    unawaited(_restoreFromTray());
  }

  /// Restore the window from the tray via the shared, error-safe
  /// [WindowStateController] (see silent_launch_provider.dart).
  Future<void> _restoreFromTray() async {
    try {
      await ref
          .read(windowStateControllerProvider)
          .applyWindowState(hide: false);
      // Showing a hidden Windows window need not emit a restore/focus event.
      // Recovery is part of the explicit tray action, not a native side effect.
      _maybeAutoReconnect();
    } catch (e, st) {
      debugPrint('[SystemTray] restore from tray failed: $e\n$st');
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    // Right-click → show context menu via popUpContextMenu.
    // This is required for onTrayMenuItemClick to fire correctly.
    if (_trayReady) {
      trayManager.popUpContextMenu();
    }
  }

  @override
  void onTrayMenuItemClick(MenuItem item) async {
    // Match by label — more reliable than key across platform channels
    final label = item.label ?? '';

    switch (label) {
      case final l when l == _trayShowLabel:
        await _restoreFromTray();
        break;
      case final l when l == _trayExitLabel:
        await _handleExit();
        break;
    }
  }

  // ── Exit flow ────────────────────────────────────────────────────

  Future<void> _handleExit() async {
    // Safety: force exit after 5s in case cleanup hangs
    _exitSafetyTimer = Timer(const Duration(seconds: 5), () {
      debugPrint('[SystemTray] Exit safety timer fired');
      exit(1);
    });

    try {
      // 1. Stop local daemon (kills tresor.exe) and disconnect connection
      await ref.read(localModeNotifierProvider.notifier).stop();

      // 2. Remove tray icon
      if (_trayReady) {
        await trayManager.destroy();
      }
    } finally {
      _exitSafetyTimer?.cancel();

      // 3. Terminate process — bypasses setPreventClose(true) since this
      //    is a process-level syscall, not a window message
      exit(0);
    }
  }
}

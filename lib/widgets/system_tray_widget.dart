import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../providers/local_mode_provider.dart';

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
    with WindowListener, TrayListener {
  bool _trayReady = false;
  Timer? _exitSafetyTimer;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    _initTray();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    _exitSafetyTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  // ── Tray initialization ──────────────────────────────────────────

  Future<void> _initTray() async {
    // tray_manager.setIcon requires a file path — extract asset to temp dir
    try {
      final iconData = await rootBundle.load(
        'assets/images/logo_TresorOne.png',
      );
      final tempDir = await getTemporaryDirectory();
      final iconFile = File('${tempDir.path}/tresor_tray_icon.png');
      await iconFile.writeAsBytes(iconData.buffer.asUint8List());

      await trayManager.setIcon(iconFile.path);
      await trayManager.setToolTip('TresorOne');

      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(label: 'Show TresorOne'),
            MenuItem.separator(),
            MenuItem(label: 'Exit'),
          ],
        ),
      );

      _trayReady = true;
    } catch (e) {
      debugPrint('[SystemTray] Failed to initialize tray: $e');
    }
  }

  // ── WindowListener ───────────────────────────────────────────────

  @override
  void onWindowClose() async {
    // User clicked the X button — hide to tray instead of closing
    await windowManager.hide();
  }

  // ── TrayListener ─────────────────────────────────────────────────

  @override
  void onTrayIconMouseDown() {
    // Left-click on tray icon → restore window
    windowManager.show();
    windowManager.focus();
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
      case 'Show TresorOne':
        await windowManager.show();
        await windowManager.focus();
        break;
      case 'Exit':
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

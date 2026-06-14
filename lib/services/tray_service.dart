import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';

/// Stateless helper that manages the system tray icon and context menu.
///
/// Extracts the tray icon image from app assets to a temp directory
/// (tray_manager needs a file path, not asset data), then delegates
/// to tray_manager for icon display and menu management.
class TrayService {
  bool _initialized = false;

  /// Set up the tray icon and context menu.
  ///
  /// Writes the app logo to a temp file and registers it as the tray icon.
  /// Safe to call multiple times — only the first call has effect.
  Future<void> initialize() async {
    if (_initialized) return;

    // tray_manager.setIcon requires a file path — extract asset to temp dir
    final iconData = await rootBundle.load('assets/images/logo_TresorOne.png');
    final tempDir = await getTemporaryDirectory();
    final iconFile = File('${tempDir.path}/tresor_tray_icon.png');
    await iconFile.writeAsBytes(iconData.buffer.asUint8List());

    await trayManager.setIcon(iconFile.path);

    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Show TresorOne'),
          MenuItem.separator(),
          MenuItem(key: 'exit', label: 'Exit'),
        ],
      ),
    );

    _initialized = true;
  }

  /// Remove the tray icon from the system tray.
  Future<void> destroy() async {
    if (!_initialized) return;
    await trayManager.destroy();
    _initialized = false;
  }
}

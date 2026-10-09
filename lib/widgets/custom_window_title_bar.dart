import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../providers/window_visible_provider.dart';

/// Custom window title bar for frameless desktop windows.
///
/// Renders a thin bar at the top of the desktop window with:
///
/// - A draggable region (the entire bar) for moving the window.
/// - An empty leading area (no icon, no title text) — clean look.
/// - Three window-control buttons on the right: minimize, maximize/restore,
///   and close. The close button hides the window to the system tray
///   (matching the behavior in [SystemTrayWidget.onWindowClose]).
///
/// The bar's background uses [ColorScheme.surface] from the active theme, so
/// it automatically matches light/dark mode and the user's chosen accent
/// seed color whenever the theme changes.
///
/// Only renders meaningful UI on desktop (Windows, Linux, macOS). On
/// mobile platforms (iOS, Android) the bar still occupies its height so
/// callers can use it uniformly, but window-manager APIs are no-ops.
class CustomWindowTitleBar extends ConsumerStatefulWidget {
  /// Height of the title bar. Defaults to the Windows-11 caption height.
  final double height;

  const CustomWindowTitleBar({super.key, this.height = kTitleBarHeight});

  @override
  ConsumerState<CustomWindowTitleBar> createState() =>
      _CustomWindowTitleBarState();
}

/// Default height of the custom title bar (matches Windows 11 caption).
const double kTitleBarHeight = 32;

class _CustomWindowTitleBarState extends ConsumerState<CustomWindowTitleBar>
    with WindowListener {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _refreshMaximized();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _refreshMaximized() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (!mounted) return;
      if (maximized != _isMaximized) {
        setState(() => _isMaximized = maximized);
      }
    } catch (_) {
      // isMaximized() may fail on unsupported platforms — silently ignore.
    }
  }

  @override
  void onWindowMaximize() {
    if (!mounted) return;
    setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (!mounted) return;
    setState(() => _isMaximized = false);
  }

  @override
  void onWindowRestore() {
    if (!mounted) return;
    setState(() => _isMaximized = false);
  }

  Future<void> _onMinimizePressed() async {
    try {
      await windowManager.minimize();
    } catch (_) {
      // Best-effort — minimize is supported on all desktop platforms.
    }
  }

  Future<void> _onMaximizePressed() async {
    try {
      if (_isMaximized) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {
      // Best-effort — maximize is supported on all desktop platforms.
    }
  }

  Future<void> _onClosePressed() async {
    // Preserve the existing "close hides to tray" UX from
    // SystemTrayWidget.onWindowClose. The OS-level window close is
    // already intercepted by setPreventClose(true) in main.dart.
    try {
      await windowManager.hide();
      if (mounted) {
        ref.read(windowVisibleProvider.notifier).state = false;
        ref.read(windowActiveProvider.notifier).state = false;
      }
    } catch (_) {
      // Best-effort — hide is supported on all desktop platforms.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final onSurface = theme.colorScheme.onSurface;

    return Container(
      height: widget.height,
      color: surface,
      child: Row(
        children: [
          // Leading drag region — intentionally empty (no icon, no title).
          // DragToMoveArea calls windowManager.startDragging() on drag start.
          Expanded(
            child: DragToMoveArea(
              child: SizedBox(
                height: widget.height,
                child: Container(color: surface),
              ),
            ),
          ),
          _CaptionIconButton(
            icon: Icons.minimize,
            color: onSurface,
            onPressed: _onMinimizePressed,
          ),
          _CaptionIconButton(
            icon: _isMaximized ? Icons.filter_none_outlined : Icons.crop_square,
            color: onSurface,
            onPressed: _onMaximizePressed,
          ),
          _CaptionIconButton(
            icon: Icons.close,
            color: onSurface,
            onPressed: _onClosePressed,
            closeButton: true,
          ),
        ],
      ),
    );
  }
}

/// Window-caption button.
///
/// Uses [IconData] from Material Icons so colors stay theme-aware (unlike
/// [WindowCaptionButton] which uses fixed dark/light icon painters). Sized
/// to match the standard Windows caption button (46×32).
class _CaptionIconButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;
  final bool closeButton;

  const _CaptionIconButton({
    required this.icon,
    required this.color,
    required this.onPressed,
    this.closeButton = false,
  });

  @override
  State<_CaptionIconButton> createState() => _CaptionIconButtonState();
}

class _CaptionIconButtonState extends State<_CaptionIconButton> {
  bool _hover = false;
  bool _pressed = false;

  Color _background() {
    if (widget.closeButton && (_hover || _pressed)) {
      // Mimic the red highlight used by Windows for the close button.
      return const Color(0xFFC42B1C);
    }
    if (_hover) return widget.color.withValues(alpha: 0.06);
    if (_pressed) return widget.color.withValues(alpha: 0.04);
    return Colors.transparent;
  }

  Color _foreground() {
    if (widget.closeButton && (_hover || _pressed)) return Colors.white;
    return widget.color;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: Container(
          width: 46,
          height: kTitleBarHeight,
          color: _background(),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: 16, color: _foreground()),
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/accent_palette.dart';
import '../../core/brand_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../services/config_service.dart';
import '../../core/theme.dart';
import '../../models/runtime_config.dart';
import '../../providers/config_provider.dart';
import '../../providers/connection_provider.dart' hide ConnectionState;
import '../../providers/haptic_feedback_provider.dart';
import '../../providers/auto_launch_provider.dart';
import '../../providers/local_mode_provider.dart';
import '../../providers/locale_settings_provider.dart';
import '../../providers/silent_launch_provider.dart';
import '../../providers/theme_settings_provider.dart';
import '../../utils/haptic_feedback.dart' show feedBack;
import '../../utils/default_tab.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/help_icon.dart';
import '../../core/fonts.dart';

// ============================================================================
// Theme Page Private Widgets
// ============================================================================

/// Section header with icon
class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? tooltip;

  const _SectionHeader({required this.label, required this.icon, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: scheme.onSurfaceVariant, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        if (tooltip != null) ...[
          const SizedBox(width: 6),
          HelpIcon(message: tooltip!),
        ],
      ],
    );
  }
}

/// Selectable card matching
/// Uses OutlinedButton for proper hover/press states.
/// Unselected: surfaceContainerLow bg + surfaceContainerHighest border.
/// Selected: secondaryContainer bg + primary border.
class _SelectableCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _SelectableCard({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = selected
        ? scheme.secondaryContainer
        : scheme.surfaceContainerLow;
    final fgColor = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;

    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: bgColor,
        foregroundColor: fgColor,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.surfaceContainerHighest,
          width: 1.5,
        ),
      ),
      child: child,
    );
  }
}

/// Circular color swatch showing primary/secondary/tertiary preview.
class _ColorSchemeSwatch extends StatelessWidget {
  final Color seedColor;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSchemeSwatch({
    required this.seedColor,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Theme.of(context).brightness,
    );

    // The InkWell wraps the label too: tapping the color name is the obvious
    // gesture, and it previously did nothing because the label was a sibling.
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: CustomPaint(
                      painter: _SchemeSplitPainter(
                        primary: scheme.primary,
                        secondary: scheme.secondary,
                        tertiary: scheme.tertiary,
                      ),
                      child: Container(),
                    ),
                  ),
                ),
                if (selected) _SelectIcon(),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Draws the primary/secondary/tertiary split inside a circle.
/// Primary takes full height (left column), secondary + tertiary split right.
class _SchemeSplitPainter extends CustomPainter {
  final Color primary, secondary, tertiary;

  _SchemeSplitPainter({
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midX = size.width / 2;
    final midY = size.height / 2;

    // Left half: primary
    canvas.drawPath(
      Path()..addRect(Rect.fromLTWH(0, 0, midX, size.height)),
      Paint()..color = primary,
    );

    // Right top: secondary
    canvas.drawPath(
      Path()..addRect(Rect.fromLTWH(midX, 0, midX, midY)),
      Paint()..color = secondary,
    );

    // Right bottom: tertiary
    canvas.drawPath(
      Path()..addRect(Rect.fromLTWH(midX, midY, midX, midY)),
      Paint()..color = tertiary,
    );
  }

  @override
  bool shouldRepaint(_SchemeSplitPainter old) =>
      primary != old.primary ||
      secondary != old.secondary ||
      tertiary != old.tertiary;
}

/// Circular checkmark indicator
class _SelectIcon extends StatelessWidget {
  const _SelectIcon();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.inversePrimary,
      shape: const CircleBorder(),
      child: Container(
        padding: const EdgeInsets.all(4),
        child: const Icon(Icons.check, size: 16),
      ),
    );
  }
}

// ============================================================================
// Control Widgets (extracted from settings_screen.dart)
// ============================================================================

/// Save one setting without overwriting independent daemon configuration.
Future<void> _saveConfigPatch(
  BuildContext context,
  WidgetRef ref,
  RuntimeConfigPatch patch,
) async {
  try {
    await ref.read(runtimeConfigNotifierProvider.notifier).patch(patch);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.settingsSaveFailed(e.toString())),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

/// Configured listener is separate from the current client destination.
class BindAddressControl extends ConsumerStatefulWidget {
  final RuntimeConfig config;
  const BindAddressControl({required this.config, super.key});

  @override
  ConsumerState<BindAddressControl> createState() => _BindAddressControlState();
}

class _BindAddressControlState extends ConsumerState<BindAddressControl> {
  final _controller = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.config.bindAddr ?? '';
  }

  @override
  void didUpdateWidget(covariant BindAddressControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Refresh pristine drafts, but never erase typing after another admin saves.
    if (_controller.text == (oldWidget.config.bindAddr ?? '') &&
        oldWidget.config.bindAddr != widget.config.bindAddr) {
      _controller.text = widget.config.bindAddr ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected ||
        connection.config.isLocalMode ||
        widget.config.bindAddr == null)
      return;
    final value = _controller.text.trim();
    if (value == widget.config.bindAddr) return;
    final error = validateBindAddress(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(runtimeConfigNotifierProvider.notifier)
          .patch(RuntimeConfigPatch(bindAddr: value));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.settingsBindAddressSaved)),
      );
    } catch (e) {
      if (mounted)
        setState(() => _error = context.l10n.settingsSaveFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final connection = ref.watch(connectionNotifierProvider);
    if (connection.config.isLocalMode) {
      return Text(l10n.settingsBindAddressLocalModeNote);
    }
    if (!connection.isConnected) {
      return Text(l10n.settingsBindAddressDisconnected);
    }
    if (widget.config.bindAddr == null) {
      return Text(l10n.settingsBindAddressNotReported);
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.settingsBindAddressLabel, style: theme.textTheme.labelMedium),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.link, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: !_saving,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    hintText: l10n.settingsBindAddressHint,
                    errorText: _error,
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: monoFontFamily,
                    fontFamilyFallback: kMonoFontFamilyFallback,
                  ),
                  onSubmitted: (_) => _save(),
                  onEditingComplete: () {
                    _save();
                    FocusScope.of(context).unfocus();
                  },
                  onTapOutside: (_) {
                    _save();
                    FocusScope.of(context).unfocus();
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Proxy mode dropdown — saves only proxy_mode.
class ProxyModeControl extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const ProxyModeControl({required this.configAsync});

  static const _options = ['auto', 'env', 'windows', 'none'];

  static String labelFor(AppLocalizations l10n, String mode) => switch (mode) {
    'auto' => l10n.settingsProxyModeAuto,
    'env' => l10n.settingsProxyModeEnv,
    'windows' => l10n.settingsProxyModeWindows,
    'none' => l10n.settingsProxyModeNone,
    _ => mode,
  };

  static String helpFor(AppLocalizations l10n, String mode) => switch (mode) {
    'auto' => l10n.settingsProxyModeAutoHelp,
    'env' => l10n.settingsProxyModeEnvHelp,
    'windows' => l10n.settingsProxyModeWindowsHelp,
    'none' => l10n.settingsProxyModeNoneHelp,
    _ => '',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        l10n.widgetError(e.toString()),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        final selected = _options.contains(config.proxyMode)
            ? config.proxyMode
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected,
                hint: Text(l10n.settingsSelectMode),
                isDense: true,
                isExpanded: true,
                items: _options
                    .map(
                      (mode) => DropdownMenuItem(
                        value: mode,
                        child: Text(labelFor(l10n, mode)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    _saveConfigPatch(
                      context,
                      ref,
                      RuntimeConfigPatch(proxyMode: value),
                    );
                  }
                },
              ),
            ),
            if (selected != null) ...[
              const SizedBox(height: 6),
              Text(
                helpFor(l10n, selected),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Log level dropdown — updates via config_provider.setLogLevel().
class LogLevelControl extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const LogLevelControl({required this.configAsync});

  static const _options = ['debug', 'info', 'warn', 'error'];

  static String labelFor(AppLocalizations l10n, String level) =>
      switch (level) {
        'debug' => l10n.settingsLogLevelDebug,
        'info' => l10n.settingsLogLevelInfo,
        'warn' => l10n.settingsLogLevelWarn,
        'error' => l10n.settingsLogLevelError,
        _ => level,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        l10n.widgetError(e.toString()),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        return DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _options.contains(config.logLevel) ? config.logLevel : null,
            hint: Text(l10n.settingsSelectLevel),
            isDense: true,
            isExpanded: true,
            items: _options
                .map(
                  (level) => DropdownMenuItem(
                    value: level,
                    child: Text(labelFor(l10n, level)),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                _saveConfigPatch(
                  context,
                  ref,
                  RuntimeConfigPatch(logLevel: value),
                );
              }
            },
          ),
        );
      },
    );
  }
}

/// Capture-payloads toggle.
class PayloadCaptureControl extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const PayloadCaptureControl({required this.configAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        l10n.widgetError(e.toString()),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        final isConnected = ref.watch(connectionNotifierProvider).isConnected;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.settingsPayloadCaptureTitle),
          subtitle: Text(
            config.capturePayloads
                ? l10n.settingsPayloadCaptureOn
                : l10n.settingsPayloadCaptureOff,
          ),
          value: config.capturePayloads,
          onChanged: !isConnected
              ? null
              : (v) {
                  _saveConfigPatch(
                    context,
                    ref,
                    RuntimeConfigPatch(capturePayloads: v),
                  );
                },
          thumbColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return context.accent;
            return null;
          }),
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected))
              return context.accent.withValues(alpha: 0.5);
            return null;
          }),
        );
      },
    );
  }
}

/// Retry-on-empty toggle.
class RetryControl extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const RetryControl({required this.configAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        l10n.widgetError(e.toString()),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        final isConnected = ref.watch(connectionNotifierProvider).isConnected;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.settingsRetryOnEmptyTitle),
          value: config.retryOnEmpty,
          onChanged: !isConnected
              ? null
              : (v) {
                  _saveConfigPatch(
                    context,
                    ref,
                    RuntimeConfigPatch(retryOnEmpty: v),
                  );
                },
          thumbColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return context.accent;
            return null;
          }),
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected))
              return context.accent.withValues(alpha: 0.5);
            return null;
          }),
        );
      },
    );
  }
}

/// Proxy API keys editor.
class ProxyApiKeysControl extends ConsumerStatefulWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const ProxyApiKeysControl({required this.configAsync});

  @override
  ConsumerState<ProxyApiKeysControl> createState() =>
      _ProxyApiKeysControlState();
}

class _ProxyApiKeysControlState extends ConsumerState<ProxyApiKeysControl> {
  List<String> _keys = const [];
  final Map<int, TextEditingController> _controllers = {};
  bool _initialized = false;
  bool _isSaving = false;

  void _ensureInitialized(List<String> serverKeys) {
    if (_initialized) return;
    _keys = List.of(serverKeys);
    _initialized = true;
  }

  TextEditingController _controllerFor(int i) {
    final existing = _controllers[i];
    if (existing != null && existing.text == _keys[i]) return existing;
    final c = TextEditingController(text: _keys[i]);
    _controllers[i] = c;
    return c;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    final cleaned = _keys
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();
    if (cleaned.length != _keys.where((k) => k.trim().isNotEmpty).length) {
      setState(() => _keys = cleaned);
    }
    setState(() => _isSaving = true);
    try {
      await ref
          .read(runtimeConfigNotifierProvider.notifier)
          .patch(RuntimeConfigPatch(proxyApiKeys: cleaned));
      if (!mounted) return;
      setState(() => _keys = List.of(cleaned));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.settingsProxyKeysSaved),
          duration: const Duration(seconds: 2),
        ),
      );
      await ref.read(runtimeConfigNotifierProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.settingsProxyKeysSaveFailed(e.toString())),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final isConnected = ref.watch(connectionNotifierProvider).isConnected;

    return widget.configAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        l10n.widgetError(e.toString()),
        style: theme.textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        _ensureInitialized(config.proxyApiKeys);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_keys.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.settingsProxyKeysEmpty,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else
              ...List.generate(_keys.length, (i) {
                final controller = _controllerFor(i);
                return Padding(
                  key: ValueKey('proxy-key-$i'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          enabled: isConnected && !_isSaving,
                          decoration: InputDecoration(
                            hintText: l10n.settingsApiKeyHint,
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) => _keys[i] = v,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        tooltip: l10n.settingsRemoveKey,
                        onPressed: (isConnected && !_isSaving)
                            ? () => setState(() {
                                _keys.removeAt(i);
                                for (final k
                                    in _controllers.keys
                                        .where((k) => k >= i)
                                        .toList()) {
                                  _controllers.remove(k)?.dispose();
                                }
                              })
                            : null,
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton.icon(
                  onPressed: (isConnected && !_isSaving)
                      ? () => setState(() => _keys.add(''))
                      : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.settingsAddApiKey),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: (isConnected && !_isSaving) ? _save : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: context.accent,
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l10n.actionSave),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Admin password field.
class AdminPasswordControl extends ConsumerStatefulWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const AdminPasswordControl({required this.configAsync});

  @override
  ConsumerState<AdminPasswordControl> createState() =>
      _AdminPasswordControlState();
}

class _AdminPasswordControlState extends ConsumerState<AdminPasswordControl> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _clearRequested = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    final clear = _clearRequested;
    final newPassword = _passwordController.text.trim();

    if (!clear) {
      if (newPassword.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.settingsPasswordEmpty),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }
      if (newPassword != _confirmController.text.trim()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.settingsPasswordMismatch),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      if (clear) {
        await ref
            .read(connectionNotifierProvider.notifier)
            .changeAdminPassword('');
      } else {
        await ref
            .read(connectionNotifierProvider.notifier)
            .changeAdminPassword(newPassword);
      }
      if (!mounted) return;
      _passwordController.clear();
      _confirmController.clear();
      setState(() => _clearRequested = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            clear
                ? context.l10n.settingsPasswordCleared
                : context.l10n.settingsPasswordUpdated,
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.settingsPasswordUpdateFailed(e.toString()),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final config = widget.configAsync.value;
    final isPasswordSet = config?.adminPasswordSet ?? false;
    final isConnected = ref.watch(connectionNotifierProvider).isConnected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _passwordController,
                obscureText: true,
                enabled: isConnected && !_isSaving,
                decoration: InputDecoration(
                  hintText: l10n.settingsNewPasswordHint,
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _confirmController,
                obscureText: true,
                enabled: isConnected && !_isSaving,
                decoration: InputDecoration(
                  hintText: l10n.settingsConfirmPasswordHint,
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: (_isSaving || !isConnected) ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: context.accent),
              child: _isSaving
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.settingsChangePassword),
            ),
          ],
        ),
        if (isPasswordSet) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Checkbox(
                value: _clearRequested,
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _clearRequested = v ?? false),
              ),
              Expanded(child: Text(l10n.settingsClearPassword)),
            ],
          ),
        ],
      ],
    );
  }
}

/// Theme selector
class ThemeControl extends ConsumerWidget {
  const ThemeControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final currentMode = ref.watch(
      themeSettingsProvider.select((state) => state.themeMode),
    );

    final items = [
      _ThemeModeOption(
        ThemeMode.system,
        Icons.auto_mode,
        l10n.settingsThemeAuto,
      ),
      _ThemeModeOption(
        ThemeMode.light,
        Icons.light_mode,
        l10n.settingsThemeLight,
      ),
      _ThemeModeOption(ThemeMode.dark, Icons.dark_mode, l10n.settingsThemeDark),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      spacing: 16,
      children: items.map((item) {
        final selected = item.mode == currentMode;
        return _SelectableCard(
          selected: selected,
          onTap: () {
            ref.read(themeSettingsProvider.notifier).setThemeMode(item.mode);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Flexible(
                  child: Icon(
                    item.icon,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(item.label)),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _ThemeModeOption {
  final ThemeMode mode;
  final IconData icon;
  final String label;

  const _ThemeModeOption(this.mode, this.icon, this.label);
}

/// Accent color picker — reads from unified themeSettingsProvider.
class AccentColorControl extends ConsumerWidget {
  const AccentColorControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final props = ref.watch(themeSettingsProvider);
    final currentArgb = props.primaryColor ?? defaultThemeSeed.toARGB32();
    return Wrap(
      alignment: WrapAlignment.start,
      spacing: 16,
      runSpacing: 12,
      children: accentPresets.map((preset) {
        final selected = preset.color.toARGB32() == currentArgb;
        return _AccentSwatch(
          color: preset.color,
          label: accentLabelOf(context.l10n, preset),
          selected: selected,
          onTap: () async {
            if (selected) return;
            await ref
                .read(themeSettingsProvider.notifier)
                .setPrimaryColor(preset.color.toARGB32());
          },
        );
      }).toList(),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AccentSwatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = selected ? scheme.onSurface : scheme.outlineVariant;
    return SizedBox(
      width: 72,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor, width: 2),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check, size: 20, color: scheme.onPrimary),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Language selector — follow system, English, or Simplified Chinese.
///
/// Mirrors [ThemeControl]'s card row so the two preference pickers in the
/// Application page look alike. The choice is applied by `TresorApp` through a
/// `Localizations.override`, so tapping a card rebuilds the whole UI at once.
class LanguageControl extends ConsumerWidget {
  const LanguageControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selected = ref.watch(localeSettingsProvider);

    final items = [
      (AppLanguage.system, Icons.auto_mode, l10n.languageSystem),
      (AppLanguage.english, Icons.language, l10n.languageEnglish),
      (AppLanguage.chinese, Icons.translate, l10n.languageChinese),
    ];

    return Wrap(
      spacing: 16,
      runSpacing: 12,
      children: items.map((item) {
        final (language, icon, label) = item;
        return _SelectableCard(
          selected: language == selected,
          onTap: () {
            ref.read(localeSettingsProvider.notifier).set(language);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Flexible(child: Text(label)),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Haptic feedback toggle.
class HapticFeedbackControl extends ConsumerWidget {
  const HapticFeedbackControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(hapticFeedbackProvider);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: enabled,
      title: Text(context.l10n.settingsHapticFeedbackTitle),
      secondary: const Icon(Icons.vibration_outlined),
      onChanged: (v) async {
        await ref.read(hapticFeedbackProvider.notifier).setEnabled(v);
        if (v) feedBack();
      },
    );
  }
}

/// Auto-launch toggle — only shown on desktop platforms.
///
/// Registers the app for OS-level auto-start (Windows scheduled task,
/// macOS LaunchAtLogin, Linux .desktop autostart file) via `launch_at_startup`.
class AutoLaunchControl extends ConsumerWidget {
  const AutoLaunchControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (!isDesktop) return const SizedBox.shrink();

    final enabled = ref.watch(autoLaunchProvider);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: enabled,
      title: Text(context.l10n.settingsAutoLaunchTitle),
      subtitle: Text(context.l10n.settingsAutoLaunchSubtitle),
      secondary: const Icon(Icons.play_arrow_rounded),
      onChanged: (v) {
        ref.read(autoLaunchProvider.notifier).setEnabled(v);
      },
    );
  }
}

/// Silent-launch toggle — only shown on desktop platforms.
///
/// When enabled, the app starts hidden (window not shown) and runs only
/// in the system tray. Users can later show the window by clicking the
/// tray icon or the "Show TresorOne" tray menu item.
///
/// When toggled at runtime, the window state changes immediately.
class SilentLaunchControl extends ConsumerStatefulWidget {
  const SilentLaunchControl();

  @override
  ConsumerState<SilentLaunchControl> createState() =>
      _SilentLaunchControlState();
}

class _SilentLaunchControlState extends ConsumerState<SilentLaunchControl> {
  bool _isSaving = false;

  Future<void> _onChanged(bool value) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      // Only persist the preference here. The window is hidden on the
      // *next* app launch (see AppInitializer in main.dart), so the
      // user never sees their settings screen disappear on them —
      // which previously looked like a crash.
      await ref.read(silentLaunchProvider.notifier).setEnabled(value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? context.l10n.settingsSilentLaunchEnabled
                : context.l10n.settingsSilentLaunchDisabled,
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (!isDesktop) return const SizedBox.shrink();

    final enabled = ref.watch(silentLaunchProvider);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: enabled,
      title: Text(context.l10n.settingsSilentLaunchTitle),
      subtitle: Text(context.l10n.settingsSilentLaunchSubtitle),
      secondary: const Icon(Icons.visibility_off),
      onChanged: _isSaving ? null : _onChanged,
    );
  }
}

/// Default tab dropdown.
class DefaultTabControl extends StatefulWidget {
  const DefaultTabControl();

  @override
  State<DefaultTabControl> createState() => _DefaultTabControlState();
}

class _DefaultTabControlState extends State<DefaultTabControl> {
  static const String _prefsKey = defaultTabKey;
  // Stable English identifiers — persisted to SharedPreferences and mapped to
  // routes by lib/utils/default_tab.dart. Never localize these values; only
  // the labels shown to the user are localized.
  static const _tabs = [
    'Dashboard',
    'Providers',
    'Aliases',
    'Rules',
    'Logs',
    'Settings',
  ];

  static String localizedLabel(AppLocalizations l10n, String tab) =>
      switch (tab) {
        'Dashboard' => l10n.navDashboard,
        'Providers' => l10n.navProviders,
        'Aliases' => l10n.navAliases,
        'Rules' => l10n.navRules,
        'Logs' => l10n.navLogs,
        'Settings' => l10n.navSettings,
        _ => tab,
      };

  String? _currentTab;

  @override
  void initState() {
    super.initState();
    _loadTab();
  }

  Future<void> _loadTab() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      // Existing installs still have the tab's pre-rename label ("Downstreams")
      // in prefs. Normalise it, or the dropdown below would be handed a value
      // that is not one of its items and assert.
      final stored = prefs.getString(_prefsKey);
      setState(
        () => _currentTab = stored == null
            ? 'Dashboard'
            : canonicalTabLabel(stored),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentTab == null) return const CircularProgressIndicator();
    final l10n = context.l10n;
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _currentTab,
        isDense: true,
        isExpanded: true,
        items: _tabs
            .map(
              (tab) => DropdownMenuItem(
                value: tab,
                child: Text(localizedLabel(l10n, tab)),
              ),
            )
            .toList(),
        onChanged: (value) async {
          if (value != null) {
            final ctx = context;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefsKey, value);
            // Keep the router's cached landing tab in step with the choice, so
            // the next connect lands on it without an app restart.
            cachedDefaultTabPath = defaultTabPathForLabel(value);
            if (!mounted) return;
            setState(() => _currentTab = value);
            ScaffoldMessenger.of(ctx).showSnackBar(
              SnackBar(
                content: Text(
                  ctx.l10n.settingsDefaultTabSet(
                    localizedLabel(ctx.l10n, value),
                  ),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        },
      ),
    );
  }
}

// ============================================================================
// Sub-page Wrappers
// ============================================================================

/// Base widget for settings sub-pages.
abstract class SettingsSubPage extends ConsumerWidget {
  const SettingsSubPage({super.key});

  String title(AppLocalizations l10n);
  Widget buildContent(BuildContext context, WidgetRef ref);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title(context.l10n)),
        automaticallyImplyLeading: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: buildContent(context, ref),
      ),
    );
  }
}

class ProxyModePage extends SettingsSubPage {
  const ProxyModePage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsOutboundProxyTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return ProxyModeControl(configAsync: configAsync);
  }
}

class ProxyApiKeysPage extends SettingsSubPage {
  const ProxyApiKeysPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsApiKeysTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return ProxyApiKeysControl(configAsync: configAsync);
  }
}

class LogLevelPage extends SettingsSubPage {
  const LogLevelPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsLogLevelTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return LogLevelControl(configAsync: configAsync);
  }
}

class PayloadCapturePage extends SettingsSubPage {
  const PayloadCapturePage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsPayloadCaptureTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return PayloadCaptureControl(configAsync: configAsync);
  }
}

class RetryPage extends SettingsSubPage {
  const RetryPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsRetryTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return RetryControl(configAsync: configAsync);
  }
}

class AdminPasswordPage extends SettingsSubPage {
  const AdminPasswordPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsAdminPasswordTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return AdminPasswordControl(configAsync: configAsync);
  }
}

class ThemePage extends SettingsSubPage {
  const ThemePage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsThemeTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final props = ref.watch(themeSettingsProvider);
    final currentArgb = props.primaryColor ?? defaultThemeSeed.toARGB32();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // === Theme Mode ===
        _SectionHeader(
          label: l10n.settingsThemeModeSection,
          icon: Icons.brightness_high,
        ),
        const SizedBox(height: 12),
        const ThemeControl(),
        const SizedBox(height: 16),

        // === Pure Black Mode ===
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 0),
          child: Row(
            children: [
              const Icon(Icons.contrast, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.settingsPureBlackMode,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Switch(
                value: props.pureBlack,
                onChanged: (value) {
                  ref.read(themeSettingsProvider.notifier).setPureBlack(value);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // === Theme Color ===
        _SectionHeader(
          label: l10n.settingsThemeColorSection,
          icon: Icons.palette,
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final columns = (constraints.maxWidth / 96).ceil().clamp(3, 6);
              final itemWidth =
                  (constraints.maxWidth - (columns - 1) * 16) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.start,
                children: accentPresets.map((preset) {
                  final selected = preset.color.toARGB32() == currentArgb;
                  return SizedBox(
                    width: itemWidth,
                    child: _ColorSchemeSwatch(
                      seedColor: preset.color,
                      label: accentLabelOf(l10n, preset),
                      selected: selected,
                      onTap: () async {
                        if (selected) return;
                        await ref
                            .read(themeSettingsProvider.notifier)
                            .setPrimaryColor(preset.color.toARGB32());
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // === Text Size ===
        _SectionHeader(
          label: l10n.settingsTextSizeSection,
          icon: Icons.text_fields,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Slider(
                min: 0.8,
                max: 1.4,
                divisions: 6,
                value: props.textScaleFactor,
                onChanged: (value) {
                  ref
                      .read(themeSettingsProvider.notifier)
                      .setTextScaleFactor(value);
                },
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${props.textScaleFactor.toStringAsFixed(1)}x',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class HapticFeedbackPage extends SettingsSubPage {
  const HapticFeedbackPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsHapticFeedbackTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) =>
      const HapticFeedbackControl();
}

class DefaultTabPage extends SettingsSubPage {
  const DefaultTabPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsDefaultTabTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) =>
      const DefaultTabControl();
}

// ============================================================================
// Merged Settings Pages
// ============================================================================

/// Basic Configuration — proxy, log level, payload capture, retry.
class BasicConfigurationPage extends SettingsSubPage {
  const BasicConfigurationPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsBasicConfigurationTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          label: l10n.settingsServerSection,
          icon: Icons.dns_outlined,
        ),
        const SizedBox(height: 8),
        BindAddressControl(
          key: ValueKey(ref.watch(connectionNotifierProvider).config.baseUrl),
          config: configAsync.value ?? const RuntimeConfig(proxyMode: 'auto'),
        ),
        const SizedBox(height: 20),
        _SectionHeader(
          label: l10n.settingsOutboundProxyTitle,
          icon: Icons.network_check,
        ),
        const SizedBox(height: 8),
        ProxyModeControl(configAsync: configAsync),
        const SizedBox(height: 20),

        _SectionHeader(
          label: l10n.settingsLogLevelTitle,
          icon: Icons.info_outline,
        ),
        const SizedBox(height: 8),
        LogLevelControl(configAsync: configAsync),
        const SizedBox(height: 20),

        _SectionHeader(
          label: l10n.settingsPayloadCaptureTitle,
          icon: Icons.download,
        ),
        const SizedBox(height: 8),
        PayloadCaptureControl(configAsync: configAsync),
        const SizedBox(height: 20),

        _SectionHeader(label: l10n.settingsRetryTitle, icon: Icons.replay),
        const SizedBox(height: 8),
        RetryControl(configAsync: configAsync),
      ],
    );
  }
}

/// Authentication — API keys, admin password.
class AuthenticationPage extends SettingsSubPage {
  const AuthenticationPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsAuthenticationTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(label: l10n.settingsApiKeysTitle, icon: Icons.token),
        const SizedBox(height: 8),
        ProxyApiKeysControl(configAsync: configAsync),
        const SizedBox(height: 20),

        _SectionHeader(
          label: l10n.settingsAdminPasswordTitle,
          icon: Icons.password,
        ),
        const SizedBox(height: 8),
        AdminPasswordControl(configAsync: configAsync),
      ],
    );
  }
}

/// Application — language, haptic feedback, auto launch, silent launch,
/// default tab.
class ApplicationPage extends SettingsSubPage {
  const ApplicationPage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsApplicationTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(label: l10n.languageTitle, icon: Icons.translate),
        const SizedBox(height: 12),
        const LanguageControl(),
        const SizedBox(height: 20),
        const HapticFeedbackControl(),
        const SizedBox(height: 20),
        const AutoLaunchControl(),
        const SizedBox(height: 20),
        const SilentLaunchControl(),
        const SizedBox(height: 20),
        _SectionHeader(label: l10n.settingsDefaultTabTitle, icon: Icons.tab),
        const SizedBox(height: 8),
        const DefaultTabControl(),
      ],
    );
  }
}

// ============================================================================
// Tresor Core — manage the local Tresor binary
// ============================================================================

/// Status + actions card for the locally installed Tresor daemon.
///
/// Reads everything from [localModeNotifierProvider] and dispatches back
/// through the same notifier. The control is stateful only so we can
/// drive button-level spinners and snackbar side effects; the actual
/// truth lives in [LocalModeState].
class TresorCoreControl extends ConsumerStatefulWidget {
  const TresorCoreControl({this.localModeSupported});

  /// Optional capability override for isolated widget tests.
  final bool? localModeSupported;

  @override
  ConsumerState<TresorCoreControl> createState() => _TresorCoreControlState();
}

class _TresorCoreControlState extends ConsumerState<TresorCoreControl> {
  bool get _supportsLocalMode =>
      widget.localModeSupported ??
      (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  @override
  void initState() {
    super.initState();
    if (!_supportsLocalMode) return;
    // Refresh installed version on mount so the page always shows the
    // disk truth (the initial provider state is "not installed").
    Future.microtask(
      () => ref
          .read(localModeNotifierProvider.notifier)
          .refreshInstalledVersion(),
    );
  }

  /// True when the latest known version differs from the installed one
  /// (both populated). Used to render the "update available" banner.
  bool _isUpdateAvailable(LocalModeState s) {
    final latest = s.latestVersion;
    final installed = s.installedVersion;
    if (latest == null || installed == null) return false;
    return latest != installed;
  }

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (error) {
      // [ErrorSnackbar] IS a [SnackBar] subclass — not a content widget.
      // Passing it as `content:` to another SnackBar nests two SnackBars
      // and triggers a null-check crash inside _SnackBarState.initState
      // (the inner one has no ScaffoldFeatureController to attach to).
      // So when error=true we hand ErrorSnackbar directly to the
      // messenger; otherwise we wrap a Text in a plain SnackBar.
      messenger.showSnackBar(ErrorSnackbar(message: message));
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(message), backgroundColor: context.accent),
    );
  }

  Future<void> _onCheckForUpdate() async {
    final notifier = ref.read(localModeNotifierProvider.notifier);
    await notifier.checkForUpdate();
    final state = ref.read(localModeNotifierProvider);
    if (!mounted) return;
    final l10n = context.l10n;
    final err = state.error;
    if (err != null && state.latestVersion == null) {
      _showSnack(l10n.tresorCheckFailed(err), error: true);
    } else if (state.latestVersion != null) {
      _showSnack(l10n.tresorLatestVersion(state.latestVersion!));
    }
  }

  Future<void> _onInstallOrReinstall() async {
    final notifier = ref.read(localModeNotifierProvider.notifier);
    final state = ref.read(localModeNotifierProvider);
    final hasBinary = state.hasBinary;

    // "Re-install Tresor" is a force re-install — it always re-downloads
    // and overwrites the binary, even when the version on disk matches
    // the latest release. This is the documented purpose of the
    // button: repair a corrupted install or re-fetch the exact same
    // version without going through the connect flow.

    // If the daemon is running, prompt the user before tearing it down.
    // Confirming stops the daemon silently (the provider's _runInstall
    // stops it internally) then installs.
    if (state.isRunning) {
      final l10n = context.l10n;
      final confirmed = await showConfirmDialog(
        context: context,
        title: l10n.tresorStopDaemonTitle,
        message: l10n.tresorStopDaemonMessage,
        confirmText: l10n.tresorStopAndUpdate,
        cancelText: l10n.actionCancel,
        destructive: false,
      );
      if (!confirmed || !mounted) return;
    }

    if (hasBinary) {
      await notifier.reinstall();
    } else {
      await notifier.installLatest();
    }

    if (!mounted) return;
    final after = ref.read(localModeNotifierProvider);
    final l10n = context.l10n;
    if (after.error != null) {
      _showSnack(l10n.tresorInstallFailed(after.error!), error: true);
    } else if (after.installedVersion != null) {
      _showSnack(
        hasBinary
            ? l10n.tresorReinstalled(after.installedVersion!)
            : l10n.tresorInstalled(after.installedVersion!),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!_supportsLocalMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            label: l10n.tresorLocalDaemonSection,
            icon: Icons.developer_board,
          ),
          const SizedBox(height: 12),
          Text(l10n.tresorLocalModeUnsupported),
        ],
      );
    }
    final theme = Theme.of(context);
    final state = ref.watch(localModeNotifierProvider);
    final scheme = theme.colorScheme;

    final isChecking = state.isCheckingUpdate;
    final isInstalling = state.isDownloading;
    final busy = isChecking || isInstalling;
    final canInstall = !busy;
    final updateAvailable = _isUpdateAvailable(state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          label: l10n.tresorLocalDaemonSection,
          icon: Icons.developer_board,
          tooltip: l10n.tresorLocalDaemonTooltip,
        ),
        const SizedBox(height: 12),

        // Installed / latest version card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.surfaceContainerHighest),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _VersionRow(
                label: l10n.tresorInstalledLabel,
                value: state.installedVersion ?? l10n.tresorNotInstalled,
                dim: state.installedVersion == null,
              ),
              const SizedBox(height: 6),
              _VersionRow(
                label: l10n.tresorLatestLabel,
                value: state.latestVersion ?? '—',
                dim: state.latestVersion == null,
              ),
              if (updateAvailable) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.arrow_circle_up_outlined,
                      size: 18,
                      color: context.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.tresorUpdateAvailable,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.accent,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (state.error != null) ...[
                const SizedBox(height: 10),
                Text(
                  state.error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Check for Update button
        OutlinedButton.icon(
          onPressed: busy ? null : _onCheckForUpdate,
          icon: isChecking
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_download_outlined, size: 18),
          label: Text(
            isChecking ? l10n.tresorChecking : l10n.tresorCheckForUpdate,
          ),
        ),

        const SizedBox(height: 12),

        // Install / Re-install primary action
        FilledButton.icon(
          onPressed: canInstall ? _onInstallOrReinstall : null,
          style: FilledButton.styleFrom(backgroundColor: context.accent),
          icon: isInstalling
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  state.hasBinary ? Icons.refresh : Icons.download_outlined,
                  size: 18,
                  color: Colors.white,
                ),
          label: Text(
            isInstalling
                ? l10n.tresorInstalling
                : (state.hasBinary ? l10n.tresorReinstall : l10n.tresorInstall),
          ),
        ),

        if (state.hasBinary) ...[
          const SizedBox(height: 8),
          Text(
            l10n.tresorReinstallNote(
              state.installedVersion ?? l10n.tresorUnknown,
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
  }
}

/// One row inside the status card — bold label + value.
class _VersionRow extends StatelessWidget {
  final String label;
  final String value;
  final bool dim;

  const _VersionRow({
    required this.label,
    required this.value,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              fontStyle: dim ? FontStyle.italic : FontStyle.normal,
              color: dim
                  ? theme.colorScheme.onSurface.withValues(alpha: 0.5)
                  : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tresor Core settings sub-page. Hosts the [TresorCoreControl].
class TresorCorePage extends SettingsSubPage {
  const TresorCorePage();

  @override
  String title(AppLocalizations l10n) => l10n.settingsTresorCoreTitle;

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [TresorCoreControl()],
    );
  }
}

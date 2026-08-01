import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/accent_palette.dart';
import '../../core/brand_colors.dart';
import '../../core/color_scheme_extension.dart';
import '../../core/http_client.dart';
import '../../core/scheme_variant.dart';
import '../../core/theme.dart';
import '../../models/runtime_config.dart';
import '../../providers/api_client_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/connection_provider.dart' hide ConnectionState;
import '../../providers/haptic_feedback_provider.dart';
import '../../providers/theme_settings_provider.dart';
import '../../utils/haptic_feedback.dart' show feedBack;

// ============================================================================
// Control Widgets (extracted from settings_screen.dart)
// ============================================================================

/// Proxy mode dropdown — updates via config_provider.update().
class ProxyModeControl extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const ProxyModeControl({required this.configAsync});

  static const _options = ['auto', 'env', 'windows', 'none'];

  static const _labels = <String, String>{
    'auto': 'Auto (default)',
    'env': 'Environment Variables Only',
    'windows': 'Windows System Proxy + Env Fallback',
    'none': 'None (Direct Connection)',
  };

  static const _helpTexts = <String, String>{
    'auto': 'Auto-detect: Windows system proxy → env vars → direct',
    'env': 'Use HTTP_PROXY/HTTPS_PROXY environment variables only',
    'windows': 'Windows system proxy first, then env vars as fallback',
    'none': 'Connect directly — no proxy used',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        'Error: $e',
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
                hint: const Text('Select mode'),
                isDense: true,
                isExpanded: true,
                items: _options
                    .map(
                      (mode) => DropdownMenuItem(
                        value: mode,
                        child: Text(_labels[mode] ?? mode),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(runtimeConfigNotifierProvider.notifier)
                        .update(config.copyWith(proxyMode: value));
                  }
                },
              ),
            ),
            if (selected != null && _helpTexts[selected] != null) ...[
              const SizedBox(height: 6),
              Text(
                _helpTexts[selected]!,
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
  static const _labels = <String, String>{
    'debug': 'Debug (traffic + system messages)',
    'info': 'Info (traffic only)',
    'warn': 'Warn',
    'error': 'Error only',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        'Error: $e',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        return DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _options.contains(config.logLevel) ? config.logLevel : null,
            hint: const Text('Select level'),
            isDense: true,
            isExpanded: true,
            items: _options
                .map(
                  (level) => DropdownMenuItem(
                    value: level,
                    child: Text(_labels[level] ?? level),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                ref
                    .read(runtimeConfigNotifierProvider.notifier)
                    .setLogLevel(value);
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
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        'Error: $e',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        final isConnected = ref.watch(connectionNotifierProvider).isConnected;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enable payload capture'),
          subtitle: Text(
            config.capturePayloads
                ? 'Capturing — log rows are clickable for inspection.'
                : 'Disabled — log rows are not clickable.',
          ),
          value: config.capturePayloads,
          onChanged: !isConnected
              ? null
              : (v) {
                  ref
                      .read(runtimeConfigNotifierProvider.notifier)
                      .update(config.copyWith(capturePayloads: v));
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
    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        'Error: $e',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        final isConnected = ref.watch(connectionNotifierProvider).isConnected;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Retry on empty response'),
          value: config.retryOnEmpty,
          onChanged: !isConnected
              ? null
              : (v) {
                  ref
                      .read(runtimeConfigNotifierProvider.notifier)
                      .update(config.copyWith(retryOnEmpty: v));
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
      await _putProxyKeys(cleaned);
      if (!mounted) return;
      setState(() => _keys = List.of(cleaned));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proxy API keys saved'),
          duration: Duration(seconds: 2),
        ),
      );
      await ref.read(runtimeConfigNotifierProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save proxy keys: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<RuntimeConfig> _putProxyKeys(List<String> keys) async {
    final client = ref.read(apiClientProvider);
    final response = await client.put(
      '/api/config',
      body: {'proxy_api_keys': keys},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return RuntimeConfig.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isConnected = ref.watch(connectionNotifierProvider).isConnected;

    return widget.configAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Error: $e',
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
                  'No API keys configured — all traffic is allowed.',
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
                          decoration: const InputDecoration(
                            hintText: 'API key',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) => _keys[i] = v,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        tooltip: 'Remove key',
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
                  label: const Text('Add API Key'),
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
                      : const Text('Save'),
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
          const SnackBar(
            content: Text('Password cannot be empty'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      if (newPassword != _confirmController.text.trim()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Passwords do not match'),
            duration: Duration(seconds: 2),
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
            clear ? 'Password cleared' : 'Password updated successfully',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update password: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                decoration: const InputDecoration(
                  hintText: 'New password',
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
                decoration: const InputDecoration(
                  hintText: 'Confirm password',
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
                  : const Text('Change'),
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
              const Expanded(
                child: Text('Clear password (allow login without password)'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Theme selector — reads from unified themeSettingsProvider.
class ThemeControl extends ConsumerWidget {
  const ThemeControl();

  String _themeModeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentMode = ref.watch(
      themeSettingsProvider.select((state) => state.themeMode),
    );
    return SegmentedButton<ThemeMode>(
      segments: const <ButtonSegment<ThemeMode>>[
        ButtonSegment(
          value: ThemeMode.light,
          label: Text('Light'),
          icon: Icon(Icons.wb_sunny_outlined),
        ),
        ButtonSegment(
          value: ThemeMode.dark,
          label: Text('Dark'),
          icon: Icon(Icons.nightlight_outlined),
        ),
        ButtonSegment(
          value: ThemeMode.system,
          label: Text('System'),
          icon: Icon(Icons.devices_outlined),
        ),
      ],
      selected: {currentMode},
      onSelectionChanged: (selected) async {
        final mode = selected.first;
        await ref
            .read(themeSettingsProvider.notifier)
            .setThemeMode(mode);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Theme set to ${_themeModeLabel(mode)}'),
            duration: const Duration(seconds: 2),
          ),
        );
      },
    );
  }
}

/// Accent color picker — reads from unified themeSettingsProvider.
class AccentColorControl extends ConsumerWidget {
  const AccentColorControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final props = ref.watch(themeSettingsProvider);
    final currentArgb = props.primaryColor ?? tresorAccent.toARGB32();
    return Wrap(
      alignment: WrapAlignment.start,
      spacing: 16,
      runSpacing: 12,
      children: accentPresets.map((entry) {
        final selected = entry.color.toARGB32() == currentArgb;
        return _AccentSwatch(
          color: entry.color,
          label: entry.label,
          selected: selected,
          onTap: () async {
            if (selected) return;
            await ref
                .read(themeSettingsProvider.notifier)
                .setPrimaryColor(entry.color.toARGB32());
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

/// Haptic feedback toggle.
class HapticFeedbackControl extends ConsumerWidget {
  const HapticFeedbackControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(hapticFeedbackProvider);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: enabled,
      title: const Text('Enable haptic feedback'),
      secondary: const Icon(Icons.vibration_outlined),
      onChanged: (v) async {
        await ref.read(hapticFeedbackProvider.notifier).setEnabled(v);
        if (v) feedBack();
      },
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
  static const String _prefsKey = 'default_tab';
  static const _tabs = [
    'Downstreams',
    'Aliases',
    'Rules',
    'Plugins',
    'Logs',
    'Settings',
  ];
  String? _currentTab;

  @override
  void initState() {
    super.initState();
    _loadTab();
  }

  Future<void> _loadTab() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _currentTab = prefs.getString(_prefsKey) ?? 'Downstreams');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentTab == null) return const CircularProgressIndicator();
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _currentTab,
        isDense: true,
        isExpanded: true,
        items: _tabs
            .map((tab) => DropdownMenuItem(value: tab, child: Text(tab)))
            .toList(),
        onChanged: (value) async {
          if (value != null) {
            final ctx = context;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefsKey, value);
            if (!mounted) return;
            setState(() => _currentTab = value);
            ScaffoldMessenger.of(ctx).showSnackBar(
              SnackBar(
                content: Text('Default tab set to $value'),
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

  String get title;
  Widget buildContent(BuildContext context, WidgetRef ref);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(title), automaticallyImplyLeading: true),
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
  String get title => 'Outbound Proxy';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return ProxyModeControl(configAsync: configAsync);
  }
}

class ProxyApiKeysPage extends SettingsSubPage {
  const ProxyApiKeysPage();

  @override
  String get title => 'API Keys';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return ProxyApiKeysControl(configAsync: configAsync);
  }
}

class LogLevelPage extends SettingsSubPage {
  const LogLevelPage();

  @override
  String get title => 'Log Level';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return LogLevelControl(configAsync: configAsync);
  }
}

class PayloadCapturePage extends SettingsSubPage {
  const PayloadCapturePage();

  @override
  String get title => 'Payload Capture';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return PayloadCaptureControl(configAsync: configAsync);
  }
}

class RetryPage extends SettingsSubPage {
  const RetryPage();

  @override
  String get title => 'Retry';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return RetryControl(configAsync: configAsync);
  }
}

class AdminPasswordPage extends SettingsSubPage {
  const AdminPasswordPage();

  @override
  String get title => 'Admin Password';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(runtimeConfigNotifierProvider);
    return AdminPasswordControl(configAsync: configAsync);
  }
}

class ThemePage extends SettingsSubPage {
  const ThemePage();

  @override
  String get title => 'Theme';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final props = ref.watch(themeSettingsProvider);
    final currentArgb = props.primaryColor ?? tresorAccent.toARGB32();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // === Appearance ===
        Text(
          'Theme mode',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 12),
        const ThemeControl(),
        const SizedBox(height: 20),

        // Pure black
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pure black mode'),
          subtitle: Text(
            'OLED optimization — forces surface to pure black',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          value: props.pureBlack,
          onChanged: (value) {
            ref.read(themeSettingsProvider.notifier).setPureBlack(value);
          },
        ),
        const SizedBox(height: 24),

        // === Accent Color ===
        Text(
          'Theme Color',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(
          'Material 3 theme seed color',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.start,
          spacing: 16,
          runSpacing: 12,
          children: accentPresets.map((entry) {
            final selected = entry.color.toARGB32() == currentArgb;
            return _AccentSwatch(
              color: entry.color,
              label: entry.label,
              selected: selected,
              onTap: () async {
                if (selected) return;
                await ref
                    .read(themeSettingsProvider.notifier)
                    .setPrimaryColor(entry.color.toARGB32());
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 20),

        // === Text Size ===
        Text(
          'Text Size',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(
          'Adjust text scaling (0.8x–1.4x)',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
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
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Scheme variant selector.
class _SchemeVariantControl extends ConsumerWidget {
  const _SchemeVariantControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentVariant = ref.watch(
      themeSettingsProvider.select((state) => state.schemeVariant),
    );
    return SegmentedButton<SchemeVariant>(
      segments: SchemeVariant.displayOrder
          .map((v) => ButtonSegment(value: v, label: Text(v.label)))
          .toList(),
      selected: {SchemeVariant.fromString(currentVariant)},
      onSelectionChanged: (selected) {
        ref
            .read(themeSettingsProvider.notifier)
            .setSchemeVariant(selected.first.name);
      },
    );
  }
}

/// Saved color swatch with select/remove actions.
class _SavedColorSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  const _SavedColorSwatch({
    required this.color,
    required this.selected,
    required this.onSelect,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = selected ? scheme.onSurface : scheme.outlineVariant;
    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          InkWell(
            onTap: onSelect,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 2),
              ),
              child: selected
                  ? Icon(Icons.check, size: 20, color: scheme.onPrimary)
                  : null,
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: InkWell(
              onTap: onRemove,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live color scheme preview.
class _ColorSchemePreview extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final props = ref.watch(themeSettingsProvider);
    final seed = props.primaryColor != null
        ? Color(props.primaryColor!)
        : tresorAccent;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: props.themeMode == ThemeMode.dark
          ? Brightness.dark
          : props.themeMode == ThemeMode.light
              ? Brightness.light
              : MediaQuery.platformBrightnessOf(context),
      dynamicSchemeVariant:
          SchemeVariant.fromString(props.schemeVariant).dynamicVariant,
    ).toPureBlack(props.pureBlack);

    final roles = [
      ('Primary', scheme.primary, scheme.onPrimary),
      ('Secondary', scheme.secondary, scheme.onSecondary),
      ('Tertiary', scheme.tertiary, scheme.onTertiary),
      ('Error', scheme.error, scheme.onError),
      ('Surface', scheme.surface, scheme.onSurface),
      ('Outline', scheme.outline, scheme.surface),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: roles.map((role) {
        final (label, bg, fg) = role;
        return Container(
          width: 80,
          height: 36,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: fg,
              fontSize: 10,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class HapticFeedbackPage extends SettingsSubPage {
  const HapticFeedbackPage();

  @override
  String get title => 'Haptic Feedback';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) =>
      const HapticFeedbackControl();
}

class DefaultTabPage extends SettingsSubPage {
  const DefaultTabPage();

  @override
  String get title => 'Default Tab';

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) =>
      const DefaultTabControl();
}

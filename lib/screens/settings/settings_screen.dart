import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/accent_palette.dart';
import '../../core/http_client.dart';
import '../../core/theme.dart';
import '../../models/runtime_config.dart';
import '../../providers/accent_seed_provider.dart';
import '../../providers/api_client_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/connection_provider.dart' hide ConnectionState;
import '../../providers/haptic_feedback_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/haptic_feedback.dart' show feedBack;

/// Settings screen with proxy mode, log level, admin password, default tab,
/// and theme toggle sections.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(runtimeConfigNotifierProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connection = ref.watch(connectionNotifierProvider);
    final configAsync = ref.watch(runtimeConfigNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            // Outbound Proxy section — controls how TresorOne forwards
            // requests to downstream LLM providers when an HTTP proxy is
            // involved.
            _SettingsSection(
              title: 'Outbound Proxy',
              subtitle:
                  'Controls how outbound requests to downstream LLM providers '
                  'are routed through HTTP proxies.',
              child: _ProxyModeDropdown(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Proxy Authentication (API keys) section
            _SettingsSection(
              title: 'API Keys For TresorOne',
              subtitle:
                  "API keys that you can use in LLM Apps (e.g., Claude Code, Codex, Cherry Studio) to access TresorOne. They are DIFFERENT from the API keys you specified in 'Downstreams' tab. They act as MAIN API keys: LLM Apps only need to know one of TresorOne's API keys, NOT any of the API key you specified in 'Downstreams' tab, to get access to downstream providers (Anthropic, OpenAI, etc.). Leave empty to allow LLM Apps to request TresorOne without any API key.",
              child: _ProxyApiKeysField(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Log Level section
            _SettingsSection(
              title: 'Log Level',
              child: _LogLevelDropdown(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Payload Capture section — gates whether the Logs tab's
            // rows are clickable for raw request/response inspection.
            // Disabled by default because each capture holds the full
            // pre-plugin body in memory.
            _SettingsSection(
              title: 'Payload Capture',
              subtitle:
                  'When enabled, TresorOne stores the raw incoming request and '
                  'downstream response bodies for the most recent 100 '
                  'requests. Click a row in the Logs tab to inspect. '
                  'Capture is always taken before any plugin runs.',
              child: _CapturePayloadsToggle(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Retry section — controls automatic retry behavior when a
            // downstream returns an empty response.
            _SettingsSection(
              title: 'Retry',
              subtitle:
                  'When the downstream LLM returns an empty response '
                  '(http-200 but no content generated, even if it has thinking '
                  'contents). Uses exponential backoff with up to 3 retries. '
                  'Note that it will not retry on non-http-200 responses, '
                  'since most LLM Apps already have well-designed non-http-200 '
                  'retry mechanisms.',
              child: _RetryOnEmptyToggle(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Admin Password section
            _SettingsSection(
              title: 'Admin Password',
              subtitle: connection.isConnected
                  ? 'Set or clear the admin password used to log in to this daemon.'
                  : 'Connect to a daemon to change the admin password.',
              child: _AdminPasswordField(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Default Tab section (local preference — not synced with server)
            _SettingsSection(
              title: 'Default Tab',
              child: const _DefaultTabDropdown(),
            ),
            const SizedBox(height: 16),
            // Accent Color section (local preference — not synced with server)
            _SettingsSection(
              title: 'Accent Color',
              subtitle:
                  'Choose the seed color used to generate the Material 3 theme.',
              child: const _AccentPicker(),
            ),
            const SizedBox(height: 16),
            // Haptic Feedback section (local preference — not synced with server)
            _SettingsSection(
              title: 'Haptic Feedback',
              subtitle:
                  'Triggers a light vibration on common actions (swipe-to-delete, '
                  'save buttons, successful operations). Make sure vibration is '
                  'enabled in your device system settings.',
              child: const _HapticFeedbackToggle(),
            ),
            const SizedBox(height: 16),
            // Theme section (local preference — not synced with server)
            _SettingsSection(title: 'Theme', child: const _ThemeSelector()),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

/// Section wrapper with a header and content area.
class _SettingsSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const _SettingsSection({
    required this.title,
    this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: context.accent,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Proxy mode dropdown — updates via config_provider.update().
class _ProxyModeDropdown extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _ProxyModeDropdown({required this.configAsync});

  /// Wire values sent to the daemon (must stay lowercase to match the
  /// /api/config contract — the server stores the raw value as a string
  /// and the outbound proxy package keys off these exact strings).
  static const _options = ['auto', 'env', 'windows', 'none'];

  /// User-facing labels keyed by wire value. Matches the labels in the
  /// upstream Tresor web UI's <option> tags (index.html #proxy-mode).
  static const _labels = <String, String>{
    'auto': 'Auto (default)',
    'env': 'Environment Variables Only',
    'windows': 'Windows System Proxy + Env Fallback',
    'none': 'None (Direct Connection)',
  };

  /// Per-mode explanation shown beneath the dropdown, mirroring the
  /// upstream web UI's proxyModeHelpTexts in app.js.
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
                items: _options.map((mode) {
                  return DropdownMenuItem(
                    value: mode,
                    child: Text(_labels[mode] ?? mode),
                  );
                }).toList(),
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
class _LogLevelDropdown extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _LogLevelDropdown({required this.configAsync});

  /// Wire values sent to the daemon (must stay lowercase to match the
  /// /api/log_level contract).
  static const _options = ['debug', 'info', 'warn', 'error'];

  /// User-facing labels keyed by wire value. The labels describe what
  /// each level captures (so users can pick an appropriate verbosity
  /// without guessing at INFO/DEBUG semantics).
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
            items: _options.map((level) {
              return DropdownMenuItem(
                value: level,
                child: Text(_labels[level] ?? level),
              );
            }).toList(),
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

/// Capture-payloads toggle. Persists via PUT /api/config. Mirrors the
/// upstream web admin's "Payload Capture" checkbox.
class _CapturePayloadsToggle extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _CapturePayloadsToggle({required this.configAsync});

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
        // Use a SwitchListTile (instead of a CheckboxListTile) so this
        // control matches the visual style of the Rules list's inline
        // enable switch. The accent color is re-applied via state
        // properties so it matches the rest of the app's theme.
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
            if (states.contains(WidgetState.selected)) {
              return context.accent.withValues(alpha: 0.5);
            }
            return null;
          }),
        );
      },
    );
  }
}

/// Retry-on-empty toggle. Persists via PUT /api/config. Mirrors the
/// upstream web admin's "Retry on empty response" checkbox.
class _RetryOnEmptyToggle extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _RetryOnEmptyToggle({required this.configAsync});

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
            if (states.contains(WidgetState.selected)) {
              return context.accent.withValues(alpha: 0.5);
            }
            return null;
          }),
        );
      },
    );
  }
}

/// Proxy API keys editor. Each key is a row with a text field and a
/// remove button. Add a new empty row with the "Add API Key" button.
/// Saving replaces the full list on the server via PUT /api/config.
class _ProxyApiKeysField extends ConsumerStatefulWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _ProxyApiKeysField({required this.configAsync});

  @override
  ConsumerState<_ProxyApiKeysField> createState() => _ProxyApiKeysFieldState();
}

class _ProxyApiKeysFieldState extends ConsumerState<_ProxyApiKeysField> {
  /// Local working copy of the keys list. The server is the source of
  /// truth on initial load; subsequent edits mutate this list and are
  /// persisted on Save.
  List<String> _keys = const [];
  final Map<int, TextEditingController> _controllers = {};
  bool _initialized = false;
  bool _isSaving = false;

  void _ensureInitialized(List<String> serverKeys) {
    if (_initialized) return;
    _keys = List.of(serverKeys);
    _initialized = true;
  }

  /// Lazily create (or recreate after a row swap) the controller for a
  /// given row index, so that text-field state survives unrelated
  /// rebuilds.
  TextEditingController _controllerFor(int i) {
    final existing = _controllers[i];
    if (existing != null && existing.text == _keys[i]) return existing;
    final c = TextEditingController(text: _keys[i]);
    _controllers[i] = c;
    return c;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    // Drop blank rows silently — they don't represent valid keys.
    final cleaned = _keys
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();
    if (cleaned.length != _keys.where((k) => k.trim().isNotEmpty).length) {
      setState(() => _keys = cleaned);
    }

    setState(() => _isSaving = true);
    try {
      // PUT the full list — server replaces wholesale. We bypass
      // ConfigService.update() because it omits empty proxy_api_keys
      // arrays; we want to send the exact list the user provided.
      await _putProxyKeys(cleaned);
      if (!mounted) return;
      setState(() => _keys = List.of(cleaned));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proxy API keys saved'),
          duration: Duration(seconds: 2),
        ),
      );
      // Refresh the parent runtime config so any consumers see the new state.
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

  /// PUT proxy_api_keys to /api/config. Bypasses ConfigService.update()
  /// because that helper skips empty `proxy_api_keys` arrays.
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
                          // Proxy API keys are long opaque strings
                          // (e.g. "sk-…"). Masking makes them impossible
                          // to edit; the web UI shows them in plain text.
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
                                // After remove, all controllers at
                                // indices >= i are stale (their text
                                // now maps to a different row). Drop
                                // them so _controllerFor rebuilds.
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

/// Admin password field with masked input, confirm field, and change/clear.
class _AdminPasswordField extends ConsumerStatefulWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _AdminPasswordField({required this.configAsync});

  @override
  ConsumerState<_AdminPasswordField> createState() =>
      _AdminPasswordFieldState();
}

class _AdminPasswordFieldState extends ConsumerState<_AdminPasswordField> {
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
        // Clear by sending an empty password — the server treats this as
        // "unset the password". Use changeAdminPassword with an empty
        // string; the provider's re-auth flow handles the case where
        // the daemon no longer requires auth.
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

/// Default tab dropdown — local preference stored in SharedPreferences.
class _DefaultTabDropdown extends StatefulWidget {
  const _DefaultTabDropdown();

  @override
  State<_DefaultTabDropdown> createState() => _DefaultTabDropdownState();
}

class _DefaultTabDropdownState extends State<_DefaultTabDropdown> {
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
      setState(() {
        _currentTab = prefs.getString(_prefsKey) ?? 'Downstreams';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentTab == null) {
      return const CircularProgressIndicator();
    }

    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _currentTab,
        isDense: true,
        isExpanded: true,
        items: _tabs.map((tab) {
          return DropdownMenuItem(value: tab, child: Text(tab));
        }).toList(),
        onChanged: (value) async {
          if (value != null) {
            final ctx = context;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefsKey, value);

            if (!mounted) return;
            setState(() {
              _currentTab = value;
            });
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

/// Theme toggle: light / dark / system — local preference only.
/// Stored in SharedPreferences via [themeModeProvider]; does not affect server config.
class _ThemeSelector extends ConsumerWidget {
  const _ThemeSelector();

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
    final currentMode = ref.watch(themeModeProvider);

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
        await ref.read(themeModeProvider.notifier).setThemeMode(mode);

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

/// Accent color picker — a Wrap of tappable swatches. Stored in
/// SharedPreferences via [accentSeedProvider]; does not affect server config.
///
/// Mirrors the PiliPlus color_select grid: each preset shows a colored
/// circle with a label below; the active one gets a check mark overlay.
class _AccentPicker extends ConsumerWidget {
  const _AccentPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(accentSeedProvider);

    return Wrap(
      alignment: WrapAlignment.start,
      spacing: 16,
      runSpacing: 12,
      children: accentPresets.map((entry) {
        final selected = entry.color.toARGB32() == current.toARGB32();
        return _AccentSwatch(
          color: entry.color,
          label: entry.label,
          selected: selected,
          onTap: () async {
            if (selected) return;
            await ref.read(accentSeedProvider.notifier).setAccent(entry.color);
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

/// Haptic-feedback toggle — local preference stored in SharedPreferences via
/// [hapticFeedbackProvider]; does not affect server config. When the user
/// flips the switch ON, a single confirmation pulse fires so they can feel
/// the feedback they're enabling.
class _HapticFeedbackToggle extends ConsumerWidget {
  const _HapticFeedbackToggle();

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
        // Confirm the new setting with a single pulse so the user can
        // immediately feel that haptics are now active.
        if (v) feedBack();
      },
    );
  }
}

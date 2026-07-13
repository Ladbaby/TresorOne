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
import '../../providers/icon_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/connection_indicator.dart';

/// Settings screen with proxy mode, log level, admin password, default tab,
/// server info, and theme toggle sections.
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
            // Connection indicator
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: ConnectionIndicator(
                host: connection.config.baseUrl,
                isConnected: connection.isConnected,
              ),
            ),
            // Proxy Mode section
            _SettingsSection(
              title: 'Proxy Mode',
              child: _ProxyModeDropdown(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Proxy Authentication (API keys) section
            _SettingsSection(
              title: 'Proxy Authentication',
              subtitle:
                  'API keys that clients must send (Authorization: Bearer or x-api-key). '
                  'Leave empty to allow all traffic.',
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
                  'When enabled, Tresor stores the raw incoming request and '
                  'downstream response bodies for the most recent 100 '
                  'requests. Click a row in the Logs tab to inspect. '
                  'Capture is always taken before any plugin runs.',
              child: _CapturePayloadsToggle(configAsync: configAsync),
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
              title: 'Default Tab (local preference)',
              child: const _DefaultTabDropdown(),
            ),
            const SizedBox(height: 16),
            const SizedBox(height: 16),
            // Icon Index section — exposes the daemon's CDN icon catalog
            // status and lets the user force a refresh after adding a
            // brand-new model id that the cached index doesn't know yet.
            _SettingsSection(
              title: 'Model Icons',
              subtitle:
                  'CDN-backed icons for model IDs. Local fallback is used '
                  'while offline or when the daemon is unreachable.',
              child: const _IconIndexPanel(),
            ),
            const SizedBox(height: 16),
            // Server Info section
            _SettingsSection(
              title: 'Server Info',
              child: _ServerInfo(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Accent Color section (local preference — not synced with server)
            _SettingsSection(
              title: 'Accent Color (local preference)',
              subtitle:
                  'Choose the seed color used to generate the Material 3 theme.',
              child: const _AccentPicker(),
            ),
            const SizedBox(height: 16),
            // Theme section (local preference — not synced with server)
            _SettingsSection(
              title: 'Theme (local preference)',
              child: const _ThemeSelector(),
            ),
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

  static const _options = ['auto', 'env', 'windows', 'none'];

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
            value: _options.contains(config.proxyMode)
                ? config.proxyMode
                : null,
            hint: const Text('Select mode'),
            isDense: true,
            isExpanded: true,
            items: _options.map((mode) {
              return DropdownMenuItem(
                value: mode,
                child: Text(mode.toUpperCase()),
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
        );
      },
    );
  }
}

/// Log level dropdown — updates via config_provider.setLogLevel().
class _LogLevelDropdown extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _LogLevelDropdown({required this.configAsync});

  static const _options = ['debug', 'info', 'warn', 'error'];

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
                child: Text(level.toUpperCase()),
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
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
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
                      .update(config.copyWith(capturePayloads: v ?? false));
                },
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
      // Refresh the parent runtime config so the Server Info section
      // (and any other consumers) see the new state.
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

/// Server info — read-only display of runtime config and connection details.
class _ServerInfo extends ConsumerWidget {
  final AsyncValue<RuntimeConfig> configAsync;

  const _ServerInfo({required this.configAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionNotifierProvider);

    if (!connection.isConnected) {
      return Text(
        'Not connected',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.grey),
      );
    }

    return configAsync.when(
      loading: () => const CircularProgressIndicator(),
      error: (e, _) => Text(
        'Error loading config: $e',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.red),
      ),
      data: (config) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow(
              label: 'Proxy Mode',
              value: config.proxyMode.toUpperCase(),
            ),
            const SizedBox(height: 4),
            _InfoRow(
              label: 'Log Level',
              value: (config.logLevel ?? 'info').toUpperCase(),
            ),
            const SizedBox(height: 4),
            _InfoRow(
              label: 'Auth Enabled',
              value: config.adminPasswordSet ? 'Yes' : 'No',
            ),
            const SizedBox(height: 4),
            _InfoRow(
              label: 'Capture Payloads',
              value: config.capturePayloads ? 'Yes' : 'No',
            ),
            const SizedBox(height: 4),
            _InfoRow(label: 'Connection', value: connection.config.baseUrl),
          ],
        );
      },
    );
  }
}

/// Icon index status + manual refresh. Lets the user surface the
/// daemon's CDN icon catalog state without opening DevTools. A failed
/// refresh is rendered inline (no dialog spam).
class _IconIndexPanel extends ConsumerStatefulWidget {
  const _IconIndexPanel();

  @override
  ConsumerState<_IconIndexPanel> createState() => _IconIndexPanelState();
}

class _IconIndexPanelState extends ConsumerState<_IconIndexPanel> {
  bool _isRefreshing = false;
  String? _toast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = ref.watch(iconIndexInfoProvider);
    final connection = ref.watch(connectionNotifierProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!connection.isConnected)
          Text(
            'Not connected',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
            ),
          )
        else if (status.ready) ...[
          _InfoRow(label: 'Catalog version', value: status.version),
          const SizedBox(height: 4),
          _InfoRow(label: 'Slugs', value: status.slugCount.toString()),
          if (status.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last error: ${status.lastError}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ] else
          Text(
            'Index not populated yet. Click Refresh to fetch the catalog.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
            ),
          ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FilledButton.tonalIcon(
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 16),
              label: Text(_isRefreshing ? 'Refreshing…' : 'Refresh icons'),
              onPressed: (connection.isConnected || _isRefreshing)
                  ? () => _refresh()
                  : null,
            ),
          ],
        ),
        if (_toast != null) ...[
          const SizedBox(height: 8),
          Text(
            _toast!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _refresh() async {
    setState(() {
      _isRefreshing = true;
      _toast = null;
    });
    try {
      await ref.read(iconIndexInfoProvider.notifier).refresh();
      final status = ref.read(iconIndexInfoProvider);
      if (!mounted) return;
      setState(() {
        _toast = status.ready
            ? 'Refreshed: ${status.slugCount} slugs available.'
            : 'Refresh finished but the index is empty.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _toast = 'Refresh failed: $e');
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }
}

/// Single row of label-value pair for info display.
class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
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

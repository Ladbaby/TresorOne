import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../models/runtime_config.dart';
import '../../providers/config_provider.dart';
import '../../providers/connection_provider.dart' hide ConnectionState;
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
    final isRemoteMode = !connection.config.isLocalMode;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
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
            // Log Level section
            _SettingsSection(
              title: 'Log Level',
              child: _LogLevelDropdown(configAsync: configAsync),
            ),
            const SizedBox(height: 16),
            // Admin Password section (remote mode only)
            if (isRemoteMode) ...[
              _SettingsSection(
                title: 'Admin Password',
                child: const _AdminPasswordField(),
              ),
              const SizedBox(height: 16),
            ],
            // Default Tab section (local preference — not synced with server)
            _SettingsSection(
              title: 'Default Tab (local preference)',
              child: const _DefaultTabDropdown(),
            ),
            const SizedBox(height: 16),
            // Server Info section
            _SettingsSection(
              title: 'Server Info',
              child: _ServerInfo(configAsync: configAsync),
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
  final Widget child;

  const _SettingsSection({required this.title, required this.child});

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
                color: tresorAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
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

/// Admin password field with masked input and change button.
/// For remote mode: changes the remote daemon's admin password.
class _AdminPasswordField extends ConsumerStatefulWidget {
  const _AdminPasswordField();

  @override
  ConsumerState<_AdminPasswordField> createState() =>
      _AdminPasswordFieldState();
}

class _AdminPasswordFieldState extends ConsumerState<_AdminPasswordField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            obscureText: true,
            decoration: const InputDecoration(
              hintText: 'Enter new password',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          onPressed: () async {
            final newPass = _controller.text.trim();
            if (newPass.isEmpty) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Password cannot be empty'),
                  duration: Duration(seconds: 2),
                ),
              );
              return;
            }

            await ref
                .read(connectionNotifierProvider.notifier)
                .changeAdminPassword(newPass);

            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Password updated successfully'),
                duration: Duration(seconds: 3),
              ),
            );

            // Clear the field after successful change
            _controller.clear();
          },
          child: const Text('Change'),
        ),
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
            _InfoRow(label: 'Connection', value: connection.config.baseUrl),
          ],
        );
      },
    );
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

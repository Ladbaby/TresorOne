import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../providers/config_provider.dart';
import '../../providers/local_mode_provider.dart';
import '../../widgets/more_section.dart';
import '../../widgets/settings_entry.dart';
import 'settings_pages.dart';

/// Settings screen with flat list layout.
///
/// On mobile: "More" section at top (Logs, About), followed by all settings
/// as entry tiles that navigate to sub-pages.
/// On desktop/tablet: no "More" section; settings entries still navigate to
/// sub-pages for consistency.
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
    // Detect mobile layout at the shared dashboard breakpoint.
    final isMobile =
        MediaQuery.sizeOf(context).width < Constants.mobileBreakpoint;

    // Build the flat list of widgets for the ListView.
    final List<Widget> items = [];

    // === More section (mobile only) ===
    if (isMobile) {
      items.add(
        MoreSectionHeader(
          title: 'More',
          subtitle: 'Additional pages not shown in the bottom navigation.',
        ),
      );
      items.add(
        MoreNavigationItem(
          label: 'Logs',
          subtitle: 'View real-time request logs',
          icon: Icons.list_alt_outlined,
          onTap: () => context.push('/settings/logs'),
        ),
      );
      items.add(const Divider(height: 1));
      items.add(
        MoreNavigationItem(
          label: 'About',
          subtitle: 'App version, build info, and links',
          icon: Icons.info_outline,
          onTap: () => context.push('/settings/about'),
        ),
      );
    }

    // === Settings section ===
    items.add(
      MoreSectionHeader(
        title: 'Settings',
        subtitle: 'Configure TresorOne and the daemon.',
      ),
    );

    // Merged groups: each opens a sub-page listing its constituent controls.
    items.add(
      SettingsEntry(
        title: 'Basic Configuration',
        subtitle: 'Proxy, log level, payload capture, retry',
        icon: Icons.settings_input_component,
        onTap: () =>
            context.push<SettingsSubPage>('/settings/basic-configuration'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Authentication',
        subtitle: 'API keys and admin password',
        icon: Icons.lock_outline,
        onTap: () => context.push<SettingsSubPage>('/settings/authentication'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Theme',
        subtitle: 'Light, Dark, or System',
        icon: Icons.palette,
        onTap: () => context.push<SettingsSubPage>('/settings/theme'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Application',
        subtitle: 'Haptic feedback, auto & silent launch',
        icon: Icons.apps,
        onTap: () => context.push<SettingsSubPage>('/settings/application'),
      ),
    );
    if (ref.watch(localModeSupportedProvider)) {
      items.add(const Divider(height: 1));
      items.add(
        SettingsEntry(
          title: 'Tresor Core',
          subtitle: 'Install, update, and manage the local daemon',
          icon: Icons.developer_board,
          onTap: () => context.push<SettingsSubPage>('/settings/tresor-core'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, index) => items[index],
        padding: const EdgeInsets.only(bottom: 20),
      ),
    );
  }
}

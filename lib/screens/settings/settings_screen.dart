import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/config_provider.dart';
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
    // Detect mobile layout (< 600px matches the dashboard mobile breakpoint)
    final isMobile = MediaQuery.sizeOf(context).width < 600;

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

    // Each setting is a clean ListTile entry that pushes a sub-page.
    items.add(
      SettingsEntry(
        title: 'Outbound Proxy',
        subtitle: 'Proxy routing mode',
        icon: Icons.network_check,
        onTap: () => context.push<SettingsSubPage>('/settings/proxy-mode'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'API Keys',
        subtitle: 'Keys for LLM Apps to access TresorOne',
        icon: Icons.token,
        onTap: () => context.push<SettingsSubPage>('/settings/api-keys'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Log Level',
        subtitle: 'Verbosity level',
        icon: Icons.info_outline,
        onTap: () => context.push<SettingsSubPage>('/settings/log-level'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Payload Capture',
        subtitle: 'Request/response bodies',
        icon: Icons.download,
        onTap: () => context.push<SettingsSubPage>('/settings/payload-capture'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Retry',
        subtitle: 'Empty response retries',
        icon: Icons.replay,
        onTap: () => context.push<SettingsSubPage>('/settings/retry'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Admin Password',
        subtitle: 'Daemon authentication',
        icon: Icons.password,
        onTap: () => context.push<SettingsSubPage>('/settings/admin-password'),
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
        title: 'Accent Color',
        subtitle: 'M3 theme seed color',
        icon: Icons.color_lens,
        onTap: () => context.push<SettingsSubPage>('/settings/accent-color'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Haptic Feedback',
        subtitle: 'Touch vibration',
        icon: Icons.vibration,
        onTap: () => context.push<SettingsSubPage>('/settings/haptic-feedback'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: 'Default Tab',
        subtitle: 'Startup tab selection',
        icon: Icons.tab,
        onTap: () => context.push<SettingsSubPage>('/settings/default-tab'),
      ),
    );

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

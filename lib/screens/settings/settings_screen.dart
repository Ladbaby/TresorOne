import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../l10n/l10n.dart';
import '../../providers/client_profiles_provider.dart';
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
    final l10n = context.l10n;
    // Detect mobile layout at the shared dashboard breakpoint.
    final isMobile =
        MediaQuery.sizeOf(context).width < Constants.mobileBreakpoint;

    // Build the flat list of widgets for the ListView.
    final List<Widget> items = [];

    // === More section (mobile only) ===
    if (isMobile) {
      items.add(
        MoreSectionHeader(
          title: l10n.settingsMoreTitle,
          subtitle: l10n.settingsMoreSubtitle,
        ),
      );
      items.add(
        MoreNavigationItem(
          label: l10n.navLogs,
          subtitle: l10n.settingsMoreLogsSubtitle,
          icon: Icons.list_alt_outlined,
          onTap: () => context.push('/settings/logs'),
        ),
      );
      items.add(const Divider(height: 1));
      items.add(
        MoreNavigationItem(
          label: l10n.navAbout,
          subtitle: l10n.settingsMoreAboutSubtitle,
          icon: Icons.info_outline,
          onTap: () => context.push('/settings/about'),
        ),
      );
    }

    // === Settings section ===
    items.add(
      MoreSectionHeader(
        title: l10n.navSettings,
        subtitle: l10n.settingsSectionSubtitle,
      ),
    );

    // Merged groups: each opens a sub-page listing its constituent controls.
    items.add(
      SettingsEntry(
        title: l10n.settingsBasicConfigurationTitle,
        subtitle: l10n.settingsBasicConfigurationSubtitle,
        icon: Icons.settings_input_component,
        onTap: () =>
            context.push<SettingsSubPage>('/settings/basic-configuration'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: l10n.settingsAuthenticationTitle,
        subtitle: l10n.settingsAuthenticationSubtitle,
        icon: Icons.lock_outline,
        onTap: () => context.push<SettingsSubPage>('/settings/authentication'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: l10n.settingsThemeTitle,
        subtitle: l10n.settingsThemeSubtitle,
        icon: Icons.palette,
        onTap: () => context.push<SettingsSubPage>('/settings/theme'),
      ),
    );
    items.add(const Divider(height: 1));

    items.add(
      SettingsEntry(
        title: l10n.settingsApplicationTitle,
        subtitle: l10n.settingsApplicationSubtitle,
        icon: Icons.apps,
        onTap: () => context.push<SettingsSubPage>('/settings/application'),
      ),
    );
    if (ref.watch(clientProfilesSupportedProvider)) {
      items.add(const Divider(height: 1));
      items.add(
        SettingsEntry(
          title: l10n.settingsClientProfilesTitle,
          subtitle: l10n.settingsClientProfilesSubtitle,
          icon: Icons.terminal,
          onTap: () =>
              context.push<SettingsSubPage>('/settings/client-profiles'),
        ),
      );
    }
    if (ref.watch(localModeSupportedProvider)) {
      items.add(const Divider(height: 1));
      items.add(
        SettingsEntry(
          title: l10n.settingsTresorCoreTitle,
          subtitle: l10n.settingsTresorCoreSubtitle,
          icon: Icons.developer_board,
          onTap: () => context.push<SettingsSubPage>('/settings/tresor-core'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      body: ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, index) => items[index],
        padding: const EdgeInsets.only(bottom: 20),
      ),
    );
  }
}

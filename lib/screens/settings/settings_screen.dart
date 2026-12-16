import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants.dart';
import '../../l10n/l10n.dart';
import '../../providers/client_profiles_provider.dart';
import '../../providers/config_provider.dart';
import '../../providers/local_mode_provider.dart';
import '../../providers/mcp_servers_provider.dart';
import '../../providers/skills_provider.dart';
import '../../widgets/more_section.dart';
import '../../widgets/settings_entry.dart';
import 'settings_pages.dart';

/// One navigable settings row plus the route it pushes.
class _SettingsNav {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  const _SettingsNav(this.title, this.subtitle, this.icon, this.route);
}

/// Appends a titled section to [items].
///
/// Dividers go *between* rows rather than after each one, and a section whose
/// entries were all filtered out by a capability gate vanishes entirely — no
/// header, no divider. Both matter: the previous hand-spliced `items.add(const
/// Divider())` calls happened to work for two sections and would not have
/// survived a third.
void _addSection(
  List<Widget> items, {
  required String title,
  required String? subtitle,
  required List<_SettingsNav> entries,
  required void Function(_SettingsNav) onTap,
}) {
  if (entries.isEmpty) return;
  items.add(MoreSectionHeader(title: title, subtitle: subtitle));
  for (var i = 0; i < entries.length; i++) {
    if (i > 0) items.add(const Divider(height: 1));
    final row = entries[i];
    items.add(
      SettingsEntry(
        title: row.title,
        subtitle: row.subtitle,
        icon: row.icon,
        onTap: () => onTap(row),
      ),
    );
  }
}

/// Settings screen with flat list layout.
///
/// On mobile: "More" section at top (Logs, About). On every platform:
/// "Utilities" (machine-local tools: LLM Apps, Skills, MCP servers), then
/// "Settings". Each entry navigates to a sub-page.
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
    void push(_SettingsNav row) => context.push<SettingsSubPage>(row.route);

    if (isMobile) {
      _addSection(
        items,
        title: l10n.settingsMoreTitle,
        subtitle: l10n.settingsMoreSubtitle,
        onTap: push,
        entries: [
          _SettingsNav(
            l10n.navLogs,
            l10n.settingsMoreLogsSubtitle,
            Icons.list_alt_outlined,
            '/settings/logs',
          ),
          _SettingsNav(
            l10n.navAbout,
            l10n.settingsMoreAboutSubtitle,
            Icons.info_outline,
            '/settings/about',
          ),
        ],
      );
    }

    // === Utilities: tools that live on this machine, not in the daemon ===
    _addSection(
      items,
      title: l10n.settingsUtilitiesTitle,
      subtitle: l10n.settingsUtilitiesSubtitle,
      onTap: push,
      entries: [
        if (ref.watch(clientProfilesSupportedProvider))
          _SettingsNav(
            l10n.settingsClientProfilesTitle,
            l10n.settingsClientProfilesSubtitle,
            Icons.terminal,
            '/settings/client-profiles',
          ),
        if (ref.watch(skillsSupportedProvider))
          _SettingsNav(
            l10n.settingsSkillsTitle,
            l10n.settingsSkillsSubtitle,
            Icons.extension_outlined,
            '/settings/skills',
          ),
        if (ref.watch(mcpSupportedProvider))
          _SettingsNav(
            l10n.settingsMcpServersTitle,
            l10n.settingsMcpServersSubtitle,
            Icons.hub_outlined,
            '/settings/mcp-servers',
          ),
      ],
    );

    // === Settings ===
    _addSection(
      items,
      title: l10n.navSettings,
      subtitle: l10n.settingsSectionSubtitle,
      onTap: push,
      entries: [
        _SettingsNav(
          l10n.settingsBasicConfigurationTitle,
          l10n.settingsBasicConfigurationSubtitle,
          Icons.settings_input_component,
          '/settings/basic-configuration',
        ),
        _SettingsNav(
          l10n.settingsAuthenticationTitle,
          l10n.settingsAuthenticationSubtitle,
          Icons.lock_outline,
          '/settings/authentication',
        ),
        _SettingsNav(
          l10n.settingsThemeTitle,
          l10n.settingsThemeSubtitle,
          Icons.palette,
          '/settings/theme',
        ),
        _SettingsNav(
          l10n.settingsApplicationTitle,
          l10n.settingsApplicationSubtitle,
          Icons.apps,
          '/settings/application',
        ),
        if (ref.watch(localModeSupportedProvider))
          _SettingsNav(
            l10n.settingsTresorCoreTitle,
            l10n.settingsTresorCoreSubtitle,
            Icons.developer_board,
            '/settings/tresor-core',
          ),
      ],
    );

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

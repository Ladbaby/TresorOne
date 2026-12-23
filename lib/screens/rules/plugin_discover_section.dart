import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/external_link.dart';
import '../../l10n/l10n.dart';
import '../../models/catalog.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/plugin_package_provider.dart';
import '../../services/catalog/tresor_plugins.dart';
import '../../widgets/catalog_grid.dart';
import '../../widgets/catalog_logo.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/settings_primitives.dart';

/// Browsing the official plugins from the Tresor-plugins repository.
///
/// The release's plugins are on screen the moment the section opens, and the
/// search field filters that list locally — the repository has no search API
/// and a release holds a handful of plugins. One page of twelve is shown at a
/// time with the arrows the other Discover sections use.
///
/// A card's title opens the plugin's folder on GitHub; the card itself opens
/// the install confirmation, then installs the released bundle pinned to the
/// digest the release lists for it. A plugin already present in the installed
/// list says Installed instead.
class PluginDiscoverSection extends ConsumerStatefulWidget {
  const PluginDiscoverSection({super.key});

  @override
  ConsumerState<PluginDiscoverSection> createState() =>
      _PluginDiscoverSectionState();
}

class _PluginDiscoverSectionState extends ConsumerState<PluginDiscoverSection> {
  final _query = TextEditingController();
  Timer? _debounce;
  String? _busyId;

  static const _wait = Duration(milliseconds: 180);

  @override
  void initState() {
    super.initState();
    // The official list is what the section is about, so it loads with the
    // section rather than behind a button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final catalog = ref.read(pluginsCatalogProvider);
      if (!catalog.asked && !catalog.loading) {
        ref.read(pluginsCatalogProvider.notifier).official();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    // The filter is local, so it can run as the user types without a request
    // per keystroke; the timer only coalesces the rebuilds.
    _debounce = Timer(_wait, () {
      if (!mounted) return;
      ref.read(pluginsCatalogProvider.notifier).search(value);
    });
  }

  Future<void> _install(PluginCatalogEntry entry) async {
    if (_busyId != null) return;
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.pluginInstallConfirmTitle,
      message: l10n.pluginInstallConfirmMessage,
      confirmText: l10n.pluginInstallAndEnable,
      cancelText: l10n.actionCancel,
      destructive: false,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyId = entry.id);
    try {
      await ref
          .read(pluginPackagesProvider.notifier)
          .installRemote(
            url: entry.bundleUrl,
            // The release's digest pins the install; without one the daemon
            // still verifies the bundle, only without a caller-pinned digest.
            sha256: entry.sha256.isEmpty ? null : entry.sha256,
          );
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(l10n.pluginDiscoverInstalled(entry.id, entry.version)),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catalog = ref.watch(pluginsCatalogProvider);
    final installed = ref.watch(pluginPackagesProvider).packages;
    final have = {for (final p in installed) p.id};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          label: l10n.pluginDiscoverTitle,
          icon: Icons.travel_explore_outlined,
          tooltip: l10n.pluginDiscoverTooltip,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _query,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: l10n.pluginDiscoverHint,
            border: const OutlineInputBorder(),
            suffixIcon: catalog.loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          onChanged: _onChanged,
        ),
        const SizedBox(height: 12),
        if (catalog.error != null)
          _CatalogErrorLine(
            tag: catalog.error!,
            onRetry: () => ref.read(pluginsCatalogProvider.notifier).retry(),
          )
        else if (catalog.items.isEmpty && !catalog.loading)
          Text(
            (catalog.query ?? '').isEmpty
                ? l10n.pluginDiscoverPrompt
                : l10n.pluginDiscoverEmpty(catalog.query ?? ''),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else ...[
          CatalogGrid(
            cards: [
              for (final entry in catalog.visible)
                _CatalogPluginCard(
                  entry: entry,
                  installed: have.contains(entry.id),
                  busy: _busyId != null,
                  onAdd: () => _install(entry),
                  onLink: () => openExternalLink(ref, pluginRepoPageFor(entry)),
                ),
            ],
          ),
          if (catalog.pages > 1) ...[
            const SizedBox(height: 10),
            CatalogPager(
              page: catalog.page,
              pages: catalog.pages,
              onPage: (i) =>
                  ref.read(pluginsCatalogProvider.notifier).goToPage(i),
            ),
          ],
        ],
      ],
    );
  }
}

/// The plugin's folder in the Tresor-plugins repository.
String pluginRepoPageFor(PluginCatalogEntry entry) =>
    '$tresorPluginsRepoUrl/tree/main/${entry.id}';

/// One plugin in the Discover grid, with the same card shape as the other
/// Discover sections: logo, id, version, the about text, and the install action
/// along the bottom.
class _CatalogPluginCard extends StatelessWidget {
  final PluginCatalogEntry entry;
  final bool installed;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onLink;

  const _CatalogPluginCard({
    required this.entry,
    required this.installed,
    required this.busy,
    required this.onAdd,
    required this.onLink,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CatalogLogo(url: '', name: entry.id),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Tooltip(
                              message: l10n.pluginDiscoverOpen(entry.id),
                              child: InkWell(
                                onTap: onLink,
                                borderRadius: BorderRadius.circular(4),
                                child: Text(
                                  entry.id,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Tooltip(
                            message: l10n.pluginDiscoverOfficialTooltip,
                            child: Icon(
                              Icons.verified_outlined,
                              size: 14,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.pluginDiscoverVersion(entry.version),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Always two lines tall, even when the description is one line: a
            // card's height must not depend on how long its text happens to be,
            // or a row of cards ends up ragged.
            SizedBox(
              height: _descriptionHeight(theme),
              child: Text(
                entry.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 8),
            // One fixed row height so an Installed card and an Add card line up:
            // the button is 26, and a bare label would make its card shorter.
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 26),
              child: Row(
                children: [
                  const Spacer(),
                  if (installed)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        l10n.pluginDiscoverAdded,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 26,
                      child: FilledButton.tonal(
                        onPressed: busy ? null : onAdd,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(0, 26),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          busy
                              ? l10n.pluginDiscoverAdding
                              : l10n.pluginDiscoverAdd,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogErrorLine extends StatelessWidget {
  final String tag;
  final VoidCallback onRetry;

  const _CatalogErrorLine({required this.tag, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            tag == 'offline'
                ? l10n.pluginDiscoverOffline
                : l10n.pluginDiscoverBadResponse,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        TextButton(onPressed: onRetry, child: Text(l10n.pluginDiscoverRetry)),
      ],
    );
  }
}

/// The height of two lines of a text style with [height], so a fixed-height
/// text block can hold two lines of any text without depending on the text.
double _descriptionHeight(ThemeData theme) {
  final style = theme.textTheme.bodySmall?.copyWith(height: 1.45);
  final size = style?.fontSize ?? 14;
  final factor = style?.height ?? 1.2;
  return size * factor * 2;
}

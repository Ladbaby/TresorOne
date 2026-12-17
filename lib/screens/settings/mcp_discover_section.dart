import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/external_link.dart';
import '../../core/fonts.dart';
import '../../core/platform.dart';
import '../../l10n/l10n.dart';
import '../../models/catalog.dart';
import '../../models/skill.dart' show SkillOperationLine;
import '../../providers/catalog_providers.dart';
import '../../providers/mcp_servers_provider.dart';
import '../../services/catalog/mcp_registry.dart';
import '../../services/mcp/mcp_targets.dart';
import '../../widgets/catalog_grid.dart';
import '../../widgets/catalog_logo.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/settings_primitives.dart';
import 'mcp_catalog_install_dialog.dart';

/// Browsing the official MCP Registry from the servers page.
///
/// The registry only answers a search, so the section opens on the popular
/// list — a crawl of its most-starred servers, downloaded and cached rather
/// than compiled in — and swaps to the registry's live results as soon as the
/// user types. Either way it draws a page of cards at a time, with the arrows
/// a search engine puts under its results.
///
/// A server the library already has says so; a card's title opens the project's
/// own page; the card opens its sheet, which asks for any values the server
/// needs and picks the agents to give it to (magpie's `serverSheet`). Every
/// install confirms the files it writes, the same as the rest of the page.
class McpDiscoverSection extends ConsumerStatefulWidget {
  const McpDiscoverSection({super.key});

  @override
  ConsumerState<McpDiscoverSection> createState() => _McpDiscoverSectionState();
}

class _McpDiscoverSectionState extends ConsumerState<McpDiscoverSection> {
  final _query = TextEditingController();
  Timer? _debounce;
  bool _installing = false;

  static const _wait = Duration(milliseconds: 320);

  @override
  void initState() {
    super.initState();
    // The popular list is what the section is about, so it loads with the
    // section rather than behind a button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final catalog = ref.read(mcpCatalogProvider);
      if (!catalog.asked && !catalog.loading) {
        ref.read(mcpCatalogProvider.notifier).popular();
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
    final q = value.trim();
    // One character is not a search worth a request; leave the last result set
    // alone until there is enough to ask with. A cleared field goes back to the
    // popular list at once.
    if (q.isEmpty) {
      ref.read(mcpCatalogProvider.notifier).search('');
      return;
    }
    if (q.length < 2) return;
    _debounce = Timer(_wait, () {
      if (!mounted) return;
      ref.read(mcpCatalogProvider.notifier).search(q);
    });
  }

  Future<void> _install(
    McpCatalogServer server,
    McpCatalogInstallRequest req,
  ) async {
    if (_installing) return;
    final l10n = context.l10n;
    final notifier = ref.read(mcpServersViewProvider.notifier);
    final filled = filledCatalogServer(server, req.values);
    final name = notifier.catalogNameFor(filled);
    final planned = await notifier.planCatalogInstall(filled, req.targetIds);
    if (!mounted) return;
    if (planned.isNotEmpty) {
      final confirmed = await showOperationPreviewDialog(
        context,
        title: l10n.settingsMcpServersDiscoverConfirmTitle,
        lines: [
          for (final w in planned)
            SkillOperationLine(
              path: toNativePath(w.path),
              description: w.removes
                  ? l10n.settingsMcpServersWillRemove(w.serverName)
                  : l10n.settingsMcpServersWillWrite(w.serverName),
              creates: w.creates,
            ),
        ],
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _installing = true);
    try {
      await notifier.installCatalogServer(filled, req.targetIds);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            l10n.settingsMcpServersDiscoverInstalled(
              server.title.isEmpty ? name : server.title,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  /// What a card does: the install sheet when the server needs values, else the
  /// write preview straight away, as magpie's card does.
  Future<void> _open(McpCatalogServer server) async {
    if (_installing) return;
    if (server.needsInputs) {
      final req = await showMcpCatalogInstallDialog(context, ref, server);
      if (req == null || !mounted) return;
      await _install(server, req);
      return;
    }
    // No inputs: every agent here that can be given it, as magpie does.
    final overview = ref.read(mcpServersViewProvider).valueOrNull;
    final targets = <String>[
      for (final t in overview?.availableTargets ?? const <McpTarget>[])
        if (!(server.isRemote && t.noRemote)) t.id,
    ];
    await _install(
      server,
      McpCatalogInstallRequest(values: const {}, targetIds: targets),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catalog = ref.watch(mcpCatalogProvider);
    final overview = ref.watch(mcpServersViewProvider).valueOrNull;
    final have = <String>{
      for (final v in overview?.servers ?? const []) libraryServerKey(v.server),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          label: l10n.settingsMcpServersDiscoverTitle,
          icon: Icons.travel_explore_outlined,
          tooltip: l10n.settingsMcpServersDiscoverTooltip,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _query,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 18),
            hintText: l10n.settingsMcpServersDiscoverHint,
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
            onRetry: () => ref.read(mcpCatalogProvider.notifier).retry(),
          )
        else if (catalog.items.isEmpty)
          Text(
            // A search that found nothing names what was searched for; an
            // empty popular list still says what the section is for.
            (catalog.query ?? '').isEmpty
                ? l10n.settingsMcpServersDiscoverPrompt
                : l10n.settingsMcpServersDiscoverEmpty(catalog.query ?? ''),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else ...[
          CatalogGrid(
            cards: [
              for (final server in catalog.visible)
                _CatalogServerCard(
                  server: server,
                  added: have.contains(catalogServerKey(server)),
                  busy: _installing,
                  onAdd: () => _open(server),
                  onOpen: () => _open(server),
                  onLink: server.homepage.isEmpty
                      ? null
                      : () => openExternalLink(ref, server.homepage),
                ),
            ],
          ),
          if (catalog.pages > 1) ...[
            const SizedBox(height: 10),
            CatalogPager(
              page: catalog.page,
              pages: catalog.pages,
              onPage: (i) => ref.read(mcpCatalogProvider.notifier).goToPage(i),
            ),
          ],
        ],
      ],
    );
  }
}

/// One server in the market's grid, magpie's `serverCard`
/// (`client.js:13441`): icon, title, runtime badge, publisher, the address it
/// runs, its about text, and Add along the bottom.
class _CatalogServerCard extends StatelessWidget {
  final McpCatalogServer server;
  final bool added;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onOpen;
  final VoidCallback? onLink;

  const _CatalogServerCard({
    required this.server,
    required this.added,
    required this.busy,
    required this.onAdd,
    required this.onOpen,
    required this.onLink,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = server.title.isEmpty ? server.name : server.title;

    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CatalogLogo(url: server.icon, name: title),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TitleLink(
                          label: title,
                          tooltip: l10n.settingsMcpServersDiscoverOpen(title),
                          onTap: onLink,
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Badge(
                              label: server.isRemote
                                  ? l10n.settingsMcpServersDiscoverBadgeRemote
                                  : server.badge,
                            ),
                            if (server.needsInputs)
                              _Badge(
                                label:
                                    l10n.settingsMcpServersDiscoverBadgeInputs,
                              ),
                          ],
                        ),
                        if (server.publisher.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            server.publisher,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Both text blocks are always two lines tall, even when the text
              // is one line: a card's height must not depend on how long its
              // address or description happens to be, or a row of cards ends
              // up ragged (the same reason an Added card and an Add card got
              // one fixed footer height).
              SizedBox(
                height: _addressHeight(theme),
                child: Text(
                  server.display,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFamily: monoFontFamilyFor(theme.platform),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: _descriptionHeight(theme),
                child: Text(
                  server.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),
              // One fixed row height so an Added card and an Add card line up:
              // the button is 26, and a bare label would make its card shorter.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 26),
                child: Row(
                  children: [
                    const Spacer(),
                    if (added)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          l10n.settingsMcpServersDiscoverAdded,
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
                            server.needsInputs
                                ? l10n.settingsMcpServersDiscoverAddWithInputs
                                : l10n.settingsMcpServersDiscoverAdd,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card's title: a link to the thing's own page when there is one, plain
/// text otherwise.
class _TitleLink extends StatelessWidget {
  final String label;
  final String? tooltip;
  final VoidCallback? onTap;

  const _TitleLink({required this.label, this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    if (onTap == null) {
      return Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style?.copyWith(color: theme.colorScheme.primary),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.open_in_new, size: 14, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}

/// One muted line saying the catalog could not be reached, with Retry.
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
                ? l10n.settingsMcpServersDiscoverOffline
                : l10n.settingsMcpServersDiscoverBadResponse,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        TextButton(
          onPressed: onRetry,
          child: Text(l10n.settingsMcpServersDiscoverRetry),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;

  const _Badge({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The height of two lines of a [Text] style with [height] (or the line
/// height the style's own font implies), so a fixed-height text block can hold
/// two lines of any text without depending on what the text is.
double _twoLines(TextStyle? style, ThemeData theme) {
  final size = style?.fontSize ?? 14;
  final factor = style?.height ?? 1.2;
  return size * factor * 2;
}

double _addressHeight(ThemeData theme) =>
    _twoLines(theme.textTheme.labelSmall, theme);

double _descriptionHeight(ThemeData theme) =>
    _twoLines(theme.textTheme.bodySmall?.copyWith(height: 1.45), theme);

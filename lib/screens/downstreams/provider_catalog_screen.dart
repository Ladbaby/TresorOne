import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/provider_profile.dart';
import '../../providers/connection_provider.dart';
import '../../providers/provider_catalog_provider.dart';
import '../../widgets/choice_menu.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/model_icon.dart';

/// Provider catalog: browse installable provider profiles and install one.
/// Once installed it is an ordinary downstream, edited from the Downstreams tab.
///
/// Mirrors the daemon web UI's provider catalog popup: the list is fetched when
/// the screen opens, entries are sectioned by who operates the endpoint, and a
/// row is icon + name + (endpoint picker) + Install — nothing else. The catalog
/// is served from a remote index with no compiled-in fallback, so an empty list
/// is rendered with the daemon's own `error` sentence rather than "no providers".
class ProviderCatalogScreen extends ConsumerStatefulWidget {
  const ProviderCatalogScreen({super.key});

  @override
  ConsumerState<ProviderCatalogScreen> createState() =>
      _ProviderCatalogScreenState();
}

class _ProviderCatalogScreenState extends ConsumerState<ProviderCatalogScreen> {
  final _search = TextEditingController();
  String _query = '';

  /// The region each entry was last set to, keyed by profile id.
  ///
  /// Kept across rebuilds so installing one provider, re-reading the index, or
  /// narrowing the search does not quietly reset a choice already made.
  final Map<String, String> _regions = {};

  @override
  void initState() {
    super.initState();
    // Opening the catalog reads the index, like the daemon's popup does. There is
    // no manual "fetch the index" control: the view is always its own refresh.
    Future.microtask(() {
      if (mounted) ref.read(providerCatalogProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(providerCatalogProvider);
    final connected = ref.watch(
      connectionNotifierProvider.select((c) => c.isConnected),
    );
    final entries = state.catalog.entries.where(_matches).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Provider catalog')),
      body: !connected
          ? const EmptyState(
              title: 'Not connected',
              message: 'Connect to a daemon to browse provider profiles.',
              icon: Icons.cloud_off_outlined,
            )
          : Builder(
              builder: (context) {
                if (state.capability == ProviderCapability.unavailable) {
                  return const EmptyState(
                    title: 'Provider catalog not available',
                    message:
                        'This daemon build does not serve provider profiles. '
                        'Add a provider from the Downstreams tab instead.',
                    icon: Icons.info_outline,
                  );
                }
                // "Not asked yet" and "asked, and it is still in flight" both read
                // as loading. Only a read that came back with nothing gets the
                // explanation below, so the screen never claims an empty index it
                // has not looked at.
                if (state.capability == ProviderCapability.unknown ||
                    (state.loading && state.catalog.entries.isEmpty)) {
                  return const Center(child: CircularProgressIndicator());
                }
                // An empty list must say why: "nothing to install" and "the fetch
                // failed" look identical otherwise, and only one is worth acting
                // on. The daemon writes that reason as a sentence, so it is shown
                // verbatim.
                if (state.catalog.entries.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _EmptyCatalog(
                        error:
                            state.message ??
                            state.catalog.error ??
                            'The provider index is empty. Pull down to read it '
                                'again.',
                        busy: state.busy,
                        onRefresh: () =>
                            ref.read(providerCatalogProvider.notifier).load(),
                      ),
                    ],
                  );
                }
                // A catalog that arrived is rendered even when the daemon reports a
                // failed remote fetch: the daemon keeps its own copy usable and
                // retries in the background, so the list answers the question and
                // the sentence would only be noise the user cannot act on.
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(providerCatalogProvider.notifier).load(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // The filter sits above the list whenever the index has
                      // anything in it, including when the query currently matches
                      // nothing — otherwise there would be no way to widen it.
                      TextField(
                        controller: _search,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search providers',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                      ),
                      const SizedBox(height: 16),
                      if (entries.isEmpty)
                        _EmptyCatalog(
                          error: 'No provider matches “$_query”.',
                          busy: state.busy,
                          onRefresh: _clearSearch,
                          refreshLabel: 'Clear search',
                        )
                      // Sectioned by who operates the endpoint, in a fixed
                      // order, and only the sections that still have matches —
                      // a search narrows the list without leaving empty
                      // headings behind.
                      else
                        for (final group in _sections(entries)) ...[
                          _CatalogSection(
                            category: group.category,
                            entries: group.entries,
                            busy: state.busy,
                            regionOf: _regionFor,
                            onRegionChanged: (entry, id) =>
                                setState(() => _regions[entry.id] = id),
                            onInstall: _install,
                          ),
                          const SizedBox(height: 16),
                        ],
                    ],
                  ),
                );
              },
            ),
    );
  }

  /// Only the name and id, like the daemon's own filter. The description is not
  /// shown in a row, so matching on it would find providers the row cannot show.
  bool _matches(ProviderCatalogEntry entry) {
    if (_query.isEmpty) return true;
    final haystack = '${entry.id} ${entry.name}'.toLowerCase();
    return haystack.contains(_query);
  }

  /// The region an install of [entry] would use: the one picked, or the profile's
  /// first — which is what the daemon resolves an empty choice to.
  String? _regionFor(ProviderCatalogEntry entry) {
    if (!entry.hasRegionChoice) return null;
    return _regions[entry.id] ?? entry.defaultRegionId;
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  /// A profile that binds plugins installs executable code, so consent is asked
  /// before the call. Declining is not an error: the daemon still installs the
  /// provider and reports the skipped bindings in `conflicts`.
  Future<void> _install(ProviderCatalogEntry entry) async {
    var allowPlugins = false;
    if (entry.needsPlugins) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Install plugin code?'),
          content: Text(
            '${entry.name} includes plugins — executable code that runs inside '
            'your daemon to shape requests. Install them?\n\n'
            'If you decline, the provider is still created but its plugin '
            'bindings are skipped and reported afterwards.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Install without plugins'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Install with plugins'),
            ),
          ],
        ),
      );
      if (consent == null) return;
      allowPlugins = consent;
    }
    try {
      final result = await ref
          .read(providerCatalogProvider.notifier)
          .install(
            entry,
            allowPlugins: allowPlugins,
            // A provider sold at several endpoints installs at the picked one;
            // an entry with nothing to choose sends no region at all.
            region: _regionFor(entry),
          );
      if (!mounted) return;
      // Skipped plugin bindings are the one thing worth saying out loud; the
      // provider itself is now visible in the Downstreams list.
      if (result.conflicts.isNotEmpty) {
        _notify(
          '${entry.name} was added, but some parts were skipped: '
          '${result.conflicts.join('; ')}',
          error: true,
        );
      }
      Navigator.of(context).pop(result.downstreamId);
    } catch (error) {
      if (mounted) _notify('Install failed: $error', error: true);
    }
  }

  void _notify(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      error
          ? ErrorSnackbar(message: message)
          : SnackBar(content: Text(message)),
    );
  }
}

/// One operator group and the entries that fall in it.
typedef _CatalogGroup = ({
  ProviderCategory category,
  List<ProviderCatalogEntry> entries,
});

/// The three groups, in the daemon's fixed order, empty ones dropped.
List<_CatalogGroup> _sections(List<ProviderCatalogEntry> entries) => [
  for (final category in ProviderCategory.values)
    if (entries.any((e) => e.category == category))
      (
        category: category,
        entries: [
          for (final e in entries)
            if (e.category == category) e,
        ],
      ),
];

/// One category: its heading with how many entries it holds, then its rows.
///
/// The divider sits on the section so a region picker does not read as a
/// separate provider.
class _CatalogSection extends StatelessWidget {
  final ProviderCategory category;
  final List<ProviderCatalogEntry> entries;
  final bool busy;
  final String? Function(ProviderCatalogEntry) regionOf;
  final void Function(ProviderCatalogEntry, String) onRegionChanged;
  final void Function(ProviderCatalogEntry) onInstall;

  const _CatalogSection({
    required this.category,
    required this.entries,
    required this.busy,
    required this.regionOf,
    required this.onRegionChanged,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.5,
            ),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Text(
                    category.label.toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // The count is what a sticky heading would have said while the
                  // rows scroll past.
                  Text(
                    '${entries.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
            _CatalogRow(
              key: ValueKey(entries[i].id),
              entry: entries[i],
              busy: busy,
              region: regionOf(entries[i]),
              onRegionChanged: (id) => onRegionChanged(entries[i], id),
              onInstall: () => onInstall(entries[i]),
            ),
          ],
        ],
      ),
    );
  }
}

/// One provider row: icon, name, endpoint picker (when there is a choice), and
/// Install — the same order the daemon's catalog uses.
///
/// The row itself is not a control: installing is a side effect worth aiming at,
/// so only the button installs. It does not distinguish an already-installed
/// provider from an installable one, because the same recipe can be added many
/// times (two accounts, two endpoints).
class _CatalogRow extends StatelessWidget {
  final ProviderCatalogEntry entry;
  final bool busy;

  /// The entry's chosen region id, or null when it has no choice to make.
  final String? region;
  final ValueChanged<String> onRegionChanged;
  final VoidCallback onInstall;

  const _CatalogRow({
    super.key,
    required this.entry,
    required this.busy,
    required this.region,
    required this.onRegionChanged,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final installable = entry.available && !busy;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                // The recipe names the exact icon slug, so it is used verbatim
                // rather than inferred from the name.
                ModelIcon.forDeclared(
                  icon: entry.icon,
                  fallbackName: entry.name,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  // No version number: it is a profile revision the user does not
                  // act on here, and it made the row read like a package manager
                  // rather than a provider picker.
                  child: Text(
                    entry.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // A vendor selling the same API at several endpoints gets a picker
                // beside Install; one endpoint has nothing to choose, and a
                // disabled picker would only imply otherwise. It hugs its label
                // rather than filling the gap, so it reads as one control — and
                // its width is capped so a long endpoint name cannot push Install
                // out of the row.
                if (entry.hasRegionChoice) ...[
                  _RegionPicker(
                    entry: entry,
                    region: region ?? entry.defaultRegionId,
                    enabled: installable,
                    maxWidth: constraints.maxWidth * 0.45,
                    onChanged: onRegionChanged,
                  ),
                  const SizedBox(width: 12),
                ],
                FilledButton.tonal(
                  onPressed: installable ? onInstall : null,
                  child: const Text('Install'),
                ),
              ],
            ),
          ),
          if (!entry.available && entry.reason != null) ...[
            const SizedBox(height: 6),
            Text(
              entry.reason!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Which of a provider's endpoints an install lands on.
///
/// Styled by [ChoiceMenu], the same control the alias tab's routing-mode picker
/// uses, so the two read as one kind of choice. It hugs its label rather than
/// filling the gap, so it reads as a single control beside Install.
///
/// The id is what an install sends; the daemon re-reads the recipe and validates
/// it there, so a stale index costs a wrong label rather than a wrong endpoint.
class _RegionPicker extends StatelessWidget {
  final ProviderCatalogEntry entry;
  final String? region;
  final bool enabled;
  final double maxWidth;
  final ValueChanged<String> onChanged;

  const _RegionPicker({
    required this.entry,
    required this.region,
    required this.enabled,
    required this.maxWidth,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // A picker is only built when the entry has a real choice, so there is at
    // least one region to fall back to. Guarding against a region the (re-read)
    // index no longer lists keeps the label from vanishing.
    final selected = entry.regions.any((r) => r.id == region)
        ? region!
        : entry.regions.first.id;

    return ChoiceMenu<String>(
      value: selected,
      enabled: enabled,
      semanticsLabel: 'Endpoint for ${entry.name}',
      minWidth: 120,
      maxWidth: maxWidth,
      options: [
        for (final r in entry.regions)
          ChoiceOption(value: r.id, label: r.label),
      ],
      onChanged: onChanged,
    );
  }
}

/// The daemon's explanation when the index could not be read, or when the filter
/// matched nothing.
class _EmptyCatalog extends StatelessWidget {
  final String error;
  final bool busy;
  final VoidCallback onRefresh;
  final String refreshLabel;

  const _EmptyCatalog({
    required this.error,
    required this.busy,
    required this.onRefresh,
    this.refreshLabel = 'Try again',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No providers to show', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          // Verbatim: a cooldown or a failed download is already a sentence.
          Text(error, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : onRefresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(refreshLabel),
          ),
        ],
      ),
    );
  }
}

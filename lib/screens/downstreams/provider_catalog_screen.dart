import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/provider_profile.dart';
import '../../providers/connection_provider.dart';
import '../../providers/provider_catalog_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_snackbar.dart';
import '../../widgets/model_icon.dart';

/// Provider catalog: browse installable provider profiles and install one.
/// Once installed it is an ordinary downstream, edited from the Downstreams tab.
///
/// Mirrors the daemon web UI's "Fetch Providers". The catalog is served from a
/// remote index with no compiled-in fallback, so an empty list is rendered with
/// the daemon's own `error` explanation rather than "no providers".
class ProviderCatalogScreen extends ConsumerStatefulWidget {
  const ProviderCatalogScreen({super.key});

  @override
  ConsumerState<ProviderCatalogScreen> createState() =>
      _ProviderCatalogScreenState();
}

class _ProviderCatalogScreenState extends ConsumerState<ProviderCatalogScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    // The catalog is remote and cached by the daemon, so read it once on open.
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
    final theme = Theme.of(context);
    final state = ref.watch(providerCatalogProvider);
    final connected = ref.watch(
      connectionNotifierProvider.select((c) => c.isConnected),
    );
    final entries = state.catalog.entries.where(_matches).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Provider catalog'),
        actions: [
          if (state.capability != ProviderCapability.unavailable)
            IconButton(
              icon: const Icon(Icons.cloud_sync_outlined),
              tooltip: 'Fetch the provider index again',
              onPressed: connected && !state.busy
                  ? () => ref
                        .read(providerCatalogProvider.notifier)
                        .refreshCatalog()
                  : null,
            ),
          const SizedBox(width: 4),
        ],
      ),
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
                if (state.loading && state.catalog.entries.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                // `error` means the request failed, not that the index is empty;
                // the notice above already carries the daemon's sentence, so only
                // the retry affordance belongs here.
                if (state.capability == ProviderCapability.error &&
                    state.catalog.entries.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (state.message != null)
                        _Notice(message: state.message!),
                      _EmptyCatalog(
                        error: 'The provider index could not be loaded.',
                        busy: state.busy,
                        onRefresh: () =>
                            ref.read(providerCatalogProvider.notifier).load(),
                        refreshLabel: 'Try again',
                      ),
                    ],
                  );
                }
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(providerCatalogProvider.notifier).load(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (state.message != null)
                        _Notice(message: state.message!),
                      if (state.catalog.error != null)
                        _EmptyCatalog(
                          error: state.catalog.error!,
                          busy: state.busy,
                          onRefresh: () => ref
                              .read(providerCatalogProvider.notifier)
                              .refreshCatalog(),
                        ),
                      if (state.catalog.entries.isEmpty &&
                          state.catalog.error == null)
                        _EmptyCatalog(
                          // No error and no entries: the index is simply empty.
                          error:
                              'The provider index is empty. Refresh to fetch it '
                              'again.',
                          busy: state.busy,
                          onRefresh: () => ref
                              .read(providerCatalogProvider.notifier)
                              .refreshCatalog(),
                        ),
                      if (entries.isNotEmpty) ...[
                        TextField(
                          controller: _search,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Search providers',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => setState(
                            () => _query = value.trim().toLowerCase(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Available',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final entry in entries)
                          _CatalogTile(
                            entry: entry,
                            installedNames: [
                              for (final id in entry.installed)
                                state.installed[id]?.downstream.name ?? id,
                            ],
                            busy: state.busy,
                            onInstall: () => _install(entry),
                          ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }

  bool _matches(ProviderCatalogEntry entry) {
    if (_query.isEmpty) return true;
    final haystack = [
      entry.id,
      entry.name,
      entry.summaryFor(
        WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag(),
      ),
    ].join(' ').toLowerCase();
    return haystack.contains(_query);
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
          .install(entry, allowPlugins: allowPlugins);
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

/// The daemon's explanation when the index could not be fetched.
class _EmptyCatalog extends StatelessWidget {
  final String error;
  final bool busy;
  final VoidCallback onRefresh;
  final String refreshLabel;

  const _EmptyCatalog({
    required this.error,
    required this.busy,
    required this.onRefresh,
    this.refreshLabel = 'Fetch again',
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

class _Notice extends StatelessWidget {
  final String message;

  const _Notice({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            tooltip: 'Dismiss',
            onPressed: () => ProviderScope.containerOf(
              context,
            ).read(providerCatalogProvider.notifier).clearMessage(),
          ),
        ],
      ),
    );
  }
}

class _CatalogTile extends StatelessWidget {
  final ProviderCatalogEntry entry;
  final List<String> installedNames;
  final bool busy;
  final VoidCallback onInstall;

  const _CatalogTile({
    required this.entry,
    required this.installedNames,
    required this.busy,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = entry.summaryFor(
      WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag(),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ModelIcon(modelId: entry.icon ?? entry.id, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  // No version number: it is a profile revision the user does
                  // not act on here, and it made the row read like a package
                  // manager rather than a provider picker.
                  child: Text(entry.name, style: theme.textTheme.titleSmall),
                ),
                // Repeat installs are normal (two accounts), so an already
                // installed entry still installs a new copy.
                FilledButton.tonal(
                  onPressed: entry.available && !busy ? onInstall : null,
                  child: Text(
                    installedNames.isEmpty ? 'Install' : 'Install another',
                  ),
                ),
              ],
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(summary, style: theme.textTheme.bodySmall),
            ],
            if (installedNames.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Installed as ${installedNames.join(', ')}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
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
      ),
    );
  }
}

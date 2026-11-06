import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/provider_profile.dart';
import '../services/provider_service.dart';
import 'api_client_provider.dart';
import 'connection_provider.dart';
import 'downstream_provider.dart';
import 'plugin_package_provider.dart';

/// Whether this daemon serves the provider API at all.
///
/// Capability is detected from the daemon's answer, not from a version: a 404 or
/// 503 means the feature is absent and the UI hides it instead of showing an
/// error banner. [unknown] is not a guess about the daemon — it means nothing has
/// been read from it yet, which the UI renders as loading rather than as an
/// empty catalog.
enum ProviderCapability { unknown, supported, unavailable, error }

class ProviderCatalogState {
  final ProviderCapability capability;
  final ProviderCatalog catalog;
  final bool loading;
  final bool busy;

  /// The daemon's own sentence for a failed read, shown only when it explains a
  /// list the user can otherwise act on.
  final String? message;

  const ProviderCatalogState({
    this.capability = ProviderCapability.unknown,
    this.catalog = const ProviderCatalog(),
    this.loading = false,
    this.busy = false,
    this.message,
  });

  ProviderCatalogState copyWith({
    ProviderCapability? capability,
    ProviderCatalog? catalog,
    bool? loading,
    bool? busy,
    String? message,
    bool clearMessage = false,
  }) => ProviderCatalogState(
    capability: capability ?? this.capability,
    catalog: catalog ?? this.catalog,
    loading: loading ?? this.loading,
    busy: busy ?? this.busy,
    message: clearMessage ? null : (message ?? this.message),
  );
}

final providerServiceProvider = Provider<ProviderService>(
  (ref) => ProviderService(ref.read(apiClientProvider)),
);

final providerCatalogProvider =
    NotifierProvider<ProviderCatalogNotifier, ProviderCatalogState>(
      ProviderCatalogNotifier.new,
    );

/// Catalog browsing and install.
///
/// Not an AsyncNotifier: "the daemon has no provider API" is a normal state the
/// UI must render as absence, which an error would obscure.
class ProviderCatalogNotifier extends Notifier<ProviderCatalogState> {
  int _generation = 0;
  bool _disposed = false;

  @override
  ProviderCatalogState build() {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    ref.listen(connectionNotifierProvider.select((c) => c.isConnected), (
      previous,
      next,
    ) {
      if (next) {
        load();
      } else {
        state = const ProviderCatalogState();
      }
    });
    // Nothing has been read yet: capability stays `unknown`, which is how the
    // screen tells "not asked yet" from "asked, and the answer was nothing".
    return const ProviderCatalogState();
  }

  /// Reads the catalog the daemon already holds.
  ///
  /// The daemon fetches the remote index itself at startup and on its own retry
  /// loop, and the web UI's catalog only ever GETs this endpoint — so a browse
  /// costs one read, and the screen refreshes by re-reading rather than by
  /// asking the daemon to re-download.
  Future<void> load() async {
    final session = ref.read(connectionNotifierProvider);
    if (!session.isConnected) return;
    final generation = ++_generation;
    state = state.copyWith(loading: true, clearMessage: true);
    final service = ref.read(providerServiceProvider);
    try {
      final catalog = await service.catalog();
      if (_stale(generation, session)) return;
      state = ProviderCatalogState(
        capability: catalog.isDisabled
            ? ProviderCapability.unavailable
            : ProviderCapability.supported,
        catalog: catalog,
      ).copyWith(message: catalog.error);
    } on ProviderException catch (error) {
      if (_stale(generation, session)) return;
      state = ProviderCatalogState(
        capability: error.unsupported
            ? ProviderCapability.unavailable
            : ProviderCapability.error,
        // Keep the daemon's sentence: a failed refresh explains an empty list.
      ).copyWith(message: error.message);
    } catch (error) {
      if (_stale(generation, session)) return;
      state = ProviderCatalogState(
        capability: ProviderCapability.error,
      ).copyWith(message: '$error');
    }
  }

  /// Installs a catalog entry. Repeat installs are normal (two accounts, two
  /// endpoints), so an entry that is already installed installs another copy.
  ///
  /// [region] is one of the entry's [ProviderCatalogEntry.regions] ids, and is
  /// ignored for an entry that has no choice to make.
  Future<ProviderInstallResult> install(
    ProviderCatalogEntry entry, {
    String? apiKey,
    String? clientSecret,
    bool allowPlugins = false,
    String? region,
  }) async {
    final session = ref.read(connectionNotifierProvider);
    if (!session.isConnected) throw StateError('No daemon connected.');
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      final result = await ref
          .read(providerServiceProvider)
          .install(
            profileId: entry.id,
            apiKey: apiKey,
            clientSecret: clientSecret,
            allowPlugins: allowPlugins,
            // A provider sold at several endpoints installs at the one picked;
            // absent, the daemon takes the profile's default.
            region: entry.hasRegionChoice ? region : null,
          );
      if (_disposed) return result;
      state = state.copyWith(busy: false);
      await _afterChange(session);
      return result;
    } on ProviderException catch (error) {
      if (!_disposed) {
        state = state.copyWith(busy: false, message: error.message);
      }
      rethrow;
    }
  }

  /// An install can create a downstream **and** download plugin
  /// packages, so both inventories are stale afterwards.
  Future<void> _afterChange(ConnectionState session) async {
    await ref.read(downstreamsProvider.notifier).refresh();
    // An install can download plugin packages, so the package inventory is stale
    // too. Refresh it through its own notifier rather than invalidating: that
    // notifier also refreshes the plugin catalog, and invalidating a keepAlive
    // provider would rebuild it to `loading` with nothing to fetch.
    await ref.read(pluginPackagesProvider.notifier).refresh();
    if (_disposed ||
        !identical(
          ref.read(connectionNotifierProvider).config,
          session.config,
        )) {
      return;
    }
    await load();
  }

  bool _stale(int generation, ConnectionState session) {
    if (_disposed || generation != _generation) return true;
    final current = ref.read(connectionNotifierProvider);
    return !current.isConnected ||
        !identical(current.config, session.config) ||
        current.token != session.token;
  }
}

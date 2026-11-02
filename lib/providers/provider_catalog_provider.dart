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
/// error banner.
enum ProviderCapability { unknown, supported, unavailable, error }

class ProviderCatalogState {
  final ProviderCapability capability;
  final ProviderCatalog catalog;

  /// Installed providers, keyed by downstream id.
  final Map<String, InstalledProvider> installed;
  final bool loading;
  final bool busy;

  /// A user-facing message: a refresh failure or the daemon's own sentence.
  final String? message;

  const ProviderCatalogState({
    this.capability = ProviderCapability.unknown,
    this.catalog = const ProviderCatalog(),
    this.installed = const {},
    this.loading = false,
    this.busy = false,
    this.message,
  });

  bool get isSupported =>
      capability == ProviderCapability.supported ||
      capability == ProviderCapability.unknown;

  ProviderCatalogState copyWith({
    ProviderCapability? capability,
    ProviderCatalog? catalog,
    Map<String, InstalledProvider>? installed,
    bool? loading,
    bool? busy,
    String? message,
    bool clearMessage = false,
  }) => ProviderCatalogState(
    capability: capability ?? this.capability,
    catalog: catalog ?? this.catalog,
    installed: installed ?? this.installed,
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

/// Catalog browsing, install, and provenance lookup.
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
    return const ProviderCatalogState();
  }

  /// Loads the catalog and the installed-provider map together: the screen needs
  /// both to label an entry "Installed as …" and to offer another copy.
  Future<void> load() async {
    final session = ref.read(connectionNotifierProvider);
    if (!session.isConnected) return;
    final generation = ++_generation;
    state = state.copyWith(loading: true, clearMessage: true);
    final service = ref.read(providerServiceProvider);
    try {
      final catalog = await service.catalog();
      final installed = await service.installed();
      if (_stale(generation, session)) return;
      state = ProviderCatalogState(
        capability: catalog.isDisabled
            ? ProviderCapability.unavailable
            : ProviderCapability.supported,
        catalog: catalog,
        installed: {
          for (final provider in installed) provider.downstream.id: provider,
        },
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

  /// Re-fetch the remote index. The daemon enforces a cooldown after a failure
  /// and returns a sentence saying so; that message is shown, and the call is not
  /// retried automatically.
  Future<void> refreshCatalog() async {
    final session = ref.read(connectionNotifierProvider);
    if (!session.isConnected || state.busy) return;
    state = state.copyWith(busy: true, clearMessage: true);
    try {
      await ref.read(providerServiceProvider).refreshCatalog();
    } on ProviderException catch (error) {
      if (_disposed) return;
      state = state.copyWith(busy: false, message: error.message);
      // A refresh failure must not hide an already-loaded catalog.
      return;
    } catch (error) {
      // A timeout is not a ProviderException; without this the error escapes to
      // the zone and leaves the buttons disabled.
      if (_disposed) return;
      state = state.copyWith(busy: false, message: '$error');
      return;
    }
    if (_disposed) return;
    state = state.copyWith(busy: false);
    await load();
  }

  /// Installs a catalog entry. Repeat installs are normal (two accounts), so a
  /// non-empty `installed` list is not a reason to skip.
  Future<ProviderInstallResult> install(
    ProviderCatalogEntry entry, {
    String? apiKey,
    String? clientSecret,
    bool allowPlugins = false,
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

  void clearMessage() => state = state.copyWith(clearMessage: true);
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'client_profiles_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$clientAdaptersHash() => r'8fd869baf35180ca5d47bea0b36910961ea46b94';

/// The adapters shipped in v1, in display order.
///
/// Adding a client later is one subclass plus one line here — nothing in the
/// service, the page or the writer changes.
///
/// Copied from [clientAdapters].
@ProviderFor(clientAdapters)
final clientAdaptersProvider = Provider<List<ClientProfileAdapter>>.internal(
  clientAdapters,
  name: r'clientAdaptersProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$clientAdaptersHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef ClientAdaptersRef = ProviderRef<List<ClientProfileAdapter>>;
String _$clientProfilesStateStoreHash() =>
    r'5a6c7dd7e90784ce9ed8c8f7415161dbb4359484';

/// Where the selection + stash + applied records live.
///
/// Copied from [clientProfilesStateStore].
@ProviderFor(clientProfilesStateStore)
final clientProfilesStateStoreProvider =
    Provider<ClientProfilesStateStore>.internal(
      clientProfilesStateStore,
      name: r'clientProfilesStateStoreProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$clientProfilesStateStoreHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef ClientProfilesStateStoreRef = ProviderRef<ClientProfilesStateStore>;
String _$clientProfilesServiceHash() =>
    r'61421ab50aaaff875bbeac55bd3360125901a892';

/// The service, bound to this machine.
///
/// Copied from [clientProfilesService].
@ProviderFor(clientProfilesService)
final clientProfilesServiceProvider = Provider<ClientProfilesService>.internal(
  clientProfilesService,
  name: r'clientProfilesServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$clientProfilesServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef ClientProfilesServiceRef = ProviderRef<ClientProfilesService>;
String _$clientProfilesStateHash() =>
    r'3a5fcd3d681d3ef457a9a71b97a52bab94620002';

/// Loads the persisted snapshot. Keep-alive: the page is the only consumer, but
/// the selection should survive navigating away and back.
///
/// Copied from [ClientProfilesState].
@ProviderFor(ClientProfilesState)
final clientProfilesStateProvider =
    AsyncNotifierProvider<ClientProfilesState, ClientProfilesSnapshot>.internal(
      ClientProfilesState.new,
      name: r'clientProfilesStateProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$clientProfilesStateHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$ClientProfilesState = AsyncNotifier<ClientProfilesSnapshot>;
String _$clientProfilesViewHash() =>
    r'fd0eb31d547e5cd8e2c231d7d70981e57a45ab74';

/// The audit the page renders.
///
/// Watches the connection (for the gateway URL), the runtime config (for
/// `proxy_api_keys`), the alias list (for model names) and the persisted
/// snapshot — so a daemon restart, a deleted key or a connection switch re-audits
/// without the user pressing anything.
///
/// Copied from [ClientProfilesView].
@ProviderFor(ClientProfilesView)
final clientProfilesViewProvider =
    AsyncNotifierProvider<ClientProfilesView, ClientProfilesOverview>.internal(
      ClientProfilesView.new,
      name: r'clientProfilesViewProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$clientProfilesViewHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$ClientProfilesView = AsyncNotifier<ClientProfilesOverview>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

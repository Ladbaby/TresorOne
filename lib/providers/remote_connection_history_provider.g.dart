// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'remote_connection_history_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$remoteConnectionHistoryHash() =>
    r'760aaf252329fb3c6a0d88a159771c892294e1e2';

/// Manages the list of known remote connections stored locally.
///
/// Remotes are persisted via SharedPreferences and available even when
/// disconnected. The list is ordered by most recent connection first.
///
/// Copied from [RemoteConnectionHistory].
@ProviderFor(RemoteConnectionHistory)
final remoteConnectionHistoryProvider =
    NotifierProvider<
      RemoteConnectionHistory,
      AsyncValue<List<RemoteConfig>>
    >.internal(
      RemoteConnectionHistory.new,
      name: r'remoteConnectionHistoryProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$remoteConnectionHistoryHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$RemoteConnectionHistory = Notifier<AsyncValue<List<RemoteConfig>>>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

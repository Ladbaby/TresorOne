// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stats_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$statsHash() => r'be8e3046c23bab86168a4b9fb49debaa1cf4ec82';

/// Aggregated token-usage statistics for the Dashboard tab.
///
/// keepAlive so the loaded stats and the active range survive tab switches.
/// The screen reads [range]/[customFrom]/[customTo] to highlight the active
/// filter chip; these are refreshed together with [state] so a rebuild
/// always reflects the latest selection.
///
/// Copied from [Stats].
@ProviderFor(Stats)
final statsProvider = NotifierProvider<Stats, AsyncValue<UsageStats>>.internal(
  Stats.new,
  name: r'statsProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$statsHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$Stats = Notifier<AsyncValue<UsageStats>>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

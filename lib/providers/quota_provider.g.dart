// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quota_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$quotasHash() => r'ee5853c4e1820e1c9c697ac85396a4bf07918309';

/// Provider allowance readings, keyed by downstream id.
///
/// A provider that is not in this map reports nothing, and must therefore
/// render nothing about its allowance: no chip, no section, no "unavailable"
/// hint. That is the whole contract — the daemon omits the entry for a
/// provider that declares no quota, has never been read, or cannot be read,
/// and the UI simply has nothing to draw.
///
/// Reads are silent on failure: an allowance is a convenience, and a daemon
/// that cannot read one must not produce a banner over the provider list.
/// A failed read keeps whatever is already cached rather than blanking chips.
///
/// Copied from [Quotas].
@ProviderFor(Quotas)
final quotasProvider =
    NotifierProvider<Quotas, Map<String, QuotaReading>>.internal(
      Quotas.new,
      name: r'quotasProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$quotasHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$Quotas = Notifier<Map<String, QuotaReading>>;
String _$quotaPollingHash() => r'214737688ee7c1d1e8838f6f0bc9232f874603ef';

/// Copied from Dart SDK
class _SystemHash {
  _SystemHash._();

  static int combine(int hash, int value) {
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + value);
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + ((0x0007ffff & hash) << 10));
    return hash ^ (hash >> 6);
  }

  static int finish(int hash) {
    // ignore: parameter_assignments
    hash = 0x1fffffff & (hash + ((0x03ffffff & hash) << 3));
    // ignore: parameter_assignments
    hash = hash ^ (hash >> 11);
    return 0x1fffffff & (hash + ((0x00003fff & hash) << 15));
  }
}

abstract class _$QuotaPolling extends BuildlessAutoDisposeNotifier<void> {
  late final String? tab;

  void build(String? tab);
}

/// Refreshes allowance readings, but only while the providers tab is open:
/// a balance is stale the moment it is read, but nobody is looking at a tab
/// they are not on. The daemon does the poll-side work, so this timer is
/// only a keep-fresh nudge.
///
/// Watched by the dashboard shell with the selected tab; `null` (or any
/// other tab) stops the timer. Entering the providers tab reads now, because
/// a cached figure is either missing or describes a key the user has since
/// replaced.
///
/// Copied from [QuotaPolling].
@ProviderFor(QuotaPolling)
const quotaPollingProvider = QuotaPollingFamily();

/// Refreshes allowance readings, but only while the providers tab is open:
/// a balance is stale the moment it is read, but nobody is looking at a tab
/// they are not on. The daemon does the poll-side work, so this timer is
/// only a keep-fresh nudge.
///
/// Watched by the dashboard shell with the selected tab; `null` (or any
/// other tab) stops the timer. Entering the providers tab reads now, because
/// a cached figure is either missing or describes a key the user has since
/// replaced.
///
/// Copied from [QuotaPolling].
class QuotaPollingFamily extends Family<void> {
  /// Refreshes allowance readings, but only while the providers tab is open:
  /// a balance is stale the moment it is read, but nobody is looking at a tab
  /// they are not on. The daemon does the poll-side work, so this timer is
  /// only a keep-fresh nudge.
  ///
  /// Watched by the dashboard shell with the selected tab; `null` (or any
  /// other tab) stops the timer. Entering the providers tab reads now, because
  /// a cached figure is either missing or describes a key the user has since
  /// replaced.
  ///
  /// Copied from [QuotaPolling].
  const QuotaPollingFamily();

  /// Refreshes allowance readings, but only while the providers tab is open:
  /// a balance is stale the moment it is read, but nobody is looking at a tab
  /// they are not on. The daemon does the poll-side work, so this timer is
  /// only a keep-fresh nudge.
  ///
  /// Watched by the dashboard shell with the selected tab; `null` (or any
  /// other tab) stops the timer. Entering the providers tab reads now, because
  /// a cached figure is either missing or describes a key the user has since
  /// replaced.
  ///
  /// Copied from [QuotaPolling].
  QuotaPollingProvider call(String? tab) {
    return QuotaPollingProvider(tab);
  }

  @override
  QuotaPollingProvider getProviderOverride(
    covariant QuotaPollingProvider provider,
  ) {
    return call(provider.tab);
  }

  static const Iterable<ProviderOrFamily>? _dependencies = null;

  @override
  Iterable<ProviderOrFamily>? get dependencies => _dependencies;

  static const Iterable<ProviderOrFamily>? _allTransitiveDependencies = null;

  @override
  Iterable<ProviderOrFamily>? get allTransitiveDependencies =>
      _allTransitiveDependencies;

  @override
  String? get name => r'quotaPollingProvider';
}

/// Refreshes allowance readings, but only while the providers tab is open:
/// a balance is stale the moment it is read, but nobody is looking at a tab
/// they are not on. The daemon does the poll-side work, so this timer is
/// only a keep-fresh nudge.
///
/// Watched by the dashboard shell with the selected tab; `null` (or any
/// other tab) stops the timer. Entering the providers tab reads now, because
/// a cached figure is either missing or describes a key the user has since
/// replaced.
///
/// Copied from [QuotaPolling].
class QuotaPollingProvider
    extends AutoDisposeNotifierProviderImpl<QuotaPolling, void> {
  /// Refreshes allowance readings, but only while the providers tab is open:
  /// a balance is stale the moment it is read, but nobody is looking at a tab
  /// they are not on. The daemon does the poll-side work, so this timer is
  /// only a keep-fresh nudge.
  ///
  /// Watched by the dashboard shell with the selected tab; `null` (or any
  /// other tab) stops the timer. Entering the providers tab reads now, because
  /// a cached figure is either missing or describes a key the user has since
  /// replaced.
  ///
  /// Copied from [QuotaPolling].
  QuotaPollingProvider(String? tab)
    : this._internal(
        () => QuotaPolling()..tab = tab,
        from: quotaPollingProvider,
        name: r'quotaPollingProvider',
        debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
            ? null
            : _$quotaPollingHash,
        dependencies: QuotaPollingFamily._dependencies,
        allTransitiveDependencies:
            QuotaPollingFamily._allTransitiveDependencies,
        tab: tab,
      );

  QuotaPollingProvider._internal(
    super._createNotifier, {
    required super.name,
    required super.dependencies,
    required super.allTransitiveDependencies,
    required super.debugGetCreateSourceHash,
    required super.from,
    required this.tab,
  }) : super.internal();

  final String? tab;

  @override
  void runNotifierBuild(covariant QuotaPolling notifier) {
    return notifier.build(tab);
  }

  @override
  Override overrideWith(QuotaPolling Function() create) {
    return ProviderOverride(
      origin: this,
      override: QuotaPollingProvider._internal(
        () => create()..tab = tab,
        from: from,
        name: null,
        dependencies: null,
        allTransitiveDependencies: null,
        debugGetCreateSourceHash: null,
        tab: tab,
      ),
    );
  }

  @override
  AutoDisposeNotifierProviderElement<QuotaPolling, void> createElement() {
    return _QuotaPollingProviderElement(this);
  }

  @override
  bool operator ==(Object other) {
    return other is QuotaPollingProvider && other.tab == tab;
  }

  @override
  int get hashCode {
    var hash = _SystemHash.combine(0, runtimeType.hashCode);
    hash = _SystemHash.combine(hash, tab.hashCode);

    return _SystemHash.finish(hash);
  }
}

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
mixin QuotaPollingRef on AutoDisposeNotifierProviderRef<void> {
  /// The parameter `tab` of this provider.
  String? get tab;
}

class _QuotaPollingProviderElement
    extends AutoDisposeNotifierProviderElement<QuotaPolling, void>
    with QuotaPollingRef {
  _QuotaPollingProviderElement(super.provider);

  @override
  String? get tab => (origin as QuotaPollingProvider).tab;
}

// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

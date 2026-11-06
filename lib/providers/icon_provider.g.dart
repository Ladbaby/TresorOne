// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'icon_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$iconServiceHash() => r'9456c9732a37c00e01f0cc9810734fa54fbb3f04';

/// Icon service keyed on the daemon base URL. Rebuilt whenever the
/// connection switches endpoints so rate-limit state and the in-flight
/// map never leak across remotes.
///
/// Copied from [iconService].
@ProviderFor(iconService)
final iconServiceProvider = Provider<IconService>.internal(
  iconService,
  name: r'iconServiceProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$iconServiceHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
typedef IconServiceRef = ProviderRef<IconService>;
String _$iconForHash() => r'9cfcdba53ed8212f4764e786c04d9150e7ec805f';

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

/// Resolved icon source for a single model id. Uses the daemon-side
/// `/api/icons/{modelID}` endpoint and falls back to the local
/// [IconRegistry] when the fetch fails or the daemon is offline.
///
/// The icon service itself coalesces concurrent requests through its
/// internal in-flight map, so many widgets on the same model id only
/// trigger a single network call.
///
/// Copied from [iconFor].
@ProviderFor(iconFor)
const iconForProvider = IconForFamily();

/// Resolved icon source for a single model id. Uses the daemon-side
/// `/api/icons/{modelID}` endpoint and falls back to the local
/// [IconRegistry] when the fetch fails or the daemon is offline.
///
/// The icon service itself coalesces concurrent requests through its
/// internal in-flight map, so many widgets on the same model id only
/// trigger a single network call.
///
/// Copied from [iconFor].
class IconForFamily extends Family<AsyncValue<IconSource>> {
  /// Resolved icon source for a single model id. Uses the daemon-side
  /// `/api/icons/{modelID}` endpoint and falls back to the local
  /// [IconRegistry] when the fetch fails or the daemon is offline.
  ///
  /// The icon service itself coalesces concurrent requests through its
  /// internal in-flight map, so many widgets on the same model id only
  /// trigger a single network call.
  ///
  /// Copied from [iconFor].
  const IconForFamily();

  /// Resolved icon source for a single model id. Uses the daemon-side
  /// `/api/icons/{modelID}` endpoint and falls back to the local
  /// [IconRegistry] when the fetch fails or the daemon is offline.
  ///
  /// The icon service itself coalesces concurrent requests through its
  /// internal in-flight map, so many widgets on the same model id only
  /// trigger a single network call.
  ///
  /// Copied from [iconFor].
  IconForProvider call(String modelId) {
    return IconForProvider(modelId);
  }

  @override
  IconForProvider getProviderOverride(covariant IconForProvider provider) {
    return call(provider.modelId);
  }

  static const Iterable<ProviderOrFamily>? _dependencies = null;

  @override
  Iterable<ProviderOrFamily>? get dependencies => _dependencies;

  static const Iterable<ProviderOrFamily>? _allTransitiveDependencies = null;

  @override
  Iterable<ProviderOrFamily>? get allTransitiveDependencies =>
      _allTransitiveDependencies;

  @override
  String? get name => r'iconForProvider';
}

/// Resolved icon source for a single model id. Uses the daemon-side
/// `/api/icons/{modelID}` endpoint and falls back to the local
/// [IconRegistry] when the fetch fails or the daemon is offline.
///
/// The icon service itself coalesces concurrent requests through its
/// internal in-flight map, so many widgets on the same model id only
/// trigger a single network call.
///
/// Copied from [iconFor].
class IconForProvider extends AutoDisposeFutureProvider<IconSource> {
  /// Resolved icon source for a single model id. Uses the daemon-side
  /// `/api/icons/{modelID}` endpoint and falls back to the local
  /// [IconRegistry] when the fetch fails or the daemon is offline.
  ///
  /// The icon service itself coalesces concurrent requests through its
  /// internal in-flight map, so many widgets on the same model id only
  /// trigger a single network call.
  ///
  /// Copied from [iconFor].
  IconForProvider(String modelId)
    : this._internal(
        (ref) => iconFor(ref as IconForRef, modelId),
        from: iconForProvider,
        name: r'iconForProvider',
        debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
            ? null
            : _$iconForHash,
        dependencies: IconForFamily._dependencies,
        allTransitiveDependencies: IconForFamily._allTransitiveDependencies,
        modelId: modelId,
      );

  IconForProvider._internal(
    super._createNotifier, {
    required super.name,
    required super.dependencies,
    required super.allTransitiveDependencies,
    required super.debugGetCreateSourceHash,
    required super.from,
    required this.modelId,
  }) : super.internal();

  final String modelId;

  @override
  Override overrideWith(
    FutureOr<IconSource> Function(IconForRef provider) create,
  ) {
    return ProviderOverride(
      origin: this,
      override: IconForProvider._internal(
        (ref) => create(ref as IconForRef),
        from: from,
        name: null,
        dependencies: null,
        allTransitiveDependencies: null,
        debugGetCreateSourceHash: null,
        modelId: modelId,
      ),
    );
  }

  @override
  AutoDisposeFutureProviderElement<IconSource> createElement() {
    return _IconForProviderElement(this);
  }

  @override
  bool operator ==(Object other) {
    return other is IconForProvider && other.modelId == modelId;
  }

  @override
  int get hashCode {
    var hash = _SystemHash.combine(0, runtimeType.hashCode);
    hash = _SystemHash.combine(hash, modelId.hashCode);

    return _SystemHash.finish(hash);
  }
}

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
mixin IconForRef on AutoDisposeFutureProviderRef<IconSource> {
  /// The parameter `modelId` of this provider.
  String get modelId;
}

class _IconForProviderElement
    extends AutoDisposeFutureProviderElement<IconSource>
    with IconForRef {
  _IconForProviderElement(super.provider);

  @override
  String get modelId => (origin as IconForProvider).modelId;
}

String _$declaredIconForHash() => r'ca0d3849a78009a66922e27dd37b48d8fb61f992';

/// Resolved icon source for a CDN slug a provider recipe declared.
///
/// Separate from [iconFor] because the resolution rule differs: a declared slug
/// is requested verbatim (`?slug=1`) instead of being run through the daemon's
/// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
/// render the generic glyph even though the recipe named the right icon.
///
/// Copied from [declaredIconFor].
@ProviderFor(declaredIconFor)
const declaredIconForProvider = DeclaredIconForFamily();

/// Resolved icon source for a CDN slug a provider recipe declared.
///
/// Separate from [iconFor] because the resolution rule differs: a declared slug
/// is requested verbatim (`?slug=1`) instead of being run through the daemon's
/// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
/// render the generic glyph even though the recipe named the right icon.
///
/// Copied from [declaredIconFor].
class DeclaredIconForFamily extends Family<AsyncValue<IconSource>> {
  /// Resolved icon source for a CDN slug a provider recipe declared.
  ///
  /// Separate from [iconFor] because the resolution rule differs: a declared slug
  /// is requested verbatim (`?slug=1`) instead of being run through the daemon's
  /// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
  /// render the generic glyph even though the recipe named the right icon.
  ///
  /// Copied from [declaredIconFor].
  const DeclaredIconForFamily();

  /// Resolved icon source for a CDN slug a provider recipe declared.
  ///
  /// Separate from [iconFor] because the resolution rule differs: a declared slug
  /// is requested verbatim (`?slug=1`) instead of being run through the daemon's
  /// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
  /// render the generic glyph even though the recipe named the right icon.
  ///
  /// Copied from [declaredIconFor].
  DeclaredIconForProvider call(String slug) {
    return DeclaredIconForProvider(slug);
  }

  @override
  DeclaredIconForProvider getProviderOverride(
    covariant DeclaredIconForProvider provider,
  ) {
    return call(provider.slug);
  }

  static const Iterable<ProviderOrFamily>? _dependencies = null;

  @override
  Iterable<ProviderOrFamily>? get dependencies => _dependencies;

  static const Iterable<ProviderOrFamily>? _allTransitiveDependencies = null;

  @override
  Iterable<ProviderOrFamily>? get allTransitiveDependencies =>
      _allTransitiveDependencies;

  @override
  String? get name => r'declaredIconForProvider';
}

/// Resolved icon source for a CDN slug a provider recipe declared.
///
/// Separate from [iconFor] because the resolution rule differs: a declared slug
/// is requested verbatim (`?slug=1`) instead of being run through the daemon's
/// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
/// render the generic glyph even though the recipe named the right icon.
///
/// Copied from [declaredIconFor].
class DeclaredIconForProvider extends AutoDisposeFutureProvider<IconSource> {
  /// Resolved icon source for a CDN slug a provider recipe declared.
  ///
  /// Separate from [iconFor] because the resolution rule differs: a declared slug
  /// is requested verbatim (`?slug=1`) instead of being run through the daemon's
  /// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
  /// render the generic glyph even though the recipe named the right icon.
  ///
  /// Copied from [declaredIconFor].
  DeclaredIconForProvider(String slug)
    : this._internal(
        (ref) => declaredIconFor(ref as DeclaredIconForRef, slug),
        from: declaredIconForProvider,
        name: r'declaredIconForProvider',
        debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
            ? null
            : _$declaredIconForHash,
        dependencies: DeclaredIconForFamily._dependencies,
        allTransitiveDependencies:
            DeclaredIconForFamily._allTransitiveDependencies,
        slug: slug,
      );

  DeclaredIconForProvider._internal(
    super._createNotifier, {
    required super.name,
    required super.dependencies,
    required super.allTransitiveDependencies,
    required super.debugGetCreateSourceHash,
    required super.from,
    required this.slug,
  }) : super.internal();

  final String slug;

  @override
  Override overrideWith(
    FutureOr<IconSource> Function(DeclaredIconForRef provider) create,
  ) {
    return ProviderOverride(
      origin: this,
      override: DeclaredIconForProvider._internal(
        (ref) => create(ref as DeclaredIconForRef),
        from: from,
        name: null,
        dependencies: null,
        allTransitiveDependencies: null,
        debugGetCreateSourceHash: null,
        slug: slug,
      ),
    );
  }

  @override
  AutoDisposeFutureProviderElement<IconSource> createElement() {
    return _DeclaredIconForProviderElement(this);
  }

  @override
  bool operator ==(Object other) {
    return other is DeclaredIconForProvider && other.slug == slug;
  }

  @override
  int get hashCode {
    var hash = _SystemHash.combine(0, runtimeType.hashCode);
    hash = _SystemHash.combine(hash, slug.hashCode);

    return _SystemHash.finish(hash);
  }
}

@Deprecated('Will be removed in 3.0. Use Ref instead')
// ignore: unused_element
mixin DeclaredIconForRef on AutoDisposeFutureProviderRef<IconSource> {
  /// The parameter `slug` of this provider.
  String get slug;
}

class _DeclaredIconForProviderElement
    extends AutoDisposeFutureProviderElement<IconSource>
    with DeclaredIconForRef {
  _DeclaredIconForProviderElement(super.provider);

  @override
  String get slug => (origin as DeclaredIconForProvider).slug;
}

String _$iconIndexInfoHash() => r'1ecda09524c2569b9b7883fe513a07985301478b';

/// Current daemon-side icon index status. Rebuilt when [iconRefresh] completes.
///
/// Copied from [IconIndexInfo].
@ProviderFor(IconIndexInfo)
final iconIndexInfoProvider =
    AutoDisposeNotifierProvider<IconIndexInfo, IconIndexStatus>.internal(
      IconIndexInfo.new,
      name: r'iconIndexInfoProvider',
      debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
          ? null
          : _$iconIndexInfoHash,
      dependencies: null,
      allTransitiveDependencies: null,
    );

typedef _$IconIndexInfo = AutoDisposeNotifier<IconIndexStatus>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

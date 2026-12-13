// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'client_app_icon.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$simpleIconHash() => r'aa11311f5c05c77e590d85e4b4deeec80936e9b4';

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

/// Raw SVG bytes for [slug], or null when unavailable.
///
/// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
/// is identical for the lifetime of the process. A 404 is cached as null too —
/// asking again on every rebuild would be a request per frame.
///
/// Copied from [simpleIcon].
@ProviderFor(simpleIcon)
const simpleIconProvider = SimpleIconFamily();

/// Raw SVG bytes for [slug], or null when unavailable.
///
/// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
/// is identical for the lifetime of the process. A 404 is cached as null too —
/// asking again on every rebuild would be a request per frame.
///
/// Copied from [simpleIcon].
class SimpleIconFamily extends Family<AsyncValue<Uint8List?>> {
  /// Raw SVG bytes for [slug], or null when unavailable.
  ///
  /// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
  /// is identical for the lifetime of the process. A 404 is cached as null too —
  /// asking again on every rebuild would be a request per frame.
  ///
  /// Copied from [simpleIcon].
  const SimpleIconFamily();

  /// Raw SVG bytes for [slug], or null when unavailable.
  ///
  /// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
  /// is identical for the lifetime of the process. A 404 is cached as null too —
  /// asking again on every rebuild would be a request per frame.
  ///
  /// Copied from [simpleIcon].
  SimpleIconProvider call(String slug) {
    return SimpleIconProvider(slug);
  }

  @override
  SimpleIconProvider getProviderOverride(
    covariant SimpleIconProvider provider,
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
  String? get name => r'simpleIconProvider';
}

/// Raw SVG bytes for [slug], or null when unavailable.
///
/// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
/// is identical for the lifetime of the process. A 404 is cached as null too —
/// asking again on every rebuild would be a request per frame.
///
/// Copied from [simpleIcon].
class SimpleIconProvider extends FutureProvider<Uint8List?> {
  /// Raw SVG bytes for [slug], or null when unavailable.
  ///
  /// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
  /// is identical for the lifetime of the process. A 404 is cached as null too —
  /// asking again on every rebuild would be a request per frame.
  ///
  /// Copied from [simpleIcon].
  SimpleIconProvider(String slug)
    : this._internal(
        (ref) => simpleIcon(ref as SimpleIconRef, slug),
        from: simpleIconProvider,
        name: r'simpleIconProvider',
        debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
            ? null
            : _$simpleIconHash,
        dependencies: SimpleIconFamily._dependencies,
        allTransitiveDependencies: SimpleIconFamily._allTransitiveDependencies,
        slug: slug,
      );

  SimpleIconProvider._internal(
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
    FutureOr<Uint8List?> Function(SimpleIconRef provider) create,
  ) {
    return ProviderOverride(
      origin: this,
      override: SimpleIconProvider._internal(
        (ref) => create(ref as SimpleIconRef),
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
  FutureProviderElement<Uint8List?> createElement() {
    return _SimpleIconProviderElement(this);
  }

  @override
  bool operator ==(Object other) {
    return other is SimpleIconProvider && other.slug == slug;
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
mixin SimpleIconRef on FutureProviderRef<Uint8List?> {
  /// The parameter `slug` of this provider.
  String get slug;
}

class _SimpleIconProviderElement extends FutureProviderElement<Uint8List?>
    with SimpleIconRef {
  _SimpleIconProviderElement(super.provider);

  @override
  String get slug => (origin as SimpleIconProvider).slug;
}

// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package

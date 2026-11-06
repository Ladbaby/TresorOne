import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../services/icon_service.dart';
import '../widgets/icon_registry.dart';
import 'connection_provider.dart';

part 'icon_provider.g.dart';

/// Icon service keyed on the daemon base URL. Rebuilt whenever the
/// connection switches endpoints so rate-limit state and the in-flight
/// map never leak across remotes.
@Riverpod(keepAlive: true)
IconService iconService(Ref ref) {
  final connection = ref.watch(connectionNotifierProvider);
  final service = IconService(baseUrl: connection.config.baseUrl);
  ref.onDispose(service.dispose);
  return service;
}

/// Resolved icon source for a single model id. Uses the daemon-side
/// `/api/icons/{modelID}` endpoint and falls back to the local
/// [IconRegistry] when the fetch fails or the daemon is offline.
///
/// The icon service itself coalesces concurrent requests through its
/// internal in-flight map, so many widgets on the same model id only
/// trigger a single network call.
@riverpod
Future<IconSource> iconFor(Ref ref, String modelId) async {
  final connection = ref.watch(connectionNotifierProvider);
  if (!connection.isConnected) {
    return _resolveLocal(modelId);
  }
  final service = ref.watch(iconServiceProvider);
  final remote = await service.fetch(modelId);
  if (!remote.isMissing && remote.bytes != null) return remote;
  return _resolveLocal(modelId);
}

/// Resolved icon source for a CDN slug a provider recipe declared.
///
/// Separate from [iconFor] because the resolution rule differs: a declared slug
/// is requested verbatim (`?slug=1`) instead of being run through the daemon's
/// name-pattern table, which would rewrite e.g. "ai302-color" to "ai-color" and
/// render the generic glyph even though the recipe named the right icon.
@riverpod
Future<IconSource> declaredIconFor(Ref ref, String slug) async {
  final connection = ref.watch(connectionNotifierProvider);
  if (!connection.isConnected) {
    return _resolveLocal(slug);
  }
  final service = ref.watch(iconServiceProvider);
  final remote = await service.fetchSlug(slug);
  if (!remote.isMissing && remote.bytes != null) return remote;
  return _resolveLocal(slug);
}

/// Current daemon-side icon index status. Rebuilt when [iconRefresh] completes.
@riverpod
class IconIndexInfo extends _$IconIndexInfo {
  @override
  IconIndexStatus build() => IconIndexStatus.empty;

  /// Trigger a daemon-side index refresh. Result is stashed in [state] so
  /// the Settings screen and any other consumers can render the new
  /// version + slug count without re-fetching.
  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    final service = ref.read(iconServiceProvider);
    state = await service.refreshIndex();
  }
}

IconSource _resolveLocal(String modelId) {
  final asset = IconRegistry.resolveLocal(modelId);
  return asset != null ? IconSource.local(asset) : IconSource.missing;
}

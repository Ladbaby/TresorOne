import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'connection_provider.dart';
import 'icon_provider.dart';
import 'api_client_provider.dart';

part 'downstream_provider.g.dart';

@Riverpod(keepAlive: true)
class Downstreams extends _$Downstreams {
  @override
  AsyncValue<List<Downstream>> build() {
    // Auto-refresh on first build so data loads even if the provider was
    // disposed and recreated. keepAlive: true prevents auto-dispose, but
    // build runs on first access. The catchError handles test environments
    // where the ProviderContainer may be disposed before the microtask fires.
    Future.microtask(() => refresh().catchError((_) {}));
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    state = const AsyncValue.loading();
    try {
      final list = await service.list();
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> create(Downstream downstream) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    try {
      await service.create(downstream);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> update(Downstream downstream) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    try {
      await service.update(downstream);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> delete(String id) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    try {
      await service.delete(id);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Fetch models from the upstream provider for a saved downstream.
  /// Mirrors [DownstreamService.fetchModels]; we re-fetch the canonical
  /// downstream list so the detail pane updates immediately.
  Future<void> fetchModels(String id) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      await service.fetchModels(id);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Remove a single model id from a saved downstream without opening
  /// the form. Used by the detail pane's chip swipe-to-delete.
  Future<void> removeModelId(String id, String modelId) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      await service.removeModelId(id, modelId);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Patch a subset of fields on a saved downstream (e.g. toggle a
  /// format, change base_url, replace api_key). Mirrors
  /// [DownstreamService.patchFields]. The detail pane uses this for
  /// inline edits so we don't have to round-trip the whole row.
  Future<void> patch(String id, Map<String, dynamic> patch) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      await service.patchFields(id, patch);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Fetch the unmasked API key for a saved downstream via
  /// `GET /api/downstreams/{id}?reveal=1`. Returns `null` when the
  /// downstream has no key saved or the server response can't be parsed.
  Future<String?> revealApiKey(String id) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    return service.revealApiKey(id);
  }

  /// Append a model ID to a saved downstream without opening the form.
  /// Mirrors [DownstreamService.addModelId].
  Future<void> addModelId(String id, String modelId) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      await service.addModelId(id, modelId);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Best-effort icon index refresh when downstreams change. Just like
  /// aliases, fresh output_model_ids deserve a fresh server-side slug
  /// catalog so the first chip render doesn't 404 against a stale index.
  void _kickIconRefresh() {
    try {
      ref.read(iconIndexInfoProvider.notifier).refresh().catchError((_) {
        if (kDebugMode) {
          debugPrint('downstream_provider: icon index refresh failed');
        }
      });
    } catch (_) {
      // iconIndexInfoProvider may not be initialized in test contexts.
    }
  }
}

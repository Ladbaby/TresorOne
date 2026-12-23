import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/alias.dart';
import '../models/alias_template.dart';
import '../models/downstream.dart';
import '../services/alias_service.dart';
import 'connection_provider.dart';
import 'downstream_provider.dart';
import 'icon_provider.dart';
import 'api_client_provider.dart';

part 'alias_provider.g.dart';

@Riverpod(keepAlive: true)
class Aliases extends _$Aliases {
  bool _disposed = false;
  bool _disposalTracked = false;

  @override
  AsyncValue<List<AliasGroup>> build() {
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
    final service = AliasService(client);

    // Only show a loading spinner on the initial load (when no data
    // exists yet). Subsequent refreshes keep the cached data visible
    // so the UI never blanks out on high-latency connections.
    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    try {
      final groups = await service.listGroups();
      state = AsyncValue.data(groups);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<Alias?> create(Alias alias) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      final created = await service.create(alias);
      _kickIconRefresh();
      await refresh();
      return created;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<void> update(Alias alias) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.update(alias);
      _kickIconRefresh();
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Create an alias group from one of the empty tab's alias templates.
  ///
  /// One alias row per pick, in the template's priority order (the daemon
  /// assigns `option_order` from insertion order), then the group's routing
  /// mode. Errors propagate so the caller can report them inline without
  /// replacing the tab with an error view; a half-made group is removed again
  /// so the user is never left with a template's first option alone.
  Future<String> createFromTemplate(AliasTemplate template) async {
    if (!template.available) {
      throw StateError('Template ${template.kind.name} cannot be made');
    }
    final service = AliasService(ref.read(apiClientProvider));
    var created = 0;
    try {
      for (final pick in template.picks) {
        await service.create(
          Alias(
            id: '',
            inputModelId: template.inputModelId,
            downstreamId: pick.downstreamId,
            downstreamName: pick.providerName,
            outputModelId: pick.modelId,
            isActive: false,
            groupOrder: 0,
            createdAt: DateTime.now(),
          ),
        );
        created++;
      }
      await service.updateGroup(
        template.inputModelId,
        routeMode: template.routeMode,
      );
    } catch (_) {
      if (created > 0) {
        try {
          await service.deleteGroup(template.inputModelId);
        } catch (_) {
          // Best effort: the original failure is what the user needs to see.
        }
      }
      rethrow;
    }
    _kickIconRefresh();
    await refresh();
    return template.inputModelId;
  }

  Future<void> delete(String id) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.delete(id);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Best-effort refresh for flows the user did not start on the Aliases tab.
  ///
  /// [refresh] reports failures through `state`, which would replace a
  /// perfectly good grid with an error view because a background check failed.
  /// This variant never transitions to loading or error: on success it swaps
  /// in the fresh groups and returns them, otherwise it leaves the cache
  /// untouched and returns `null` so the caller can decide to skip its work.
  ///
  /// Returns `null` for the wrong session too: a disconnection or reconnect
  /// means the cached groups belong to a daemon we can no longer describe.
  Future<List<AliasGroup>?> refreshSilently() async {
    if (_disposed) return null;
    if (!_disposalTracked) {
      _disposalTracked = true;
      ref.onDispose(() => _disposed = true);
    }
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return null;

    try {
      final groups = await AliasService(
        ref.read(apiClientProvider),
      ).listGroups();
      if (_disposed) return null;
      final current = ref.read(connectionNotifierProvider);
      // The fetch may have crossed a reconnect; publishing the old daemon's
      // groups into the new session would misdescribe routing.
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        return null;
      }
      state = AsyncValue.data(groups);
      return groups;
    } catch (_) {
      // Deliberately swallowed: this is a background convenience, and the
      // caller has no user-facing action to offer for it.
      return null;
    }
  }

  /// Activate an alias (hot-switch).
  Future<void> activate(String id) async {
    if (_disposed) return;
    if (!_disposalTracked) {
      _disposalTracked = true;
      ref.onDispose(() => _disposed = true);
    }
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    final targets = ref.read(downstreamsProvider);
    final groups = state.value;
    if (targets.hasError || targets.value == null || groups == null) return;
    if (groups.any(
      (g) => !g.supportsActivation && g.options.any((a) => a.id == id),
    ))
      return;
    final options = groups.expand((g) => g.options).where((a) => a.id == id);
    if (options.isEmpty ||
        !targets.value!.any(
          (d) => d.id == options.first.downstreamId && d.isEnabled,
        ))
      return;
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);
    bool isOriginalSession() {
      if (_disposed) return false;
      final current = ref.read(connectionNotifierProvider);
      return current.isConnected &&
          identical(current.config, connection.config) &&
          current.token == connection.token;
    }

    try {
      final activated = await service.activate(id);
      // The write may have reached the original daemon, but its response
      // must not mark an alias active in a replacement session's cache.
      if (!isOriginalSession()) return;
      // Replace the matching alias in its group with the server's
      // canonical response. This keeps the scroll position intact
      // (unlike calling `refresh()`, which would briefly transition
      // through `AsyncValue.loading` and lose the list's scroll
      // offset on re-render).
      final current = state.value;
      if (current != null) {
        final inputModelId = activated.inputModelId;
        final updated = current.map((group) {
          if (group.inputModelId != inputModelId) return group;
          final updatedOptions = group.options
              .map((a) => a.copyWith(isActive: a.id == activated.id))
              .toList();
          return group.copyWith(
            activeId: activated.id,
            options: updatedOptions,
          );
        }).toList();
        state = AsyncValue.data(updated);
      }
    } catch (e, st) {
      if (!isOriginalSession()) return;
      state = AsyncValue.error(e, st);
    }
  }

  /// Update only the announced names of a regex alias group.
  ///
  /// The daemon stores announced_names at the group level (every sibling
  /// row carries the same value). We PUT the first option's id with the
  /// new list; the server propagates the change to all siblings and
  /// returns the updated option. We then refresh the cached groups so the
  /// UI reflects the new announced_names immediately.
  Future<void> updateAnnouncedNames({
    required String inputModelId,
    required List<String> names,
  }) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      final current = state.value;
      if (current == null) return;
      final group = current.firstWhere(
        (g) => g.inputModelId == inputModelId,
        orElse: () => throw StateError(
          'No alias group found for input_model_id "$inputModelId"',
        ),
      );
      if (group.options.isEmpty) return;
      final firstOption = group.options.first;

      await service.updateAnnouncedNames(
        optionId: firstOption.id,
        inputModelId: group.inputModelId,
        downstreamId: firstOption.downstreamId,
        outputModelId: firstOption.outputModelId,
        isRegex: group.options.any((o) => o.isRegex),
        announcedNames: names,
      );
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Apply the canonical group response without losing the list on failures.
  /// Errors propagate to the initiating control for inline feedback.
  Future<void> updateGroup(
    String inputModelId, {
    AliasRouteMode? routeMode,
    List<String>? optionOrder,
  }) async {
    if (_disposed) return;
    if (!_disposalTracked) {
      _disposalTracked = true;
      ref.onDispose(() => _disposed = true);
    }
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;
    final updated = await AliasService(
      ref.read(apiClientProvider),
    ).updateGroup(inputModelId, routeMode: routeMode, optionOrder: optionOrder);
    if (_disposed) return;
    final current = ref.read(connectionNotifierProvider);
    if (!current.isConnected ||
        !identical(current.config, connection.config) ||
        current.token != connection.token)
      return;
    final groups = state.value;
    if (groups == null) return;
    state = AsyncValue.data([
      for (final group in groups)
        if (group.inputModelId == inputModelId)
          _withDisplayFields(updated, group)
        else
          group,
    ]);
  }

  /// Re-attach the display-only fields the group endpoint does not return.
  ///
  /// `PUT /api/aliases/group/{id}` answers with the group's routing rows, which
  /// carry ids and ordering but not the provider-derived labels — no
  /// `downstream_name`, no `downstream_icon`, no `api_formats`. Swapping that
  /// response straight into the cache therefore made every option card fall
  /// back to printing its `downstream_id` after a reorder or a route-mode
  /// change, even though nothing about the provider had changed.
  AliasGroup _withDisplayFields(AliasGroup updated, AliasGroup previous) =>
      mergeAliasDisplayFields(
        updated: updated,
        previous: previous,
        providers: ref.read(downstreamsProvider).value ?? const [],
      );

  /// Reorder groups.
  Future<void> reorderGroups(List<String> order) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.reorderGroups(order);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> deleteGroup(String inputModelId) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.deleteGroup(inputModelId);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Best-effort trigger of the daemon-side icon index refresh. New
  /// output model ids that the daemon hasn't seen before are likely to
  /// miss the cached CDN index, so we nudge a sync to catch them up.
  /// Failures here are non-fatal — the offline fallbacks cover it.
  void _kickIconRefresh() {
    try {
      ref.read(iconIndexInfoProvider.notifier).refresh().catchError((_) {
        if (kDebugMode) {
          debugPrint('alias_provider: icon index refresh failed');
        }
      });
    } catch (_) {
      // iconIndexInfoProvider may not be initialized in test contexts.
    }
  }
}

/// Fill in the provider-derived display fields a group response omits.
///
/// The group endpoint returns routing data (ids, ordering, the mode), not the
/// joined provider labels. The rows are unchanged by a reorder or a mode change,
/// so the previously cached copy of each row is the right source for its name,
/// icon and API formats; the provider list is the fallback for a row that was
/// never labelled — for example one added by another client since the last full
/// refresh.
///
/// A field the response *does* carry always wins, so a genuine rename on the
/// daemon is still picked up.
AliasGroup mergeAliasDisplayFields({
  required AliasGroup updated,
  required AliasGroup previous,
  required List<Downstream> providers,
}) {
  final cachedById = {for (final o in previous.options) o.id: o};
  final providerById = {for (final d in providers) d.id: d};
  return updated.copyWith(
    options: [
      for (final option in updated.options)
        _withProviderLabels(option, cachedById[option.id], providerById),
    ],
  );
}

Alias _withProviderLabels(
  Alias option,
  Alias? cached,
  Map<String, Downstream> providers,
) {
  final provider = providers[option.downstreamId];
  final name =
      option.downstreamName ?? cached?.downstreamName ?? provider?.name;
  final icon =
      option.downstreamIcon ?? cached?.downstreamIcon ?? provider?.icon;
  final cachedFormats = cached?.apiFormats ?? const <String>[];
  final formats = option.apiFormats.isNotEmpty
      ? option.apiFormats
      : (cachedFormats.isNotEmpty
            ? cachedFormats
            : provider?.apiFormats ?? const <String>[]);
  if (name == option.downstreamName &&
      icon == option.downstreamIcon &&
      formats == option.apiFormats) {
    return option;
  }
  return option.copyWith(
    downstreamName: name,
    downstreamIcon: icon,
    apiFormats: formats,
  );
}

/// Flatten alias groups into a flat list of aliases for providers that need it.
final aliasFlatProvider = Provider<List<Alias>>((ref) {
  final groups = ref.watch(aliasesProvider);
  return groups.when(
    data: (list) => list.expand((g) => g.options).toList(),
    loading: () => [],
    error: (_, _) => [],
  );
});

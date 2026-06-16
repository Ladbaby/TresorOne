import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/alias.dart';
import '../services/alias_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'alias_provider.g.dart';

@Riverpod(keepAlive: true)
class Aliases extends _$Aliases {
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

    state = const AsyncValue.loading();
    try {
      final groups = await service.listGroups();
      state = AsyncValue.data(groups);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> create(Alias alias) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.create(alias);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> update(Alias alias) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.update(alias);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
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

  /// Activate an alias (hot-switch).
  Future<void> activate(String id) async {
    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    try {
      await service.activate(id);
      // Optimistically update
      final current = state.value;
      if (current != null) {
        final updated = current.map((group) {
          final option = group.options.where((a) => a.id == id).toList();
          if (option.isEmpty) return group;

          final inputModelId = option.first.inputModelId;

          // Deactivate all options in this group
          final updatedOptions = group.options.map((a) {
            if (a.id == id) return a.copyWith(isActive: true);
            if (a.inputModelId == inputModelId)
              return a.copyWith(isActive: false);
            return a;
          }).toList();

          return AliasGroup(
            inputModelId: group.inputModelId,
            activeId: id,
            options: updatedOptions,
          );
        }).toList();
        state = AsyncValue.data(updated);
      }
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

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
}

/// Flatten alias groups into a flat list of aliases for providers that need it.
final aliasFlatProvider = Provider<List<Alias>>((ref) {
  final groups = ref.watch(aliasesProvider);
  return groups.when(
    data: (list) => list.expand((g) => g.options).toList(),
    loading: () => [],
    error: (_, __) => [],
  );
});

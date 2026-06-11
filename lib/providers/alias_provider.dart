import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/alias.dart';
import '../services/alias_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'alias_provider.g.dart';

@riverpod
class Aliases extends _$Aliases {
  @override
  AsyncValue<List<Alias>> build() {
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.watch(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = AliasService(client);

    state = const AsyncValue.loading();
    try {
      final list = await service.list();
      state = AsyncValue.data(list);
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
      final activated = await service.activate(id);
      // Optimistically update
      final current = state.value;
      if (current != null) {
        final updated = current.map((a) {
          if (a.id == id) return a.copyWith(isActive: true);
          if (a.inputModelId == activated.inputModelId && a.id != id) return a.copyWith(isActive: false);
          return a;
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

/// Groups aliases by input model ID.
final aliasGroupsProvider = Provider<List<AliasGroup>>((ref) {
  final aliases = ref.watch(aliasesProvider);
  return aliases.when(
    data: (list) {
      final groups = <String, AliasGroup>{};
      for (final alias in list) {
        groups.putIfAbsent(alias.inputModelId, () => AliasGroup(
          inputModelId: alias.inputModelId,
          activeId: null,
          options: [],
        ));
        groups[alias.inputModelId]!.options.add(alias);
        if (alias.isActive) {
          groups[alias.inputModelId] = AliasGroup(
            inputModelId: alias.inputModelId,
            activeId: alias.id,
            options: groups[alias.inputModelId]!.options,
          );
        }
      }
      return groups.values.toList();
    },
    loading: () => [],
    error: (_, __) => [],
  );
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/rule.dart';
import '../services/rule_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'rule_provider.g.dart';

@Riverpod(keepAlive: true)
class Rules extends _$Rules {
  @override
  AsyncValue<List<Rule>> build() {
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = RuleService(client);

    // Only show a loading spinner on the initial load (when no data
    // exists yet). Subsequent refreshes keep the cached data visible
    // so the UI never blanks out on high-latency connections.
    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    try {
      final list = await service.list();
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> create(Rule rule) async {
    final client = ref.read(apiClientProvider);
    final service = RuleService(client);

    try {
      await service.create(rule);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> update(Rule rule, {bool includePipeline = true}) async {
    final client = ref.read(apiClientProvider);
    final service = RuleService(client);

    try {
      await service.update(rule, includePipeline: includePipeline);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    final client = ref.read(apiClientProvider);
    final service = RuleService(client);

    try {
      await service.delete(id);
      await refresh();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Toggle enabled/disabled.
  Future<void> setEnabled(String id, bool enabled) async {
    final client = ref.read(apiClientProvider);
    final service = RuleService(client);

    // Optimistic update
    final currentValue = state.value;
    if (currentValue != null) {
      final updated = currentValue
          .map((r) => r.id == id ? r.copyWith(isEnabled: enabled) : r)
          .toList();
      state = AsyncValue.data(updated);
    }

    try {
      await service.setEnabled(id, enabled);
    } catch (e, st) {
      // Revert on error
      await refresh();
      state = AsyncValue.error(e, st);
    }
  }
}

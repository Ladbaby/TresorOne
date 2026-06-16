import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'connection_provider.dart';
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
}

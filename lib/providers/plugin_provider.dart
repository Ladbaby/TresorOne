import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/plugin.dart';
import '../services/plugin_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'plugin_provider.g.dart';

@Riverpod(keepAlive: true)
class Plugins extends _$Plugins {
  @override
  AsyncValue<List<Plugin>> build() {
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = PluginService(client);

    // Only show a loading spinner on the initial load (when no data
    // exists yet). Subsequent refreshes keep the cached data visible
    // so the UI never blanks out on high-latency connections.
    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    try {
      final list = await service.list();
      final sorted = List<Plugin>.from(list)
        ..sort((a, b) => a.id.compareTo(b.id));
      state = AsyncValue.data(sorted);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

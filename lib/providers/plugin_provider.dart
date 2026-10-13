import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/plugin.dart';
import '../services/plugin_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'plugin_provider.g.dart';

/// Only connection/session changes invalidate catalogs, not version probes.
(String, String?, bool) pluginConnectionIdentity(ConnectionState connection) =>
    (connection.config.baseUrl, connection.token, connection.isConnected);

@Riverpod(keepAlive: true)
class Plugins extends _$Plugins {
  int _generation = 0;
  int _request = 0;
  bool _disposed = false;

  @override
  AsyncValue<List<Plugin>> build() {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    ref.listen(connectionNotifierProvider.select(pluginConnectionIdentity), (
      previous,
      next,
    ) {
      _generation++;
      _request++;
      state = const AsyncValue.loading();
      if (next.$3) Future.microtask(refresh);
    });
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (_disposed || !connection.isConnected) return;
    final generation = _generation;
    final request = ++_request;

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
      if (_disposed || generation != _generation || request != _request) return;
      state = AsyncValue.data(sorted);
    } catch (e, st) {
      if (_disposed || generation != _generation || request != _request) return;
      state = AsyncValue.error(e, st);
    }
  }
}

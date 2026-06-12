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
    final connection = ref.watch(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = PluginService(client);

    state = const AsyncValue.loading();
    try {
      final list = await service.list();
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

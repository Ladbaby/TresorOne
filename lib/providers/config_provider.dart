import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/runtime_config.dart';
import '../services/config_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'config_provider.g.dart';

@Riverpod(keepAlive: true)
class RuntimeConfigNotifier extends _$RuntimeConfigNotifier {
  @override
  AsyncValue<RuntimeConfig> build() {
    return const AsyncValue.loading();
  }

  Future<void> refresh() async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = ConfigService(client);

    // Only show a loading spinner on the initial load (when no data
    // exists yet). Subsequent refreshes keep the cached data visible
    // so the UI never blanks out on high-latency connections.
    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    try {
      final config = await service.get();
      state = AsyncValue.data(config);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> update(RuntimeConfig config) async {
    final client = ref.read(apiClientProvider);
    final service = ConfigService(client);

    try {
      final updated = await service.update(config);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> setLogLevel(String level) async {
    final client = ref.read(apiClientProvider);
    final service = ConfigService(client);

    try {
      final newLevel = await service.setLogLevel(level);
      final current = state.value;
      if (current != null) {
        state = AsyncValue.data(current.copyWith(logLevel: newLevel));
      }
      // Verify by reading back from the dedicated log level endpoint
      final verifiedLevel = await service.getLogLevel();
      if (current != null) {
        state = AsyncValue.data(current.copyWith(logLevel: verifiedLevel));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> changeAdminPassword(String password) async {
    final client = ref.read(apiClientProvider);
    final service = ConfigService(client);

    state = const AsyncValue.loading();
    try {
      final updated = await service.changeAdminPassword(password);
      state = AsyncValue.data(updated);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/runtime_config.dart';
import '../services/config_service.dart';
import 'connection_provider.dart';
import 'api_client_provider.dart';

part 'config_provider.g.dart';

@Riverpod(keepAlive: true)
class RuntimeConfigNotifier extends _$RuntimeConfigNotifier {
  Future<void> _pending = Future.value();

  @override
  AsyncValue<RuntimeConfig> build() => const AsyncValue.loading();

  // Reads share the queue so a stale refresh cannot replace a newer write.
  Future<void> _enqueue(Future<void> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> refresh() => _enqueue(() async {
    if (!ref.read(connectionNotifierProvider).isConnected) return;
    final client = ref.read(apiClientProvider);
    final baseUrl = client.baseUrl;
    final service = ConfigService(client);
    try {
      final config = await service.get();
      if (identical(client, ref.read(apiClientProvider)) &&
          client.baseUrl == baseUrl) {
        state = AsyncValue.data(config);
      }
    } catch (e, st) {
      if (!state.hasValue) state = AsyncValue.error(e, st);
    }
  });

  /// Keeps the last confirmed config on errors; callers display the failure.
  Future<void> patch(RuntimeConfigPatch patch) {
    void validateConnection() {
      if (!ref.read(connectionNotifierProvider).isConnected) {
        throw StateError('Connect to a daemon before saving settings.');
      }
    }

    validateConnection();
    final client = ref.read(apiClientProvider);
    final baseUrl = client.baseUrl;
    return _enqueue(() async {
      validateConnection();
      if (!identical(client, ref.read(apiClientProvider)) ||
          client.baseUrl != baseUrl) {
        throw StateError('Connection changed before setting could be saved');
      }
      final updated = await ConfigService(client).patch(patch);
      if (identical(client, ref.read(apiClientProvider)) &&
          client.baseUrl == baseUrl) {
        state = AsyncValue.data(updated);
      } else {
        throw StateError('Connection changed while saving setting');
      }
    });
  }

  Future<void> setLogLevel(String level) =>
      patch(RuntimeConfigPatch(logLevel: level));
}

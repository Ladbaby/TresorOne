import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/models/connection_config.dart';

void main() {
  group('ConnectionNotifier', () {
    late ProviderContainer container;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      container = ProviderContainer();
    });

    tearDown(() {
      SharedPreferences.resetStatic();
      container.dispose();
    });

    test('initial state is disconnected with default config', () {
      final state = container.read(connectionNotifierProvider);

      expect(state.isConnected, isFalse);
      expect(state.token, isNull);
      expect(state.config.host, '127.0.0.1');
      expect(state.config.port, 11510);
      expect(state.config.isLocalMode, isFalse);
    });

    test('connectRemote updates config and clears token', () {
      container
          .read(connectionNotifierProvider.notifier)
          .connectRemote(
            endpoint: 'https://192.168.1.1:8080',
          );

      final state = container.read(connectionNotifierProvider);

      expect(state.isConnected, isFalse);
      expect(state.token, isNull);
      expect(state.config.host, '192.168.1.1');
      expect(state.config.port, 8080);
      expect(state.config.useTls, isTrue);
      expect(state.config.isLocalMode, isFalse);
      expect(state.config.endpoint, 'https://192.168.1.1:8080');
    });

    test('switchToLocal sets local mode config', () {
      container
          .read(connectionNotifierProvider.notifier)
          .switchToLocal(port: 11511, adminPassword: 'local-pass');

      final state = container.read(connectionNotifierProvider);

      expect(state.isConnected, isTrue);
      expect(state.token, 'local-pass');
      expect(state.config.isLocalMode, isTrue);
      expect(state.config.host, '127.0.0.1');
      expect(state.config.port, 11511);
      expect(state.config.adminPassword, 'local-pass');
    });

    test('ConnectionConfig.baseUrl builds correct URL', () {
      // With endpoint set, baseUrl uses endpoint directly
      final config = ConnectionConfig.remote(
        endpoint: 'https://10.0.0.1:8080',
      );

      expect(config.baseUrl, 'https://10.0.0.1:8080');
      expect(config.host, '10.0.0.1');
      expect(config.port, 8080);
      expect(config.useTls, isTrue);

      // Without endpoint, baseUrl composes from parts
      final httpConfig = ConnectionConfig(
        host: '10.0.0.1',
        port: 8080,
        useTls: false,
      );

      expect(httpConfig.baseUrl, 'http://10.0.0.1:8080');
    });

    test('ConnectionConfig.copyWith preserves unchanged fields', () {
      final config = ConnectionConfig(
        host: '10.0.0.1',
        port: 8080,
        useTls: true,
        adminPassword: 'secret',
        isLocalMode: false,
        endpoint: 'https://10.0.0.1:8080',
      );

      final updated = config.copyWith(host: '10.0.0.2');

      expect(updated.host, '10.0.0.2');
      expect(updated.port, 8080);
      expect(updated.useTls, isTrue);
      expect(updated.adminPassword, 'secret');
      expect(updated.endpoint, 'https://10.0.0.1:8080');
    });

    test('ConnectionState.connected factory sets correct values', () {
      final state = ConnectionState.connected(
        config: const ConnectionConfig(host: 'test', port: 80),
        token: 'tok-123',
      );

      expect(state.isConnected, isTrue);
      expect(state.token, 'tok-123');
    });

    test('ConnectionState.disconnected factory sets correct values', () {
      final state = ConnectionState.disconnected(
        config: const ConnectionConfig(host: 'test', port: 80),
      );

      expect(state.isConnected, isFalse);
      expect(state.token, isNull);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/runtime_config.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/config_provider.dart';
import 'package:tresor_one/services/config_service.dart';
import 'package:tresor_one/screens/settings/settings_pages.dart';

class RecordingConfig extends RuntimeConfigNotifier {
  final List<RuntimeConfigPatch> writes = [];
  @override
  AsyncValue<RuntimeConfig> build() => const AsyncValue.data(
    RuntimeConfig(proxyMode: 'auto', bindAddr: '127.0.0.1:9000'),
  );
  @override
  Future<void> patch(RuntimeConfigPatch patch) async {
    writes.add(patch);
  }
}

class TestConnection extends connection.ConnectionNotifier {
  final bool local;
  final String? version;
  final bool connected;
  TestConnection(this.local, {this.version = 'v0.12.0', this.connected = true});
  @override
  connection.ConnectionState build() => connection.ConnectionState(
    config: ConnectionConfig(host: 'localhost', port: 9000, isLocalMode: local),
    isConnected: connected,
    daemonVersion: DaemonVersion(version: version),
  );
}

void main() {
  testWidgets('listener saves on completion without an apply button', (
    tester,
  ) async {
    final config = RecordingConfig();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => TestConnection(false),
          ),
          runtimeConfigNotifierProvider.overrideWith(() => config),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: BindAddressControl(
              config: RuntimeConfig(
                proxyMode: 'auto',
                bindAddr: '127.0.0.1:9000',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Apply listening address'), findsNothing);
    final field = find.byType(TextField);
    expect(
      tester.widget<TextField>(field).decoration!.border,
      InputBorder.none,
    );
    await tester.enterText(field, '[::1]:9001');
    expect(config.writes, isEmpty);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(config.writes, hasLength(1));
    expect(config.writes.single.bindAddr, '[::1]:9001');
    await tester.enterText(field, 'invalid');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(config.writes, hasLength(1));
    expect(tester.widget<TextField>(field).decoration!.errorText, isNotNull);
  });

  testWidgets('connected listener editing does not require version metadata', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => TestConnection(false, version: null),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: BindAddressControl(
              config: RuntimeConfig(
                proxyMode: 'auto',
                bindAddr: '127.0.0.1:9000',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    expect(find.textContaining('requires confirmed stable'), findsNothing);
  });

  testWidgets(
    'late config populates pristine draft; refresh preserves typing',
    (tester) async {
      final config = ValueNotifier(const RuntimeConfig(proxyMode: 'auto'));
      addTearDown(config.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(
              () => TestConnection(false),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<RuntimeConfig>(
                valueListenable: config,
                builder: (_, value, _) => BindAddressControl(config: value),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(TextField), findsNothing);
      config.value = const RuntimeConfig(
        proxyMode: 'auto',
        bindAddr: '127.0.0.1:9000',
      );
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '127.0.0.1:9000',
      );
      await tester.enterText(find.byType(TextField), '[::1]:9001');
      config.value = const RuntimeConfig(
        proxyMode: 'auto',
        bindAddr: '127.0.0.1:9002',
      );
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '[::1]:9001',
      );
      expect(find.text('Apply listening address'), findsNothing);
    },
  );

  testWidgets('disconnected listener cannot be edited', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => TestConnection(false, connected: false),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: BindAddressControl(
              config: RuntimeConfig(
                proxyMode: 'auto',
                bindAddr: '127.0.0.1:9000',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Connect to a daemon to edit its listening address.'),
      findsOneWidget,
    );
  });

  testWidgets('managed local mode explains policy without an editor', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => TestConnection(true),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: BindAddressControl(
              config: RuntimeConfig(
                proxyMode: 'auto',
                bindAddr: '127.0.0.1:9000',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(
      find.textContaining('local startup would overwrite it'),
      findsOneWidget,
    );
  });
}

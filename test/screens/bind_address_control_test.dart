import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/runtime_config.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/screens/settings/settings_pages.dart';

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
      expect(
        find.textContaining('effective only after daemon restart'),
        findsOneWidget,
      );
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

import 'dart:convert';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/api_client_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/screens/rules/plugin_install_section.dart';
import 'package:tresor_one/screens/rules/plugin_package_section.dart';

class _Connection extends ConnectionNotifier {
  @override
  ConnectionState build() => ConnectionState.connected(
    config: const ConnectionConfig(host: 'daemon', port: 80),
    token: 'test',
  );
}

/// Expands the collapsed "Tresor managed plugins" block so its table renders.
Future<void> openManagedPlugins(WidgetTester tester) async {
  final header = find.textContaining('Tresor managed plugins');
  if (header.evaluate().isEmpty) return;
  await tester.ensureVisible(header);
  await tester.tap(header);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [400.0, 1000.0]) {
    testWidgets('package source installation and lifecycle at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var active = false;
      final deletedPackages = <String>{};
      final deleteBodies = <Map<String, dynamic>>[];
      final writes = <String>[];
      final api = ApiClient(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            writes.add(request.url.path);
            if (request.url.path.endsWith('/delete')) {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              deleteBodies.add(body);
              deletedPackages.add('${body['id']}@${body['version']}');
            } else if (request.url.path.endsWith('/enabled'))
              active = (jsonDecode(request.body) as Map)['enabled'] as bool;
            else
              active = true;
            return http.Response(
              request.url.path.contains('install')
                  ? '{"id":"pkg","version":"1"}'
                  : '{"ok":true}',
              request.url.path.contains('install') ? 201 : 200,
            );
          }
          if (request.url.path == '/api/plugins') {
            return http.Response('[]', 200);
          }
          return http.Response(
            jsonEncode([
              if (!deletedPackages.contains('pkg@1'))
                {
                  'id': 'pkg',
                  'version': '1',
                  'description': 'Package',
                  'active': active,
                  'compatible': true,
                  'executable': true,
                },
              if (!deletedPackages.contains('bad@2'))
                {
                  'id': 'bad',
                  'version': '2',
                  'description': 'Cached',
                  'active': false,
                  'compatible': false,
                  'executable': false,
                  'diagnostic': 'API version incompatible',
                },
            ]),
            200,
          );
        }),
        baseUrl: 'http://daemon',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionNotifierProvider.overrideWith(_Connection.new),
            apiClientProvider.overrideWith((_) => api),
            pluginBundlePickerProvider.overrideWith(
              (_) =>
                  () async => '{"files":{"manifest.json":"{}"}}',
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [PluginPackageSection(), PluginInstallSection()],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('API version incompatible'), findsOneWidget);
      final switches = find.byType(Switch);
      expect(
        tester.widget<Switch>(switches.first).onChanged,
        isNull,
      ); // bad sorts first
      final deleteButton = width < 720
          ? find.widgetWithText(TextButton, 'Delete').first
          : find.ancestor(
              of: find.byTooltip('Delete bad@2'),
              matching: find.byType(IconButton),
            );
      expect(
        width < 720
            ? tester.widget<TextButton>(deleteButton).onPressed
            : tester.widget<IconButton>(deleteButton).onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Install a plugin'));
      await tester.pumpAndSettle();
      expect(find.text('Bundle JSON'), findsNothing);
      expect(find.text('Install pasted bundle'), findsNothing);
      await tester.ensureVisible(find.text('Choose file'));
      await tester.tap(find.text('Choose file'));
      await tester.pumpAndSettle();
      expect(find.textContaining('immediately enables'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      await tester.tap(find.text('Choose file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Install and enable'));
      await tester.pumpAndSettle();
      expect(writes, ['/api/plugin-packages/install']);
      await tester.ensureVisible(find.text('Choose file'));
      await tester.tap(find.text('Choose file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Install and enable'));
      await tester.pumpAndSettle();
      expect(writes.length, 2);
      await tester.ensureVisible(find.text('From URL'));
      await tester.tap(find.text('From URL'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.textContaining('Integrity and publisher'), findsNothing);
      await tester.enterText(find.byType(TextField), 'http://invalid');
      await tester.ensureVisible(find.text('Install plugin'));
      await tester.tap(find.text('Install plugin'));
      await tester.pumpAndSettle();
      expect(writes.length, 2);
      expect(find.textContaining('valid HTTPS'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        'https://example.com/bundle?secret=private',
      );
      await tester.tap(find.text('Install plugin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Install and enable'));
      await tester.pumpAndSettle();
      expect(writes.last, '/api/plugin-packages/install-remote');
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data?.contains('secret=private') ?? false),
        ),
        findsNothing,
      );
      final enabled = find.byType(Switch).last;
      await tester.ensureVisible(enabled);
      await tester.tap(enabled);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Rule references are not deleted'),
        findsOneWidget,
      );
      await tester.tap(find.text('Disable'));
      await tester.pumpAndSettle();
      expect(active, false);
      await tester.ensureVisible(find.byTooltip('Delete bad@2'));
      await tester.tap(find.byTooltip('Delete bad@2'));
      await tester.pumpAndSettle();
      expect(find.text('Delete bad@2?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleteBodies, isEmpty);
      expect(find.byTooltip('Delete bad@2'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete bad@2'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(deleteBodies, [
        <String, dynamic>{'id': 'bad', 'version': '2'},
      ]);
      expect(find.byTooltip('Delete bad@2'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Delete pkg@1'));
      await tester.tap(find.byTooltip('Delete pkg@1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleteBodies, [
        <String, dynamic>{'id': 'bad', 'version': '2'},
      ]);
      await tester.tap(find.byTooltip('Delete pkg@1'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(deleteBodies, [
        <String, dynamic>{'id': 'bad', 'version': '2'},
        <String, dynamic>{'id': 'pkg', 'version': '1'},
      ]);
      expect(find.text('pkg@1'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('empty inventory is not a failed management request', (
    tester,
  ) async {
    final api = ApiClient(
      client: MockClient((_) async => http.Response('[]', 200)),
      baseUrl: 'http://daemon',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionNotifierProvider.overrideWith(_Connection.new),
          apiClientProvider.overrideWith((_) => api),
        ],
        child: const MaterialApp(home: Scaffold(body: PluginPackageSection())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No plugin installed'), findsOneWidget);
    expect(find.text('Retry loading plugins'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
  });

  testWidgets(
    'management unavailable shows retry without installation controls',
    (tester) async {
      final api = ApiClient(
        client: MockClient((_) async => http.Response('{}', 503)),
        baseUrl: 'http://daemon',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionNotifierProvider.overrideWith(_Connection.new),
            apiClientProvider.overrideWith((_) => api),
          ],
          child: const MaterialApp(
            home: Scaffold(body: PluginPackageSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry loading plugins'), findsOneWidget);
      expect(find.text('Install a plugin'), findsNothing);
      expect(find.textContaining('unavailable'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [400.0, 1000.0]) {
    testWidgets('provider-managed packages are listed read-only at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final writes = <String>[];
      final api = ApiClient(
        client: MockClient((request) async {
          if (request.method != 'GET') {
            writes.add(request.url.path);
            return http.Response('{"ok":true}', 200);
          }
          if (request.url.path == '/api/plugins') {
            return http.Response('[]', 200);
          }
          return http.Response(
            jsonEncode([
              {
                'id': 'mine',
                'version': '1',
                'description': 'User package',
                'active': true,
                'compatible': true,
                'executable': true,
              },
              {
                'id': 'wire',
                'version': '2',
                'description': 'Provider package',
                'active': true,
                'compatible': true,
                'executable': true,
                'managed_by': ['openai'],
              },
            ]),
            200,
          );
        }),
        baseUrl: 'http://daemon',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionNotifierProvider.overrideWith(_Connection.new),
            apiClientProvider.overrideWith((_) => api),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: PluginPackageSection()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The managed packages get their own collapsible block, rendered with the
      // very same table as the user's plugins.
      expect(find.text('mine@1'), findsOneWidget);
      expect(find.textContaining('Tresor managed plugins'), findsOneWidget);
      await openManagedPlugins(tester);
      expect(find.text('wire@2'), findsOneWidget);
      expect(find.text('via openai'), findsOneWidget);
      // Only the user's package is actionable. The managed row's delete button
      // is disabled and explains why instead of offering a destructive tooltip
      // the daemon would happily honour.
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches.where((s) => s.onChanged != null), hasLength(1));
      // Exactly one delete control is enabled, whichever layout renders it.
      final deletes = <Widget>[
        ...tester.widgetList<TextButton>(
          find.widgetWithText(TextButton, 'Delete'),
        ),
        ...tester.widgetList<IconButton>(
          find.byWidgetPredicate(
            (w) => w is IconButton && (w.tooltip ?? '').startsWith('Delete '),
          ),
        ),
      ];
      final enabled = deletes.where((w) {
        if (w is TextButton) return w.onPressed != null;
        return (w as IconButton).onPressed != null;
      });
      expect(enabled, hasLength(1));
      // The managed row never offers a working delete.
      expect(find.byTooltip('Delete wire@2'), findsNothing);
      // Reading the section must not have written anything.
      expect(writes, isEmpty);
    });
  }

  testWidgets('a fully managed inventory shows no user plugin rows', (
    tester,
  ) async {
    final api = ApiClient(
      client: MockClient((request) async {
        if (request.url.path == '/api/plugins') {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'wire',
              'version': '2',
              'description': 'Provider package',
              'active': true,
              'compatible': true,
              'executable': true,
              'managed_by': ['openai'],
            },
          ]),
          200,
        );
      }),
      baseUrl: 'http://daemon',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionNotifierProvider.overrideWith(_Connection.new),
          apiClientProvider.overrideWith((_) => api),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PluginPackageSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // "No plugin installed" would be wrong: one package exists, it just isn't
    // the user's to manage. The empty user table says so and points at the block.
    expect(find.text('No plugin installed'), findsNothing);
    expect(find.textContaining('No user-installed plugins'), findsOneWidget);
    await openManagedPlugins(tester);
    expect(find.text('wire@2'), findsOneWidget);
    // Present but non-actionable.
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
  });

  testWidgets('every owning provider is named when several manage a package', (
    tester,
  ) async {
    final api = ApiClient(
      client: MockClient((request) async {
        if (request.url.path == '/api/plugins') {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'wire',
              'version': '2',
              'description': 'Provider package',
              'active': true,
              'compatible': true,
              'executable': true,
              'managed_by': ['openai', 'openai-2'],
            },
          ]),
          200,
        );
      }),
      baseUrl: 'http://daemon',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionNotifierProvider.overrideWith(_Connection.new),
          apiClientProvider.overrideWith((_) => api),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PluginPackageSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Uninstalling one of the two owners leaves the package in place, so the
    // note must not imply a single owner.
    await openManagedPlugins(tester);
    expect(find.text('via openai, openai-2'), findsOneWidget);
  });

  testWidgets('a managed package cannot be deleted at phone width either', (
    tester,
  ) async {
    // The narrow layout renders its own delete button; it once forgot the
    // managed guard, and the daemon deletes a provider's package on request.
    final api = ApiClient(
      client: MockClient((request) async {
        if (request.url.path == '/api/plugins') {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'wire',
              'version': '2',
              'description': 'Provider package',
              'active': true,
              'compatible': true,
              'executable': true,
              'managed_by': ['openai'],
            },
          ]),
          200,
        );
      }),
      baseUrl: 'http://localhost:1234',
    );

    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          connectionNotifierProvider.overrideWith(_Connection.new),
        ],
        child: const MaterialApp(home: Scaffold(body: PluginPackageSection())),
      ),
    );
    await tester.pumpAndSettle();
    await openManagedPlugins(tester);

    final delete = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Delete'),
    );
    expect(delete.onPressed, isNull);
    expect(
      find.byTooltip(
        'Installed by a provider. Removing the provider removes the plugin.',
      ),
      findsOneWidget,
    );
  });
}

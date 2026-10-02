import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/screens/downstreams/downstream_detail.dart';
import 'package:tresor_one/screens/downstreams/downstream_list.dart';

class _Downstreams extends Downstreams {
  final Downstream downstream;
  _Downstreams(this.downstream);
  final saves = <String>[];
  bool failSave = false;

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    if (failSave) throw Exception('toggle rejected');
    state = AsyncData([downstream.copyWith(isEnabled: enabled)]);
  }

  @override
  Future<void> saveApiKey(String id, String key) async {
    if (failSave) throw Exception('save rejected');
    saves.add(key);
  }

  @override
  AsyncValue<List<Downstream>> build() => AsyncData([downstream]);
}

class _Connected extends connection.ConnectionNotifier {
  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
    daemonVersion: DaemonVersion(version: 'v0.11.0'),
  );
}

void main() {
  for (final fails in [false, true]) {
    testWidgets('availability switch reflects confirmed state failure=$fails', (
      tester,
    ) async {
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Unknown provider',
          baseUrl: 'https://example.test',
          createdAt: DateTime(2026),
        ),
      );
      notifier.failSave = fails;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        fails,
      );
      if (fails) expect(find.textContaining('Toggle failed:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('phone detail model actions wrap without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ds = Downstream(
      id: 'ds',
      name: 'Unknown provider',
      baseUrl: 'https://example.test',
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => _Downstreams(ds)),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Add Model'));
    await tester.tap(find.text('Add Model'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final enabled in [false, true]) {
    testWidgets(
      'provider list reports enabled state and remains selectable: $enabled',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final ds = Downstream(
          id: 'ds',
          name: 'Unknown provider',
          baseUrl: 'https://example.test',
          isEnabled: enabled,
          createdAt: DateTime(2026),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => _Downstreams(ds)),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(home: DownstreamScreen()),
          ),
        );
        await tester.pump();
        expect(find.text(enabled ? 'ON' : 'OFF'), findsOneWidget);
        expect(find.text(enabled ? 'OFF' : 'ON'), findsNothing);
        expect(
          find.byTooltip(
            enabled
                ? 'Provider enabled'
                : 'Provider disabled — select to manage',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is Text && w.data == 'Unknown provider',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DownstreamDetail), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final confirm in [false, true]) {
    for (final fails in [false, true]) {
      testWidgets('clear key requires confirmation $confirm failure $fails', (
        tester,
      ) async {
        final notifier = _Downstreams(
          Downstream(
            id: 'ds',
            name: 'Unknown provider',
            baseUrl: 'https://example.test',
            auth: DownstreamAuth.apiKey('***'),
            createdAt: DateTime(2026),
          ),
        );
        notifier.failSave = fails;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is IconButton && w.tooltip == 'Clear saved key',
          ),
        );
        await tester.pumpAndSettle();
        expect(notifier.saves, isEmpty);
        await tester.tap(find.text(confirm ? 'Clear key' : 'Cancel'));
        await tester.pumpAndSettle();
        expect(notifier.saves, confirm && !fails ? [''] : isEmpty);
        if (confirm && !fails)
          expect(find.text('API key cleared'), findsOneWidget);
        if (confirm && fails)
          expect(find.textContaining('Clear failed:'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final oauth in [false, true]) {
    testWidgets('detail separates OAuth from static keys: $oauth', (
      tester,
    ) async {
      final ds = Downstream(
        id: 'ds',
        name: 'Unknown provider',
        baseUrl: 'https://example.test',
        auth: oauth
            ? DownstreamAuth.fromJson({
                'type': 'oauth',
                'client_secret': 'do-not-render',
              })
            : DownstreamAuth.apiKey('***'),
        createdAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [downstreamsProvider.overrideWith(() => _Downstreams(ds))],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.text('OAuth authentication configured'),
        oauth ? findsOneWidget : findsNothing,
      );
      expect(find.text('API KEY'), oauth ? findsNothing : findsOneWidget);
      expect(find.text('do-not-render'), findsNothing);
      if (oauth)
        expect(
          find.byWidgetPredicate(
            (w) => w is IconButton && w.tooltip == 'Clear saved key',
          ),
          findsNothing,
        );
      if (!oauth) {
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Clear saved key',
                ),
              )
              .onPressed,
          isNull,
        );
        expect(
          find.text(
            'Key editing unavailable: disconnected or daemon credential API unverified.',
          ),
          findsOneWidget,
        );
        final keyField = tester.widget<TextField>(
          find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        );
        expect(keyField.readOnly, isTrue);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

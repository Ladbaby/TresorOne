import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/alias_group_ensure.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/widgets/fetch_models_dialog.dart';

Downstream _downstream({
  String id = 'ds-1',
  String name = 'Test',
  List<String> outputModelIds = const [],
}) => Downstream(
  id: id,
  name: name,
  baseUrl: 'https://x',
  apiFormats: const ['openai'],
  outputModelIds: outputModelIds,
  createdAt: DateTime(2026, 1, 1),
);

/// Helper that mounts the dialog inside a [ProviderScope] and pre-seeds
/// the downstreams list with [seed]. Avoids needing a real daemon
/// connection during widget tests.
Widget _host({required Widget child, required Downstream seed}) {
  return ProviderScope(
    overrides: [
      connection.connectionNotifierProvider.overrideWith(_Connected.new),
      downstreamsProvider.overrideWith(() => _StubDownstreamsNotifier([seed])),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

/// Seeded catalogue for the nudge tests. Unlike [_StubDownstreamsNotifier]
/// this takes its rows through `build()`, because Riverpod 3 constructs a
/// notifier inside the override closure and a constructor that assigns
/// `state` runs before the element exists.
class _SeededDownstreams extends Downstreams {
  _SeededDownstreams(this.seed);

  final List<Downstream> seed;

  @override
  AsyncValue<List<Downstream>> build() => AsyncData(seed);

  @override
  Future<void> addModelId(String id, String modelId) async {
    state = AsyncData([
      for (final d in state.valueOrNull ?? const <Downstream>[])
        if (d.id == id)
          d.copyWith(outputModelIds: [...d.outputModelIds, modelId])
        else
          d,
    ]);
  }

  @override
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async => const EnsureAliasGroupResult(status: 'covered');
}

/// Serves a fixed group list so the nudge can be exercised without a daemon.
class _FakeAliases extends Aliases {
  final List<AliasGroup> groups;

  _FakeAliases(this.groups);

  @override
  AsyncValue<List<AliasGroup>> build() => AsyncData(groups);

  @override
  Future<List<AliasGroup>?> refreshSilently() async => groups;
}

void main() {
  testWidgets('disconnected opening stays read-only after reconnect', (
    tester,
  ) async {
    final session = _Connected(connected: false);
    final notifier = _RetryDownstreams(failFirst: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(() => session),
          downstreamsProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: _downstream(outputModelIds: ['existing']),
              modelIds: const ['existing', 'new'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final add = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton && widget.tooltip == 'Add to this provider',
    );
    expect(add, findsOneWidget);
    expect(tester.widget<IconButton>(add).onPressed, isNull);
    expect(
      find.textContaining('Connection changed or unavailable.'),
      findsOneWidget,
    );
    expect(find.text('Added'), findsOneWidget);
    expect(notifier.calls, isEmpty);
    session.replace(session.current.copyWith(isConnected: true));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(add).onPressed, isNull);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(notifier.calls, isEmpty);
    expect(find.text('2 found · 1 already on this downstream'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('same-session metadata updates retain pending add eligibility', (
    tester,
  ) async {
    final session = _Connected();
    final notifier = _RetryDownstreams(failFirst: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(() => session),
          downstreamsProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: _downstream(),
              modelIds: const ['model'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final original = session.current;
    session.replace(
      original.copyWith(
        daemonVersion: const DaemonVersion(version: 'v0.11.0'),
        isResuming: true,
        isReconnecting: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Connection changed or unavailable.'),
      findsNothing,
    );
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(notifier.calls, ['ds-1/model']);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    session.replace(original);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    notifier.retry.complete();
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('1 found · 1 added this session'), findsOneWidget);
    expect(
      find.textContaining('Connection changed or unavailable.'),
      findsNothing,
    );
    expect(notifier.calls, ['ds-1/model']);
    expect(tester.takeException(), isNull);
  });

  for (final change in ['disconnect', 'token', 'config', 'round-trip']) {
    for (final fails in [false, true]) {
      testWidgets('open picker invalidates $change pending add fails=$fails', (
        tester,
      ) async {
        final session = _Connected();
        final notifier = _RetryDownstreams(failFirst: false);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              connection.connectionNotifierProvider.overrideWith(() => session),
              downstreamsProvider.overrideWith(() => notifier),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: FetchModelsDialog(
                  downstream: _downstream(),
                  modelIds: const ['pending', 'untouched'],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final retained = tester
            .widget<IconButton>(
              find
                  .byWidgetPredicate(
                    (widget) =>
                        widget is IconButton &&
                        widget.tooltip == 'Add to this provider',
                  )
                  .last,
            )
            .onPressed!;
        await tester.tap(find.byIcon(Icons.add).first);
        await tester.pump();
        expect(notifier.calls, ['ds-1/pending']);
        final original = session.current;
        switch (change) {
          case 'token':
            session.replace(original.copyWith(token: 'replacement'));
          case 'config':
            session.replace(
              original.copyWith(
                config: ConnectionConfig(host: 'localhost', port: 11510),
              ),
            );
          default:
            session.replace(original.copyWith(isConnected: false));
            if (change == 'round-trip') session.replace(original);
        }
        await tester.pump();
        expect(
          find.textContaining('Connection changed or unavailable.'),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        for (final button in tester.widgetList<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton &&
                widget.tooltip == 'Add to this provider',
          ),
        )) {
          expect(button.onPressed, isNull);
        }
        retained();
        await tester.pump();
        expect(notifier.calls, ['ds-1/pending']);
        if (fails) {
          notifier.retry.completeError(Exception('old daemon rejection'));
        } else {
          notifier.retry.complete();
        }
        await tester.pumpAndSettle();
        expect(find.text('Added'), findsNothing);
        expect(find.byIcon(Icons.error_outline), findsNothing);
        expect(notifier.calls, ['ds-1/pending']);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'picker counts retain initial configured models after seed mutation',
    (tester) async {
      final seed = ['existing', 'existing'];
      final notifier = _RetryDownstreams(failFirst: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
            downstreamsProvider.overrideWith(() => notifier),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: FetchModelsDialog(
                downstream: _downstream(outputModelIds: seed),
                modelIds: const ['existing', 'new'],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('2 found · 1 already on this downstream'),
        findsOneWidget,
      );
      expect(find.text('Added'), findsOneWidget);
      expect(notifier.calls, isEmpty);
      seed
        ..clear()
        ..add('new');
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      expect(
        find.text('2 found · 1 already on this downstream'),
        findsOneWidget,
      );
      expect(find.text('Added'), findsOneWidget);
      expect(notifier.calls, ['ds-1/new']);
      notifier.retry.complete();
      await tester.pumpAndSettle();
      expect(find.text('2 found · 1 added this session'), findsOneWidget);
      expect(find.text('Added'), findsNWidgets(2));
      expect(notifier.calls, ['ds-1/new']);
      expect(seed, ['new']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picker snapshots unique IDs in discovery order', (tester) async {
    final ids = ['existing', 'new', 'existing', 'new'];
    final notifier = _RetryDownstreams(failFirst: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          downstreamsProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: _downstream(outputModelIds: ['existing']),
              modelIds: ids,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('existing'), findsOneWidget);
    expect(find.text('new'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('existing')).dy,
      lessThan(tester.getTopLeft(find.text('new')).dy),
    );
    expect(find.text('2 found · 1 already on this downstream'), findsOneWidget);
    expect(notifier.calls, isEmpty);
    ids
      ..clear()
      ..add('injected');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(notifier.calls, ['ds-1/new']);
    expect(find.text('new'), findsOneWidget);
    expect(find.text('injected'), findsNothing);
    notifier.retry.complete();
    await tester.pumpAndSettle();
    expect(find.text('2 found · 1 added this session'), findsOneWidget);
    expect(find.text('Added'), findsNWidgets(2));
    expect(notifier.calls, ['ds-1/new']);
    expect(tester.takeException(), isNull);
  });

  for (final fails in [false, true]) {
    testWidgets('closing picker ignores late add completion (fails=$fails)', (
      tester,
    ) async {
      final notifier = _RetryDownstreams(failFirst: false);
      final session = _Connected();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(() => session),
            downstreamsProvider.overrideWith(() => notifier),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => FetchModelsDialog(
                      downstream: _downstream(),
                      modelIds: const ['model'],
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      expect(notifier.calls, ['ds-1/model']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      // The outgoing route still animates a spinner until disposed.
      await tester.pump();
      session.replace(session.current.copyWith(token: 'during-exit'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(FetchModelsDialog), findsNothing);
      session.replace(session.current.copyWith(isConnected: false));
      await tester.pump();
      if (fails) {
        notifier.retry.completeError(Exception('late rejection'));
      } else {
        notifier.retry.complete();
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Open'), findsOneWidget);
      expect(notifier.calls, ['ds-1/model']);
      expect(find.text('Added'), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });
  }

  testWidgets('failed add shows server error and clears it on retry', (
    tester,
  ) async {
    final notifier = _RetryDownstreams();
    final downstream = _downstream();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          downstreamsProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: downstream,
              modelIds: const ['model'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(notifier.calls, isEmpty);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(notifier.calls, ['ds-1/model']);
    expect(find.text('Added'), findsNothing);
    expect(
      find.byTooltip(
        'Add failed: Exception: permission denied\nTap + to retry.',
      ),
      findsOneWidget,
    );
    expect(downstream.outputModelIds, isEmpty);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(notifier.calls, ['ds-1/model', 'ds-1/model']);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    notifier.retry.complete();
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('1 added'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders an empty state when no IDs are returned', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(),
        child: FetchModelsDialog(downstream: _downstream(), modelIds: const []),
      ),
    );

    expect(find.text('Fetch Models from Provider'), findsOneWidget);
    expect(find.text('No models returned by the provider.'), findsOneWidget);
  });

  testWidgets('renders one row per discovered model ID', (tester) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(),
        child: FetchModelsDialog(
          downstream: _downstream(),
          modelIds: const ['qwen3:latest', 'gemma4:e4b', 'llama3:8b'],
        ),
      ),
    );

    expect(find.text('qwen3:latest'), findsOneWidget);
    expect(find.text('gemma4:e4b'), findsOneWidget);
    expect(find.text('llama3:8b'), findsOneWidget);
    // Each row gets a "+" icon button.
    expect(find.byIcon(Icons.add), findsNWidgets(3));
  });

  testWidgets('pre-marks IDs that are already on the downstream as "Added"', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(outputModelIds: ['gemma4:e4b']),
        child: FetchModelsDialog(
          downstream: _downstream(outputModelIds: ['gemma4:e4b']),
          modelIds: const ['gemma4:e4b', 'llama3:8b'],
        ),
      ),
    );

    // Only the new row has an add button.
    expect(find.byIcon(Icons.add), findsOneWidget);
    // The already-present row shows the "Added" pill.
    expect(find.text('Added'), findsOneWidget);
  });

  testWidgets('header shows count and "added this session" badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(outputModelIds: ['gemma4:e4b']),
        child: FetchModelsDialog(
          downstream: _downstream(outputModelIds: ['gemma4:e4b']),
          modelIds: const ['gemma4:e4b', 'llama3:8b'],
        ),
      ),
    );

    expect(
      find.text('2 found \u00b7 1 already on this downstream'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('tapping × closes the dialog', (tester) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(),
        child: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showDialog<void>(
              context: ctx,
              builder: (_) => FetchModelsDialog(
                downstream: _downstream(),
                modelIds: const ['x'],
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Fetch Models from Provider'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Fetch Models from Provider'), findsNothing);
  });

  testWidgets('a shared model offers an alias group inside the popup', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          downstreamsProvider.overrideWith(
            () => _SeededDownstreams([
              _downstream(id: 'ds-1', name: 'Mine'),
              _downstream(
                id: 'ds-2',
                name: 'OpenAI',
                outputModelIds: const ['shared'],
              ),
            ]),
          ),
          aliasesProvider.overrideWith(() => _FakeAliases(const [])),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: _downstream(id: 'ds-1', name: 'Mine'),
              modelIds: const ['shared'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add to this provider'));
    await tester.pumpAndSettle();

    // The row is Added before the prompt, so declining a nudge can never
    // un-set an add that already landed on the daemon.
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('Create alias group?'), findsOneWidget);
    expect(
      find.textContaining('"shared" is also provided by "OpenAI"'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Fetch Models from Provider'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
  });

  testWidgets('a unique model adds silently, with no prompt', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          downstreamsProvider.overrideWith(
            () => _SeededDownstreams([_downstream(id: 'ds-1', name: 'Mine')]),
          ),
          aliasesProvider.overrideWith(() => _FakeAliases(const [])),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FetchModelsDialog(
              downstream: _downstream(id: 'ds-1', name: 'Mine'),
              modelIds: const ['only-here'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add to this provider'));
    await tester.pumpAndSettle();

    expect(find.text('Added'), findsOneWidget);
    expect(find.text('Create alias group?'), findsNothing);
    expect(find.text('Add to alias group?'), findsNothing);
  });
}

/// Minimal stub of [Downstreams] that lets us satisfy the provider
/// without standing up a real daemon. The dialog calls
/// [Downstreams.addModelId] when the user taps `+ Add`; we record the
/// call so future tests can assert against it.
class _Connected extends connection.ConnectionNotifier {
  _Connected({this.connected = true});
  final bool connected;

  @override
  connection.ConnectionState build() => connection.ConnectionState(
    config: const ConnectionConfig(host: 'localhost', port: 11510),
    isConnected: connected,
    token: 'initial',
  );

  connection.ConnectionState get current => state;
  void replace(connection.ConnectionState next) => state = next;
}

class _RetryDownstreams extends Downstreams {
  _RetryDownstreams({this.failFirst = true});

  final bool failFirst;
  final calls = <String>[];
  final retry = Completer<void>();

  @override
  AsyncValue<List<Downstream>> build() => const AsyncData([]);

  @override
  Future<void> addModelId(String id, String modelId) async {
    calls.add('$id/$modelId');
    if (failFirst && calls.length == 1) throw Exception('permission denied');
    await retry.future;
  }

  /// Seam: rows now offer an alias-group nudge after a successful add.
  /// Reporting `covered` keeps these fakes deterministic and silent.
  @override
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async => const EnsureAliasGroupResult(status: 'covered');
}

class _StubDownstreamsNotifier extends Downstreams {
  _StubDownstreamsNotifier(List<Downstream> seed) {
    state = AsyncValue.data(seed);
  }

  @override
  AsyncValue<List<Downstream>> build() {
    return const AsyncValue.data(<Downstream>[]);
  }

  @override
  Future<void> addModelId(String id, String modelId) async {
    final list = state.valueOrNull ?? const <Downstream>[];
    final next = [
      for (final d in list)
        if (d.id == id)
          d.copyWith(outputModelIds: [...d.outputModelIds, modelId])
        else
          d,
    ];
    state = AsyncValue.data(next);
  }

  /// Seam: rows now offer an alias-group nudge after a successful add.
  /// Reporting `covered` keeps these fakes deterministic and silent.
  @override
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async => const EnsureAliasGroupResult(status: 'covered');
}

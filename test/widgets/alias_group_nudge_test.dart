import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/alias_group_ensure.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/widgets/alias_group_nudge.dart';

class _Connected extends connection.ConnectionNotifier {
  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
  );
}

Downstream _provider(
  String id,
  String name, {
  List<String> models = const [],
  bool enabled = true,
}) => Downstream(
  id: id,
  name: name,
  baseUrl: 'https://$id.test',
  outputModelIds: models,
  isEnabled: enabled,
  createdAt: DateTime(2026),
);

Alias _option(String id, String downstreamId, {bool isRegex = false}) => Alias(
  id: id,
  inputModelId: 'gpt-x',
  downstreamId: downstreamId,
  outputModelId: 'gpt-x',
  isActive: false,
  isRegex: isRegex,
  groupOrder: 0,
  createdAt: DateTime(2026),
);

class _FakeDownstreams extends Downstreams {
  final List<Downstream> seed;
  final EnsureAliasGroupResult result;
  final Object? failure;
  final calls = <String>[];

  _FakeDownstreams(
    this.seed, {
    this.result = const EnsureAliasGroupResult(
      status: EnsureAliasGroupResult.statusCreated,
    ),
    this.failure,
  });

  @override
  AsyncValue<List<Downstream>> build() => AsyncData(seed);

  @override
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async {
    calls.add('$id/$modelId');
    if (failure != null) throw failure!;
    return result;
  }
}

class _FakeAliases extends Aliases {
  final List<AliasGroup> groups;
  final bool failFetch;
  int silentRefreshes = 0;

  _FakeAliases(this.groups, {this.failFetch = false});

  @override
  AsyncValue<List<AliasGroup>> build() => AsyncData(groups);

  @override
  Future<List<AliasGroup>?> refreshSilently() async {
    silentRefreshes++;
    return failFetch ? null : groups;
  }
}

/// Hosts the nudge behind a button so the flow runs from a real tap, the
/// same way `DownstreamDetail` and `FetchModelsDialog` invoke it.
class _Host extends ConsumerWidget {
  final String downstreamId;
  final String modelId;

  const _Host({required this.downstreamId, required this.modelId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            await maybeOfferModelAliasGroup(
              context: context,
              ref: ref,
              downstreamId: downstreamId,
              modelId: modelId,
            );
          },
          child: const Text('go'),
        ),
      ),
    );
  }
}

/// Mirrors `FetchModelsDialog`: opens the modal and runs the nudge while it
/// is still on screen.
class _DialogHost extends ConsumerWidget {
  final String downstreamId;
  final String modelId;

  const _DialogHost({required this.downstreamId, required this.modelId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () {
            showDialog<void>(
              context: context,
              builder: (ctx) => Consumer(
                builder: (inner, innerRef, _) => AlertDialog(
                  title: const Text('Fetch Models from Provider'),
                  actions: [
                    TextButton(
                      onPressed: () => maybeOfferModelAliasGroup(
                        context: inner,
                        ref: innerRef,
                        downstreamId: downstreamId,
                        modelId: modelId,
                      ),
                      child: const Text('Add'),
                    ),
                  ],
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    );
  }
}

void main() {
  late _FakeDownstreams downstreams;
  late _FakeAliases aliases;

  Future<void> pumpHost(
    WidgetTester tester, {
    required _FakeDownstreams ds,
    required _FakeAliases groups,
    bool insideDialogHost = false,
    String modelId = 'gpt-x',
  }) async {
    downstreams = ds;
    aliases = groups;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          downstreamsProvider.overrideWith(() => downstreams),
          aliasesProvider.overrideWith(() => aliases),
        ],
        child: MaterialApp(
          home: insideDialogHost
              ? _DialogHost(downstreamId: 'ds-1', modelId: modelId)
              : _Host(downstreamId: 'ds-1', modelId: modelId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('create variant names the other providers and posts', (
    tester,
  ) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ]),
      groups: _FakeAliases(const []),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('Create alias group?'), findsOneWidget);
    expect(
      find.textContaining('"gpt-x" is also provided by "OpenAI"'),
      findsOneWidget,
    );

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(downstreams.calls, ['ds-1/gpt-x']);
    expect(find.text('Created alias group gpt-x'), findsOneWidget);
  });

  testWidgets('create variant labels a disabled claimant', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'Archive', models: ['gpt-x'], enabled: false),
      ]),
      groups: _FakeAliases(const []),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.textContaining('"Archive" (disabled)'), findsOneWidget);
  });

  testWidgets('extend variant offers to add the missing provider', (
    tester,
  ) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams(
        [
          _provider('ds-1', 'Mine', models: ['gpt-x']),
          _provider('ds-2', 'OpenAI', models: ['gpt-x']),
        ],
        result: const EnsureAliasGroupResult(
          status: EnsureAliasGroupResult.statusExtended,
          addedDownstreamIds: ['ds-2'],
        ),
      ),
      groups: _FakeAliases([
        AliasGroup(
          inputModelId: 'gpt-x',
          activeId: 'a1',
          options: [_option('a1', 'ds-1')],
        ),
      ]),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('Add to alias group?'), findsOneWidget);
    expect(find.textContaining('does not include it yet'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(downstreams.calls, ['ds-1/gpt-x']);
    expect(find.text('Added to alias group gpt-x'), findsOneWidget);
  });

  testWidgets('declining posts nothing and says nothing', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ]),
      groups: _FakeAliases(const []),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(downstreams.calls, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a regex group is left alone', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ]),
      groups: _FakeAliases([
        AliasGroup(
          inputModelId: 'gpt-x',
          options: [_option('a1', 'ds-1', isRegex: true)],
        ),
      ]),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('Create alias group?'), findsNothing);
    expect(find.text('Add to alias group?'), findsNothing);
    expect(downstreams.calls, isEmpty);
  });

  testWidgets('a unique model never even fetches alias groups', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
      ]),
      groups: _FakeAliases(const []),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('Create alias group?'), findsNothing);
    expect(aliases.silentRefreshes, 0);
    expect(downstreams.calls, isEmpty);
  });

  testWidgets('an unreadable alias list fails closed', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ]),
      groups: _FakeAliases(const [], failFetch: true),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('Create alias group?'), findsNothing);
    expect(downstreams.calls, isEmpty);
  });

  testWidgets('a rejected write is reported as a snackbar', (tester) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ], failure: Exception('daemon said no')),
      groups: _FakeAliases(const []),
    );

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Alias group not updated:'), findsOneWidget);
  });

  testWidgets('the confirm stacks over an open Fetch Models popup', (
    tester,
  ) async {
    await pumpHost(
      tester,
      ds: _FakeDownstreams([
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ]),
      groups: _FakeAliases(const []),
      insideDialogHost: true,
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Fetch Models from Provider'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // Both modals coexist; the confirm is the one the user just answered.
    expect(find.text('Fetch Models from Provider'), findsOneWidget);
    expect(find.text('Create alias group?'), findsOneWidget);

    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(downstreams.calls, ['ds-1/gpt-x']);
    expect(find.text('Fetch Models from Provider'), findsOneWidget);
    expect(find.text('Created alias group gpt-x'), findsOneWidget);
  });

  test('the planner picks the extend variant when the group is incomplete', () {
    final plan = planModelAliasGroupNudge(
      downstreams: [
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
        _provider('ds-3', 'Archive', models: ['gpt-x'], enabled: false),
      ],
      groups: [
        AliasGroup(inputModelId: 'gpt-x', options: [_option('a1', 'ds-1')]),
      ],
      downstreamId: 'ds-1',
      modelId: 'gpt-x',
    );

    expect(plan, isNotNull);
    expect(plan!.isExtend, isTrue);
    expect(plan.named.map((d) => d.id), ['ds-2', 'ds-3']);
  });

  test('the planner stays silent when the group already covers everyone', () {
    final plan = planModelAliasGroupNudge(
      downstreams: [
        _provider('ds-1', 'Mine', models: ['gpt-x']),
        _provider('ds-2', 'OpenAI', models: ['gpt-x']),
      ],
      groups: [
        AliasGroup(
          inputModelId: 'gpt-x',
          options: [_option('a1', 'ds-1'), _option('a2', 'ds-2')],
        ),
      ],
      downstreamId: 'ds-1',
      modelId: 'gpt-x',
    );

    expect(plan, isNull);
  });
}

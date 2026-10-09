import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/providers/plugin_provider.dart';
import 'package:tresor_one/providers/rule_provider.dart';
import 'package:tresor_one/screens/rules/rule_list.dart';
import 'package:tresor_one/screens/rules/rule_form.dart';
import 'package:tresor_one/widgets/model_icon.dart';

class _Targets extends Downstreams {
  void replaceState(AsyncValue<List<Downstream>> next) => state = next;
  void replace(List<Downstream> targets) => state = AsyncData(targets);

  @override
  AsyncValue<List<Downstream>> build() => AsyncData([
    Downstream(
      id: 'off',
      name: 'Provider',
      baseUrl: 'https://test',
      isEnabled: false,
      createdAt: DateTime(2026),
    ),
  ]);
}

class _Plugins extends Plugins {
  @override
  Future<void> refresh() async {}

  @override
  AsyncValue<List<Plugin>> build() => const AsyncData([]);
}

class _SavedRules extends Rules {
  final writes = <Rule>[];

  @override
  Future<void> refresh() async {}

  @override
  AsyncValue<List<Rule>> build() => const AsyncData([]);

  @override
  Future<void> update(Rule rule) async {
    writes.add(rule);
    state = AsyncData([rule]);
  }
}

void main() {
  for (final width in [500.0, 1000.0]) {
    testWidgets('rule list marks disabled targets at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final targets = _Targets();
      final rules = _SavedRules();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => targets),
            pluginsProvider.overrideWith(_Plugins.new),
            rulesProvider.overrideWith(() => rules),
          ],
          child: const MaterialApp(home: RuleListScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final rule = Rule(
        id: 'rule',
        name: 'Existing',
        patternPath: '*',
        matchDownstreams: const ['off'],
        pipelineConfig: '[]',
        isEnabled: true,
        createdAt: DateTime(2026),
      );
      await rules.update(rule);
      await tester.pumpAndSettle();
      expect(find.text('Provider (disabled)'), findsOneWidget);
      targets.replace([
        Downstream(
          id: 'off',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Provider (disabled)'), findsNothing);
      expect(find.text('Provider'), findsOneWidget);
      expect(rule.matchDownstreams, ['off']);
    });
  }

  testWidgets(
    'rule target drafts survive catalog loading and failure recovery',
    (tester) async {
      final targets = _Targets();
      final existing = Rule(
        id: 'rule',
        name: 'Existing rule',
        patternPath: '*',
        matchDownstreams: const ['off', 'missing'],
        pipelineConfig: '[]',
        isEnabled: true,
        createdAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => targets),
            pluginsProvider.overrideWith(_Plugins.new),
          ],
          child: MaterialApp(home: RuleFormScreen(existing: existing)),
        ),
      );
      await tester.pumpAndSettle();
      final off = find.byKey(const ValueKey('off-true'));
      await tester.ensureVisible(off);
      await tester.tap(off);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('off-false')), findsOneWidget);

      targets.replaceState(const AsyncLoading());
      // Do not settle while the indeterminate progress indicator is visible.
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      targets.replaceState(
        AsyncError(StateError('catalog failed'), StackTrace.empty),
      );
      await tester.pumpAndSettle();
      expect(find.text('Error loading data'), findsOneWidget);
      expect(find.textContaining('catalog failed'), findsOneWidget);
      expect(find.text('Save'), findsNothing);

      targets.replace([
        Downstream(
          id: 'off',
          name: 'Renamed',
          baseUrl: 'https://test',
          isEnabled: false,
          createdAt: DateTime(2026),
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('off-false')), findsOneWidget);
      expect(find.text('Renamed (disabled)'), findsOneWidget);
      final missing = find.byKey(const ValueKey('missing-true'));
      expect(missing, findsOneWidget);
      expect(tester.widget<FilterChip>(missing).selected, isTrue);
      expect(find.text('Unavailable downstream'), findsOneWidget);
      expect(existing.matchDownstreams, ['off', 'missing']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final removeMissing in [false, true]) {
    testWidgets(
      'saving existing rule ${removeMissing ? 'removes explicitly deselected' : 'preserves unavailable'} targets',
      (tester) async {
        final targets = _Targets();
        final rules = _SavedRules();
        final existing = Rule(
          id: 'rule',
          name: 'Existing rule',
          patternPath: '*',
          matchDownstreams: const ['off', 'missing'],
          pipelineConfig: '[]',
          isEnabled: false,
          createdAt: DateTime(2026),
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) =>
                  const Scaffold(body: Text('Rules home')),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (context, state) =>
                      RuleFormScreen(existing: existing),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => targets),
              pluginsProvider.overrideWith(_Plugins.new),
              rulesProvider.overrideWith(() => rules),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        router.push('/edit');
        await tester.pumpAndSettle();
        expect(find.text('Provider (disabled)'), findsOneWidget);
        expect(find.byKey(const ValueKey('missing-true')), findsOneWidget);

        // Catalog changes cannot silently rewrite the rule's target IDs.
        targets.replace([]);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('off-true')), findsOneWidget);
        if (removeMissing) {
          final missing = find.byKey(const ValueKey('missing-true'));
          await tester.ensureVisible(missing);
          await tester.tap(missing);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('Save'));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(rules.writes, hasLength(1));
        final saved = rules.writes.single;
        expect(saved.id, existing.id);
        expect(saved.name, existing.name);
        expect(saved.createdAt, existing.createdAt);
        expect(saved.isEnabled, isFalse);
        expect(
          saved.toJson()['match_downstreams'],
          removeMissing ? ['off'] : ['off', 'missing'],
        );
        expect(existing.matchDownstreams, ['off', 'missing']);
        expect(find.text('Rules home'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('existing rule retains unavailable IDs across target refreshes', (
    tester,
  ) async {
    final targets = _Targets();
    final existing = Rule(
      id: 'rule',
      name: 'Existing rule',
      patternPath: '*',
      matchDownstreams: const ['off', 'missing'],
      pipelineConfig: '[]',
      isEnabled: true,
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => targets),
          pluginsProvider.overrideWith(_Plugins.new),
        ],
        child: MaterialApp(home: RuleFormScreen(existing: existing)),
      ),
    );
    await tester.pumpAndSettle();

    void expectSelected(String id, String label) {
      final chip = find.byKey(ValueKey('$id-true'));
      expect(chip, findsOneWidget);
      expect(tester.widget<FilterChip>(chip).selected, isTrue);
      expect(
        find.descendant(of: chip, matching: find.text(label)),
        findsOneWidget,
      );
    }

    expectSelected('off', 'Provider (disabled)');
    expectSelected('missing', 'Unavailable downstream');

    // A refreshed catalog must not prune selections from an existing rule.
    targets.replace([]);
    await tester.pumpAndSettle();
    expectSelected('off', 'Unavailable downstream');
    expectSelected('missing', 'Unavailable downstream');

    targets.replace([
      Downstream(
        id: 'off',
        name: 'Renamed provider',
        baseUrl: 'https://test',
        createdAt: DateTime(2026),
      ),
    ]);
    await tester.pumpAndSettle();
    expectSelected('off', 'Renamed provider');
    expectSelected('missing', 'Unavailable downstream');

    // Only an explicit user action removes an unavailable reference.
    final missing = find.byKey(const ValueKey('missing-true'));
    await tester.ensureVisible(missing);
    await tester.tap(missing);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('missing-true')), findsNothing);
    expect(find.text('Unavailable downstream'), findsNothing);
    expectSelected('off', 'Renamed provider');
    expect(existing.matchDownstreams, ['off', 'missing']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rule editor retains disabled providers in labeled options', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(_Targets.new),
          pluginsProvider.overrideWith(_Plugins.new),
        ],
        child: const MaterialApp(home: RuleFormScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Provider (disabled)'), findsWidgets);
    expect(find.text('off: Provider (disabled)'), findsNothing);
    final chip = find.byKey(const ValueKey('off-false'));
    expect(tester.widget<FilterChip>(chip).avatar, isA<ModelIcon>());
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('off-true')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('off-true')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('off-false')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

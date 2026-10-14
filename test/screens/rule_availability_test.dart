import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:tresor_one/providers/alias_provider.dart';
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
  void replace(List<Plugin> plugins) => state = AsyncData(plugins);
  @override
  Future<void> refresh() async {}

  @override
  AsyncValue<List<Plugin>> build() => const AsyncData([]);
}

class _SavedRules extends Rules {
  final writes = <Rule>[];
  final pipelineWrites = <bool>[];

  @override
  Future<void> create(Rule rule) async {
    writes.add(rule);
  }

  @override
  Future<void> refresh() async {}

  @override
  AsyncValue<List<Rule>> build() => const AsyncData([]);

  @override
  Future<void> update(Rule rule, {bool includePipeline = true}) async {
    writes.add(rule);
    pipelineWrites.add(includePipeline);
    state = AsyncData([rule]);
  }
}

class _AliasSuggestions extends Aliases {
  @override
  AsyncValue<List<AliasGroup>> build() => AsyncData([
    for (final entry in ['on', 'off', 'missing', 'inactive'])
      AliasGroup(
        inputModelId: 'alias-$entry',
        activeId: entry == 'on' ? 'option-on' : null,
        announcedNames: ['announced-$entry'],
        options: [
          Alias(
            id: 'option-$entry',
            inputModelId: 'alias-$entry',
            downstreamId: entry,
            outputModelId: 'model',
            isActive: entry == 'off' || entry == 'missing',
            isRegex: true,
            groupOrder: 0,
            createdAt: DateTime(2026),
          ),
        ],
      ),
  ]);
}

void main() {
  for (final width in [400.0, 1000.0]) {
    for (final mode in ['missing', 'ignored', 'legacy', 'migrate', 'empty']) {
      testWidgets('pipeline $mode at width $width', (tester) async {
        tester.view.physicalSize = Size(width, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final plugins = _Plugins();
        final rules = _SavedRules();
        final existing = mode == 'empty'
            ? null
            : Rule(
                id: 'r',
                name: 'Existing',
                patternPath: '*',
                pipelineConfig: mode == 'ignored'
                    ? '[{"plugin_id":"converter"},{"plugin_id":"package"},{"plugin_id":"openai2anthropic"},{"plugin_id":"package"}]'
                    : mode == 'legacy' || mode == 'migrate'
                    ? '[{"plugin_id":"package","config":{"key":1}}]'
                    : '[{"plugin_id":"missing"}]',
                ignoredPipelineSteps: mode == 'ignored'
                    ? const [0, 2]
                    : const [],
                isEnabled: true,
                createdAt: DateTime(2026),
              );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('Home')),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (_, _) => RuleFormScreen(existing: existing),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(_Targets.new),
              pluginsProvider.overrideWith(() => plugins),
              rulesProvider.overrideWith(() => rules),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        router.push('/edit');
        await tester.pumpAndSettle();
        if (mode != 'empty') {
          plugins.replace(const [
            Plugin(id: 'package', description: 'Package'),
            Plugin(id: 'openai2anthropic', description: 'Native converter'),
          ]);
        }
        await tester.pumpAndSettle();
        expect(find.text('Leave empty to match all downstreams'), findsNothing);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                widget.message ==
                    'Limit this rule to specific providers. Leave empty to match any downstream.',
          ),
          findsOneWidget,
        );
        if (mode == 'ignored') {
          // Catalog disappearance models disabling/deleting a selected package
          // while the editor is open; IDs must remain until explicit action.
          plugins.replace([]);
          await tester.pumpAndSettle();
          expect(find.text('package (unavailable)'), findsNWidgets(2));
          plugins.replace(const [
            Plugin(id: 'package', description: 'Package'),
          ]);
          await tester.pumpAndSettle();
        }
        if (mode == 'empty') {
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Add Step'),
                )
                .onPressed,
            isNull,
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Name'),
            'New rule',
          );
        }
        if (mode == 'missing') {
          expect(find.text('missing (unavailable)'), findsOneWidget);
          plugins.replace([]);
          await tester.pumpAndSettle();
          expect(find.text('missing (unavailable)'), findsOneWidget);
        }
        if (mode == 'migrate') {
          await tester.ensureVisible(
            find.widgetWithText(FilledButton, 'Add Step'),
          );
          await tester.tap(find.widgetWithText(FilledButton, 'Add Step'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Save'));
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();
          expect(rules.writes, isEmpty);
          expect(
            find.textContaining('Select an available plugin'),
            findsOneWidget,
          );
          final dropdown = find.byType(DropdownButtonFormField<String>).last;
          await tester.ensureVisible(dropdown);
          await tester.tap(dropdown);
          await tester.pumpAndSettle();
          expect(find.text('openai2anthropic'), findsNothing);
          await tester.tap(find.text('package').last);
          await tester.pumpAndSettle();
        }
        if (mode == 'ignored') {
          expect(find.textContaining('Saving removes them'), findsOneWidget);
        }
        if (mode == 'legacy') {
          expect(
            find.textContaining('preserved for metadata-only edits'),
            findsOneWidget,
          );
          expect(find.text('Pipeline Configuration'), findsOneWidget);
          final metadataSave = find.text('Save');
          await tester.ensureVisible(metadataSave);
          await tester.tap(metadataSave);
          await tester.pumpAndSettle();
          expect(rules.writes, hasLength(1));
          expect(rules.pipelineWrites, [false]);
          expect(rules.writes.single.pipelineConfig, existing!.pipelineConfig);
          expect(find.text('Replace legacy pipeline?'), findsNothing);
          // Metadata-only update is the complete legacy case.
          expect(tester.takeException(), isNull);
          return;
        }
        await tester.ensureVisible(
          find.text(mode == 'empty' ? 'Create' : 'Save'),
        );
        await tester.tap(find.text(mode == 'empty' ? 'Create' : 'Save'));
        await tester.pumpAndSettle();
        if (mode == 'migrate') {
          expect(find.text('Replace legacy pipeline?'), findsOneWidget);
          expect(rules.writes, isEmpty);
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Cancel'),
            ),
          );
          await tester.pumpAndSettle();
          expect(rules.writes, isEmpty);
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Replace pipeline'));
          await tester.pumpAndSettle();
        }
        expect(rules.writes, hasLength(1));
        if (mode == 'migrate') {
          expect(
            rules.writes.single.pipelineConfig,
            '[{"plugin_id":"package"},{"plugin_id":"package"}]',
          );
          expect(rules.pipelineWrites, [true]);
        } else if (mode == 'ignored') {
          expect(
            rules.writes.single.pipelineConfig,
            '[{"plugin_id":"package"},{"plugin_id":"package"}]',
          );
          expect(jsonDecode(rules.writes.single.pipelineConfig), [
            {'plugin_id': 'package'},
            {'plugin_id': 'package'},
          ]);
          expect(rules.pipelineWrites, [true]);
        } else if (mode != 'empty') {
          expect(rules.pipelineWrites, [false]);
        } else {
          expect(rules.writes.single.pipelineConfig, '[]');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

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
      expect(find.byKey(const ValueKey('off-true')), findsNothing);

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
      expect(find.byKey(const ValueKey('off-true')), findsNothing);
      expect(find.text('Renamed (disabled)'), findsNothing);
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
        expect(find.text('Provider (disabled)'), findsNothing);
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

    expect(find.byKey(const ValueKey('off-true')), findsNothing);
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

  for (final editing in [false, true]) {
    testWidgets('rule ${editing ? 'edit' : 'add'} hides disabled choices', (
      tester,
    ) async {
      final targets = _Targets();
      final rules = _SavedRules();
      const storedModels = [
        'disabled-only',
        'shared',
        'alias-off',
        'announced-off',
        'alias-missing',
        'alias-inactive',
        'custom-model',
      ];
      final existing = editing
          ? Rule(
              id: 'rule',
              name: 'Existing rule',
              patternPath: '*',
              patternModels: storedModels,
              matchDownstreams: const ['off'],
              pipelineConfig: '[]',
              isEnabled: true,
              createdAt: DateTime(2026),
            )
          : null;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('Home')),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => RuleFormScreen(existing: existing),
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
            aliasesProvider.overrideWith(_AliasSuggestions.new),
            pluginsProvider.overrideWith(_Plugins.new),
            rulesProvider.overrideWith(() => rules),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      router.push('/edit');
      await tester.pumpAndSettle();
      targets.replace([
        Downstream(
          id: 'off',
          name: 'Disabled provider',
          baseUrl: 'https://test',
          isEnabled: false,
          outputModelIds: const ['disabled-only', 'shared'],
          createdAt: DateTime(2026),
        ),
        Downstream(
          id: 'on',
          name: 'Enabled provider',
          baseUrl: 'https://test',
          outputModelIds: const ['enabled-only', 'shared'],
          createdAt: DateTime(2026),
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Disabled provider (disabled)'), findsNothing);
      expect(find.byKey(ValueKey('off-$editing')), findsNothing);
      for (final id in [
        'disabled-only',
        'alias-off',
        'announced-off',
        'alias-missing',
        'announced-missing',
        'alias-inactive',
        'announced-inactive',
      ]) {
        expect(find.text(id), findsNothing);
      }
      for (final id in ['enabled-only', 'shared', 'alias-on', 'announced-on']) {
        expect(find.text(id), findsOneWidget);
      }
      expect(
        find.text('custom-model'),
        editing ? findsOneWidget : findsNothing,
      );
      final chip = find.byKey(const ValueKey('on-false'));
      expect(tester.widget<FilterChip>(chip).avatar, isA<ModelIcon>());
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      if (!editing) {
        await tester.ensureVisible(find.widgetWithText(TextFormField, 'Name'));
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Name'),
          'New rule',
        );
        final model = find.byKey(const ValueKey('pattern-shared-false'));
        await tester.ensureVisible(model);
        await tester.tap(model);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text(editing ? 'Save' : 'Create'));
      await tester.tap(find.text(editing ? 'Save' : 'Create'));
      await tester.pumpAndSettle();
      expect(rules.writes, hasLength(1));
      expect(
        rules.writes.single.matchDownstreams,
        editing ? ['off', 'on'] : ['on'],
      );
      expect(
        rules.writes.single.patternModels,
        editing ? storedModels : ['shared'],
      );
      expect(tester.takeException(), isNull);
    });
  }
}

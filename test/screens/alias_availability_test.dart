import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/screens/aliases/alias_form.dart';
import 'package:tresor_one/screens/aliases/alias_list_view.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/providers/alias_provider.dart';

class _Downstreams extends Downstreams {
  final List<Downstream> rows;
  _Downstreams(this.rows);
  @override
  AsyncValue<List<Downstream>> build() => AsyncData(rows);
  @override
  Future<void> refresh() async {}
  void replaceState(AsyncValue<List<Downstream>> next) => state = next;
  void disableAll() =>
      state = AsyncData(rows.map((d) => d.copyWith(isEnabled: false)).toList());
}

class _Aliases extends Aliases {
  int activations = 0;
  AliasRouteMode? savedMode;
  List<String>? savedOrder;
  bool reject = false;
  final created = <Alias>[];
  @override
  Future<Alias?> create(Alias alias) async {
    created.add(alias);
    return alias.copyWith(id: 'new-${created.length}');
  }

  @override
  Future<void> updateGroup(
    String inputModelId, {
    AliasRouteMode? routeMode,
    List<String>? optionOrder,
  }) async {
    if (reject) throw Exception('Save rejected');
    savedMode = routeMode;
    savedOrder = optionOrder;
  }

  @override
  AsyncValue<List<AliasGroup>> build() => const AsyncData([]);
  @override
  Future<void> activate(String id) async {
    activations++;
  }
}

void main() {
  for (final mode in [AliasRouteMode.loadBalance, AliasRouteMode.fallback]) {
    testWidgets(
      '${mode.label} supports priority but not activation at phone width',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final aliases = _Aliases();
        final options = [
          for (final id in ['a', 'b'])
            Alias(
              id: id,
              inputModelId: 'input',
              downstreamId: 'ds',
              outputModelId: id,
              isActive: false,
              groupOrder: 0,
              createdAt: DateTime(2026),
            ),
        ];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aliasesProvider.overrideWith(() => aliases),
              downstreamsProvider.overrideWith(
                () => _Downstreams([
                  Downstream(
                    id: 'ds',
                    name: 'Provider',
                    baseUrl: 'https://test',
                    createdAt: DateTime(2026),
                  ),
                ]),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: AliasListView(
                  groups: [
                    AliasGroup(
                      inputModelId: 'input',
                      routeMode: mode,
                      options: options,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Priority 1'), findsOneWidget);
        await tester.tap(find.text('a'));
        expect(aliases.activations, 0);
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Move up a',
                ),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Move down b',
                ),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.byTooltip('Move down a'));
        await tester.pumpAndSettle();
        expect(aliases.savedOrder, ['b', 'a']);
        await tester.tap(find.widgetWithText(OutlinedButton, mode.label));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Default').last);
        await tester.pumpAndSettle();
        expect(aliases.savedMode, AliasRouteMode.defaultMode);
        aliases.reject = true;
        await tester.tap(find.byTooltip('Move down a'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Save rejected'), findsOneWidget);
        expect(find.text('a'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('configured active alias styling follows verified availability', (
    tester,
  ) async {
    final targets = _Downstreams([
      Downstream(
        id: 'ds',
        name: 'Provider',
        baseUrl: 'https://test',
        createdAt: DateTime(2026),
      ),
    ]);
    final aliases = _Aliases();
    final option = Alias(
      id: 'a',
      inputModelId: 'input',
      downstreamId: 'ds',
      outputModelId: 'test-model',
      isActive: true,
      groupOrder: 0,
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => targets),
          aliasesProvider.overrideWith(() => aliases),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AliasListView(
              groups: [
                AliasGroup(inputModelId: 'input', options: [option]),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Desktop routing lives alongside the group title, not in a body row.
    expect(
      (tester.getCenter(find.text('Routing')).dy -
              tester.getCenter(find.text('input')).dy)
          .abs(),
      lessThan(24),
    );
    final card = find
        .ancestor(of: find.text('test-model'), matching: find.byType(InkWell))
        .first;
    BoxDecoration decoration() =>
        (tester.widget<InkWell>(card).child! as Container).decoration!
            as BoxDecoration;
    final confirmedColor = decoration().color;
    expect((decoration().border! as Border).top.width, 1.5);
    expect(find.text('Configured active • target unavailable'), findsNothing);
    await tester.tap(find.text('test-model'));
    await tester.pump();
    expect(aliases.activations, 0);

    for (final unavailable in <AsyncValue<List<Downstream>>>[
      const AsyncLoading(),
      AsyncError(StateError('catalog failed'), StackTrace.empty),
    ]) {
      targets.replaceState(unavailable);
      await tester.pumpAndSettle();
      expect(
        find.text('Configured active • target unavailable'),
        findsOneWidget,
      );
      expect(find.text('test-model'), findsOneWidget);
      expect(tester.widget<InkWell>(card).onTap, isNull);
      expect((decoration().border! as Border).top.width, 1);
      expect(decoration().color, isNot(confirmedColor));
      await tester.tap(find.text('test-model'));
      await tester.pump();
      expect(aliases.activations, 0);
      expect(option.isActive, isTrue);
    }

    targets.replaceState(AsyncData(targets.rows));
    await tester.pumpAndSettle();
    expect(find.text('Configured active • target unavailable'), findsNothing);
    expect(find.text('Configured active • target unavailable'), findsNothing);
    expect((decoration().border! as Border).top.width, 1.5);
    expect(decoration().color, confirmedColor);
    await tester.tap(find.text('test-model'));
    await tester.pump();
    expect(aliases.activations, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('alias hot switch rechecks loading and failed target catalogs', (
    tester,
  ) async {
    final targets = _Downstreams([
      Downstream(
        id: 'ds',
        name: 'Provider',
        baseUrl: 'https://test',
        createdAt: DateTime(2026),
      ),
    ]);
    final aliases = _Aliases();
    final option = Alias(
      id: 'a',
      inputModelId: 'input',
      downstreamId: 'ds',
      outputModelId: 'test-model',
      isActive: false,
      groupOrder: 0,
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => targets),
          aliasesProvider.overrideWith(() => aliases),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AliasListView(
              groups: [
                AliasGroup(inputModelId: 'input', options: [option]),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Desktop routing lives alongside the group title, not in a body row.
    expect(
      (tester.getCenter(find.text('Routing')).dy -
              tester.getCenter(find.text('input')).dy)
          .abs(),
      lessThan(24),
    );
    final card = find
        .ancestor(of: find.text('test-model'), matching: find.byType(InkWell))
        .first;
    final retainedTap = tester.widget<InkWell>(card).onTap!;
    expect(find.text('Target unavailable'), findsNothing);
    await tester.tap(find.text('test-model'));
    await tester.pump();
    expect(aliases.activations, 1);

    for (final unavailable in <AsyncValue<List<Downstream>>>[
      const AsyncLoading(),
      AsyncError(StateError('catalog failed'), StackTrace.empty),
      const AsyncData([]),
    ]) {
      targets.replaceState(unavailable);
      // A callback captured before rebuilding still must reject stale data.
      retainedTap();
      expect(aliases.activations, 1);
      await tester.pumpAndSettle();
      expect(find.text('test-model'), findsOneWidget);
      expect(find.text('Target unavailable'), findsOneWidget);
      expect(tester.widget<InkWell>(card).onTap, isNull);
      await tester.tap(find.text('test-model'));
      await tester.pump();
      expect(aliases.activations, 1);
    }

    targets.replaceState(AsyncData(targets.rows));
    await tester.pumpAndSettle();
    expect(find.text('Target unavailable'), findsNothing);
    expect(tester.widget<InkWell>(card).onTap, isNotNull);
    await tester.tap(find.text('test-model'));
    await tester.pump();
    expect(aliases.activations, 2);
    expect(tester.takeException(), isNull);
  });

  for (final input in <String?>[null, 'existing-model']) {
    testWidgets('alias input help explains v0.11 precedence: $input', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(
              () => _Downstreams([
                Downstream(
                  id: 'ds',
                  name: 'Provider',
                  baseUrl: 'https://test',
                  createdAt: DateTime(2026),
                ),
              ]),
            ),
            aliasesProvider.overrideWith(_Aliases.new),
          ],
          child: MaterialApp(
            home: AliasFormScreen(prefilledInputModelId: input),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final help = find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip && widget.message!.contains('Resolution '),
      );
      expect(help, findsOneWidget);
      final message = tester.widget<Tooltip>(help).message!;
      expect(
        message,
        contains(
          'active non-regex exact alias first, then a directly registered '
          'provider model, then a regex alias or its announced name',
        ),
      );
      expect(message, contains('even when its group is ordered earlier'));
      expect(message, contains('Disabled providers are unavailable'));
      expect(message, contains('the daemon owns routing resolution'));
      tester.state<TooltipState>(help).ensureTooltipVisible();
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final active in [false, true]) {
    testWidgets(
      'collapsed alias group preserves availability on expansion: $active',
      (tester) async {
        final targets = _Downstreams([
          Downstream(
            id: 'ds',
            name: 'Provider',
            baseUrl: 'https://test',
            createdAt: DateTime(2026),
          ),
        ]);
        final option = Alias(
          id: 'a',
          inputModelId: 'input',
          downstreamId: 'ds',
          outputModelId: 'test-model',
          isActive: active,
          groupOrder: 0,
          createdAt: DateTime(2026),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => targets),
              aliasesProvider.overrideWith(_Aliases.new),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: AliasListView(
                  groups: [
                    AliasGroup(inputModelId: 'input', options: [option]),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('input'), findsOneWidget);
        await tester.tap(find.text('input'));
        await tester.pumpAndSettle();
        expect(find.text('test-model'), findsNothing);
        targets.disableAll();
        await tester.pumpAndSettle();
        // Availability is shown on expanded option cards, not duplicated
        // in the intentionally compact group header.
        expect(find.text('input'), findsOneWidget);
        expect(
          find.text('Configured active • target unavailable'),
          findsNothing,
        );
        await tester.tap(find.text('input'));
        await tester.pumpAndSettle();
        expect(find.text('test-model'), findsOneWidget);
        expect(
          find.text(
            active
                ? 'Configured active • target unavailable'
                : 'Target unavailable',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final active in [false, true]) {
    testWidgets(
      'disabled alias option remains visible and cannot hot switch: $active',
      (tester) async {
        final aliases = _Aliases();
        final option = Alias(
          id: 'a',
          inputModelId: 'input',
          downstreamId: 'off',
          outputModelId: 'test-model',
          isActive: active,
          groupOrder: 0,
          createdAt: DateTime(2026),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              aliasesProvider.overrideWith(() => aliases),
              downstreamsProvider.overrideWith(
                () => _Downstreams([
                  Downstream(
                    id: 'off',
                    name: 'Provider',
                    baseUrl: 'https://test',
                    isEnabled: false,
                    createdAt: DateTime(2026),
                  ),
                ]),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: AliasListView(
                  groups: [
                    AliasGroup(inputModelId: 'input', options: [option]),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            active
                ? 'Configured active • target unavailable'
                : 'Target unavailable',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('test-model'));
        await tester.pump();
        expect(aliases.activations, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'alias picker labels disabled targets and rejects newly disabled selection',
    (tester) async {
      final notifier = _Downstreams([
        Downstream(
          id: 'on',
          name: 'Available provider',
          baseUrl: 'https://on.test',
          createdAt: DateTime(2026),
        ),
        Downstream(
          id: 'off',
          name: 'Offline provider',
          baseUrl: 'https://off.test',
          isEnabled: false,
          createdAt: DateTime(2026),
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [downstreamsProvider.overrideWith(() => notifier)],
          child: const MaterialApp(home: AliasFormScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final picker = find.byType(DropdownButtonFormField<String>);
      final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(
        dropdown.items!.singleWhere((i) => i.value == 'off').enabled,
        isFalse,
      );
      expect(
        (dropdown.items!.singleWhere((i) => i.value == 'off').child as Text)
            .data,
        'Offline provider (disabled)',
      );
      dropdown.onChanged!('on');
      await tester.pumpAndSettle();
      expect(tester.state<FormFieldState<String>>(picker).validate(), isTrue);
      notifier.disableAll();
      await tester.pumpAndSettle();
      expect(tester.state<FormFieldState<String>>(picker).validate(), isFalse);
      await tester.pump();
      expect(
        find.text('Selected provider is unavailable or disabled'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('new group can be created as a regex pattern', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final aliases = _Aliases();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(
            () => _Downstreams([
              Downstream(
                id: 'ds',
                name: 'Provider',
                baseUrl: 'https://test',
                outputModelIds: const ['m1'],
                createdAt: DateTime(2026),
              ),
            ]),
          ),
          aliasesProvider.overrideWith(() => aliases),
        ],
        child: const MaterialApp(home: AliasFormScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Input Model ID'),
      'claude-opus.*',
    );
    await tester.tap(find.text('Regex Pattern'));
    await tester.pumpAndSettle();
    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    dropdown.onChanged!('ds');
    await tester.pumpAndSettle();
    await tester.tap(find.text('m1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(aliases.created.single.isRegex, isTrue);
    expect(aliases.created.single.inputModelId, 'claude-opus.*');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an invalid regex pattern is rejected before saving', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(
            () => _Downstreams([
              Downstream(
                id: 'ds',
                name: 'Provider',
                baseUrl: 'https://test',
                createdAt: DateTime(2026),
              ),
            ]),
          ),
          aliasesProvider.overrideWith(_Aliases.new),
        ],
        child: const MaterialApp(home: AliasFormScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regex Pattern'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Input Model ID'),
      'claude-(',
    );
    final field = find.widgetWithText(TextFormField, 'Input Model ID');
    expect(tester.state<FormFieldState<String>>(field).validate(), isFalse);
    await tester.pump();
    expect(find.text('Invalid regular expression'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add-to-group mode offers no regex toggle', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(
            () => _Downstreams([
              Downstream(
                id: 'ds',
                name: 'Provider',
                baseUrl: 'https://test',
                createdAt: DateTime(2026),
              ),
            ]),
          ),
          aliasesProvider.overrideWith(_Aliases.new),
        ],
        child: const MaterialApp(
          home: AliasFormScreen(prefilledInputModelId: 'existing'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The group's regex flag is owned by the daemon and inherited.
    expect(find.text('Regex Pattern'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

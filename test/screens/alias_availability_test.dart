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
  void disableAll() =>
      state = AsyncData(rows.map((d) => d.copyWith(isEnabled: false)).toList());
}

class _Aliases extends Aliases {
  int activations = 0;
  @override
  AsyncValue<List<AliasGroup>> build() => const AsyncData([]);
  @override
  Future<void> activate(String id) async {
    activations++;
  }
}

void main() {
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
        (widget) => widget is Tooltip && widget.message!.contains('v0.11.0'),
      );
      expect(help, findsOneWidget);
      final message = tester.widget<Tooltip>(help).message!;
      expect(
        message,
        contains(
          'active non-regex exact alias first, then a directly registered '
          'downstream model, then a regex alias or its announced name',
        ),
      );
      expect(message, contains('even when its group is ordered earlier'));
      expect(message, contains('Disabled downstreams are unavailable'));
      expect(message, contains('the daemon owns routing resolution'));
      tester.state<TooltipState>(help).ensureTooltipVisible();
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final active in [false, true]) {
    testWidgets(
      'collapsed alias header reflects current target availability: $active',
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
        expect(
          find.text(
            active ? 'Active target enabled' : 'No configured active option',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('input'));
        await tester.pumpAndSettle();
        expect(find.text('test-model'), findsNothing);
        targets.disableAll();
        await tester.pumpAndSettle();
        expect(
          find.text(
            active
                ? 'Configured active target unavailable'
                : 'No configured active option',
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
}

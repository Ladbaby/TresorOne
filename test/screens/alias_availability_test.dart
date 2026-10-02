import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/screens/aliases/alias_form.dart';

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

void main() {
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

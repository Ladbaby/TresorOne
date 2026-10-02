import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/providers/plugin_provider.dart';
import 'package:tresor_one/screens/rules/rule_form.dart';

class _Targets extends Downstreams {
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
  AsyncValue<List<Plugin>> build() => const AsyncData([]);
}

void main() {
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
    expect(find.text('off: Provider (disabled)'), findsWidgets);
    final chip = find.byKey(const ValueKey('off-false'));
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

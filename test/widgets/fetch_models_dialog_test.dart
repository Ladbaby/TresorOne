import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tresor_one/models/downstream.dart';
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
      downstreamsProvider.overrideWith(
        () => _StubDownstreamsNotifier([seed]),
      ),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  testWidgets('renders an empty state when no IDs are returned', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        seed: _downstream(),
        child: FetchModelsDialog(
          downstream: _downstream(),
          modelIds: const [],
        ),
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
    // Each row gets a "+ Add" button.
    expect(find.byIcon(Icons.add_circle_outline), findsNWidgets(3));
  });

  testWidgets(
    'pre-marks IDs that are already on the downstream as "Added"',
    (tester) async {
      await tester.pumpWidget(
        _host(
          seed: _downstream(outputModelIds: ['gemma4:e4b']),
          child: FetchModelsDialog(
            downstream: _downstream(outputModelIds: ['gemma4:e4b']),
            modelIds: const ['gemma4:e4b', 'llama3:8b'],
          ),
        ),
      );

      // The already-added row has no add button.
      expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
      // And shows the "Added" label.
      expect(find.text('Added'), findsOneWidget);
    },
  );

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
}

/// Minimal stub of [Downstreams] that lets us satisfy the provider
/// without standing up a real daemon. The dialog calls
/// [Downstreams.addModelId] when the user taps `+ Add`; we record the
/// call so future tests can assert against it.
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
          d.copyWith(
            outputModelIds: [...d.outputModelIds, modelId],
          )
        else
          d,
    ];
    state = AsyncValue.data(next);
  }
}
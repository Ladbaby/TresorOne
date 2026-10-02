import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/screens/downstreams/downstream_detail.dart';

class _Downstreams extends Downstreams {
  final Downstream downstream;
  _Downstreams(this.downstream);

  @override
  AsyncValue<List<Downstream>> build() => AsyncData([downstream]);
}

void main() {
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
      if (!oauth) {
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

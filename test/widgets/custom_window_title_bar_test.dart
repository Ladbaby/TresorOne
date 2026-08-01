import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tresor_one/widgets/custom_window_title_bar.dart';

void main() {
  testWidgets('CustomWindowTitleBar renders without throwing', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(children: const [CustomWindowTitleBar()]),
          ),
        ),
      ),
    );
    expect(find.byType(CustomWindowTitleBar), findsOneWidget);
  });
}

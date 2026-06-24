import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/screens/about/about_screen.dart';

void main() {
  group('AboutScreen', () {
    testWidgets('renders all sections without layout exceptions', (
      tester,
    ) async {
      // Force a finite surface size so the test harness gives the screen a
      // bounded viewport. Without this, the default test viewport is 800x600
      // with no surfaceSize, and the layout chain produces the same
      // RenderFlex exceptions the user sees at runtime.
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      // If these section headers render, the layout chain is healthy.
      expect(find.text('TresorOne'), findsOneWidget);
      expect(find.textContaining('Version'), findsOneWidget);
      expect(find.text('Connection'), findsOneWidget);
      expect(find.text('Build Information'), findsOneWidget);
      expect(find.text('Links'), findsOneWidget);
    });

    testWidgets('license line uses MIT (not Apache 2.0)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      expect(
        find.text('Built with Flutter. TresorOne is licensed under MIT.'),
        findsOneWidget,
      );
      expect(find.textContaining('Apache'), findsNothing);
    });

    testWidgets('shows fallback version 0.4.5 when no APP_VERSION define', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      expect(find.text('Version 0.4.5'), findsOneWidget);
    });
  });
}

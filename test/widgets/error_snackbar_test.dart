import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/error_snackbar.dart';

void main() {
  group('ErrorSnackbar', () {
    testWidgets('shows error icon and message', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(
                    tester.element(find.byType(Center)),
                  ).showSnackBar(
                    ErrorSnackbar(message: 'Failed to delete: server error'),
                  );
                },
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();

      expect(find.text('Failed to delete: server error'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      // No retry action when onRetry is not provided
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('uses custom background color', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(
                    tester.element(find.byType(Center)),
                  ).showSnackBar(
                    ErrorSnackbar(
                      message: 'Error',
                      backgroundColor: Colors.orange,
                    ),
                  );
                },
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, Colors.orange);
    });

    testWidgets('default background color is red', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(
                    tester.element(find.byType(Center)),
                  ).showSnackBar(ErrorSnackbar(message: 'Error'));
                },
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show'));
      await tester.pump();

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, Colors.red);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/api_format_labels.dart';

void main() {
  group('ApiFormatLabels', () {
    testWidgets('renders nothing for empty list', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ApiFormatLabels(formats: [])),
        ),
      );

      expect(find.byType(ApiFormatLabels), findsOneWidget);
      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('renders icon + label for each recognized format', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ApiFormatLabels(formats: ['openai', 'anthropic']),
          ),
        ),
      );

      expect(find.text('OpenAI'), findsOneWidget);
      expect(find.text('Anthropic'), findsOneWidget);
    });

    testWidgets('skips unknown format ids', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ApiFormatLabels(formats: ['openai', 'something-new']),
          ),
        ),
      );

      expect(find.text('OpenAI'), findsOneWidget);
      expect(find.text('something-new'), findsNothing);
    });
  });
}

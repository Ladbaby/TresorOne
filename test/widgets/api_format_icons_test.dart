import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/api_format_icons.dart';

void main() {
  group('ApiFormatIcons', () {
    testWidgets('renders nothing for an empty list', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ApiFormatIcons(formats: [])),
        ),
      );

      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('renders one icon per recognized format', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ApiFormatIcons(
              formats: ['anthropic', 'openai-responses', 'google'],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SvgPicture), findsNWidgets(3));
    });

    testWidgets('silently skips unknown format ids', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ApiFormatIcons(formats: ['anthropic', 'mystery-future']),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SvgPicture), findsOneWidget);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/inspect_markdown.dart';

void main() {
  Widget buildSubject(String markdown) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: InspectMarkdown(data: markdown)),
      ),
    );
  }

  testWidgets('paginates long markdown and bounds rendered page text', (
    tester,
  ) async {
    final source = List.generate(
      8,
      (i) => 'Paragraph $i ${'x' * 4000}\n\n',
    ).join();
    await tester.pumpWidget(buildSubject(source));

    expect(
      find.byKey(const ValueKey('inspect-markdown-page-indicator')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('inspect-markdown-copy-all')),
      findsOneWidget,
    );
    expect(find.textContaining('Paragraph 0'), findsOneWidget);
    expect(find.textContaining('Paragraph 7'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('inspect-markdown-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 0'), findsNothing);
    expect(find.textContaining('Paragraph 7'), findsNothing);
    expect(find.text('Page 2 of 3'), findsOneWidget);

    await tester.pumpWidget(buildSubject('small'));
    expect(
      find.byKey(const ValueKey('inspect-markdown-page-indicator')),
      findsNothing,
    );
  });

  testWidgets('keeps a fenced block together across page boundaries', (
    tester,
  ) async {
    final source =
        '${'paragraph\n\n' * 4000}```text\ncode\n```\n\n${'tail\n\n' * 1000}';
    await tester.pumpWidget(buildSubject(source));
    expect(
      find.byKey(const ValueKey('inspect-markdown-page-indicator')),
      findsOneWidget,
    );
  });

  testWidgets('renders GitHub-Flavored Markdown tables as a Table widget', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject('''
| Task | Command |
| --- | --- |
| Get dependencies | `flutter pub get` |
| Format | `dart format .` |
'''),
    );

    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Task'), findsOneWidget);
    expect(find.text('Command'), findsOneWidget);
    expect(find.text('Get dependencies'), findsOneWidget);
    expect(find.text('flutter pub get'), findsOneWidget);
  });

  testWidgets('renders inline code as a padded, rounded chip', (tester) async {
    await tester.pumpWidget(buildSubject('Run `flutter run -d windows` now.'));

    final chip = tester.widget<Container>(
      find.ancestor(
        of: find.text('flutter run -d windows'),
        matching: find.byType(Container),
      ),
    );
    expect(
      chip.padding,
      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    );
    expect((chip.decoration! as BoxDecoration).borderRadius, isNotNull);
  });

  testWidgets('renders fenced code at the full available width', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject('''
```text
short code
```
'''),
    );

    final block = tester.getRect(
      find.byKey(const ValueKey('inspect-fenced-code-block')),
    );
    final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
    expect(block.width, closeTo(viewport.width, 2));
  });

  testWidgets('renders fenced code with only the block background', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject('''
```bash
flutter run -d windows
```
'''),
    );

    final codeText = tester.widget<EditableText>(
      find.text('flutter run -d windows'),
    );
    expect(codeText.style.backgroundColor, isNull);

    expect(
      find.byKey(const ValueKey('inspect-fenced-code-block')),
      findsOneWidget,
    );
  });

  testWidgets('preserves source line breaks without changing table syntax', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject('First line\nSecond line'));

    expect(find.text('First line\nSecond line'), findsOneWidget);
  });
}

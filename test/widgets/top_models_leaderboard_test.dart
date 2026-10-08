import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/top_models_leaderboard.dart';

/// Rows used by most cases: a dominant model, a mid-tier model with a strong
/// cache hit rate, and a model with no cache data at all.
const rows = [
  TopModelRow(
    name: 'gpt-4o',
    iconId: 'gpt-4o',
    inputTokens: 800000,
    outputTokens: 200000,
    totalTokens: 1000000,
    requestCount: 120,
    cacheHitRate: 0.5,
  ),
  TopModelRow(
    name: 'claude-sonnet-4',
    iconId: 'claude-sonnet-4',
    inputTokens: 60000,
    outputTokens: 40000,
    totalTokens: 100000,
    requestCount: 30,
    cacheHitRate: 0.72,
  ),
  TopModelRow(
    name: 'mystery-model',
    iconId: 'mystery-model',
    inputTokens: 1000,
    outputTokens: 0,
    totalTokens: 1000,
    requestCount: 1,
  ),
];

Future<void> pump(
  WidgetTester tester,
  List<TopModelRow> data, {
  int grandTotal = 1101000,
  double width = 900,
  int maxRows = 10,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: TopModelsLeaderboard(
                rows: data,
                grandTotal: grandTotal,
                maxRows: maxRows,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders one row per model with rank, totals and cache rings', (
    tester,
  ) async {
    await pump(tester, rows);

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('gpt-4o'), findsOneWidget);
    expect(find.text('claude-sonnet-4'), findsOneWidget);
    expect(find.text('mystery-model'), findsOneWidget);

    // Total Tokens column.
    expect(find.text('1M'), findsOneWidget);
    expect(find.text('100K'), findsOneWidget);
    expect(find.text('1K'), findsOneWidget);

    // Distribution percentages are shares of the grand total, not of the max.
    expect(find.text('90.8%'), findsOneWidget);
    expect(find.text('9.1%'), findsOneWidget);
    expect(find.text('0.1%'), findsOneWidget);

    // Cache-hit rings print their value inside the ring.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);

    expect(find.text('Model'), findsOneWidget);
    expect(find.text('Total Tokens'), findsOneWidget);
    expect(find.text('Cache Hit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bars scale against the largest row, not the grand total', (
    tester,
  ) async {
    await pump(tester, rows);

    // One FractionallySizedBox per row once the grow-in animation settles:
    // the #1 model fills the track, the rest are proportional to it.
    final factors = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .map((w) => w.widthFactor)
        .toList();
    expect(factors, [1.0, 0.1, closeTo(0.001, 0.0001)]);
  });

  testWidgets('caps at maxRows and reports the remainder', (tester) async {
    final many = [
      for (var i = 0; i < 14; i++)
        TopModelRow(
          name: 'model-$i',
          inputTokens: 100 - i,
          outputTokens: 0,
          totalTokens: 100 - i,
        ),
    ];
    await pump(tester, many, grandTotal: 1309, maxRows: 10);

    expect(find.byType(Tooltip), findsNWidgets(10));
    expect(find.text('model-9'), findsOneWidget);
    expect(find.text('model-10'), findsNothing);
    expect(find.text('+4 more'), findsOneWidget);
  });

  testWidgets('empty range shows the empty message', (tester) async {
    await pump(tester, const []);
    expect(find.text('No model data in this range.'), findsOneWidget);
    expect(find.text('Cache Hit'), findsNothing);
  });

  testWidgets('all-zero totals render without layout errors', (tester) async {
    await pump(tester, const [
      TopModelRow(
        name: 'idle-model',
        inputTokens: 0,
        outputTokens: 0,
        totalTokens: 0,
      ),
    ], grandTotal: 0);
    expect(find.text('0'), findsWidgets);
    expect(find.text('0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the cache header caption appears only when the column has room',
    (tester) async {
      await pump(tester, rows, width: 900);
      expect(find.text('Cache Hit'), findsOneWidget);

      await pump(tester, rows, width: 480);
      expect(find.text('Cache'), findsOneWidget);
      expect(find.text('Cache Hit'), findsNothing);

      await pump(tester, rows, width: 360);
      expect(find.text('Cache'), findsNothing);
      expect(find.text('cache'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the total header shortens when the column is narrow', (
    tester,
  ) async {
    await pump(tester, rows, width: 900);
    expect(find.text('Total Tokens'), findsOneWidget);

    await pump(tester, rows, width: 480);
    expect(find.text('Total Tokens'), findsNothing);
    expect(find.text('Total'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the total sits directly above the distribution percentage', (
    tester,
  ) async {
    await pump(tester, rows);

    // The faded "800K in · 200K out" breakdown is gone from the row body.
    expect(find.textContaining(' in · '), findsNothing);

    final total = tester.getRect(find.text('1M'));
    final percent = tester.getRect(find.text('90.8%'));

    // Right-aligned in the same column, total stacked on top.
    expect(total.right, closeTo(percent.right, 0.5));
    expect(total.bottom, lessThanOrEqualTo(percent.top + 0.5));
  });

  testWidgets('the ring is the rightmost element of the row', (tester) async {
    await pump(tester, rows);

    final card = tester.getRect(find.byType(TopModelsLeaderboard));
    // The ring prints its value in the middle of the ring, so the ring's outer
    // edge is half its size beyond that label. Widest tier: 38 px rings.
    final ringLabel = tester.getRect(find.text('50%'));
    final ringRight = ringLabel.center.dx + 38 / 2;

    expect(ringRight, lessThanOrEqualTo(card.right));
    // Flush with the right edge: only the row's own padding remains.
    expect(card.right - ringRight, lessThanOrEqualTo(16 + 0.5));
    // Clearly to the right of the total/percent column.
    expect(
      ringLabel.center.dx,
      greaterThan(tester.getRect(find.text('90.8%')).right),
    );
  });

  testWidgets('the narrowest tier at maximum text scale stays overflow-free', (
    tester,
  ) async {
    // Settings clamp text scale to 1.4x; the test font draws every glyph as a
    // full-width box, which is wider than Roboto and so a stricter guard.
    await pump(tester, rows, width: 280, textScale: 1.4);

    expect(find.text('gpt-4o'), findsOneWidget);
    expect(find.text('1M'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tooltip carries the full breakdown', (tester) async {
    await pump(tester, rows);
    expect(
      find.byTooltip(
        'claude-sonnet-4\n'
        '60K in · 40K out · 100K total\n'
        '30 requests · cache hit 72%',
      ),
      findsOneWidget,
    );
    expect(
      find.byTooltip(
        'mystery-model\n'
        '1K in · 0 out · 1K total\n'
        '1 request · cache hit N/A',
      ),
      findsOneWidget,
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/model_icon.dart';
import 'package:tresor_one/widgets/stats_leaderboard.dart';

const rows = [
  LeaderboardRow(
    name: 'gpt-4o',
    iconId: 'gpt-4o',
    inputTokens: 800000,
    outputTokens: 200000,
    totalTokens: 1000000,
    requestCount: 120,
    cacheHitRate: 0.5,
    decodeTokensPerSecond: 42.5,
  ),
  LeaderboardRow(
    name: 'claude-sonnet-4',
    iconId: 'claude-sonnet-4',
    inputTokens: 60000,
    outputTokens: 40000,
    totalTokens: 100000,
    requestCount: 30,
    cacheHitRate: 0.72,
    decodeTokensPerSecond: 0,
  ),
  LeaderboardRow(
    name: 'mystery-model',
    iconId: 'mystery-model',
    inputTokens: 1000,
    outputTokens: 0,
    totalTokens: 1000,
    requestCount: 1,
  ),
];

const ipRows = [
  LeaderboardRow(
    name: '192.168.1.24',
    inputTokens: 700000,
    outputTokens: 100000,
    totalTokens: 800000,
    requestCount: 400,
    cacheHitRate: 0.25,
  ),
  LeaderboardRow(
    name: '10.0.0.7',
    inputTokens: 40000,
    outputTokens: 10000,
    totalTokens: 50000,
    requestCount: 12,
  ),
];

Future<void> pump(
  WidgetTester tester,
  List<LeaderboardRow> data, {
  int grandTotal = 1101000,
  double width = 900,
  int maxRows = 10,
  double textScale = 1,
  String headerLabel = 'Model',
  String emptyMessage = 'No model data in this range.',
  LeaderboardSort sort = LeaderboardSort.totalTokens,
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
              child: StatsLeaderboard(
                rows: data,
                grandTotal: grandTotal,
                maxRows: maxRows,
                headerLabel: headerLabel,
                emptyMessage: emptyMessage,
                sort: sort,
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
  testWidgets('renders default token totals, distribution and cache rings', (
    tester,
  ) async {
    await pump(tester, rows);
    expect(find.text('1M'), findsOneWidget);
    expect(find.text('90.8%'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Total Tokens'), findsOneWidget);
    expect(find.textContaining('tok/s'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('token bars scale against largest row', (tester) async {
    await pump(tester, rows);
    expect(
      tester
          .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .map((w) => w.widthFactor),
      [1.0, 0.1, closeTo(0.001, 0.0001)],
    );
  });

  testWidgets(
    'decode speed sorts descending; zero stays measured and null last',
    (tester) async {
      await pump(tester, rows, sort: LeaderboardSort.decodeSpeed);
      final names = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .where((text) => rows.any((row) => row.name == text))
          .toList();
      expect(names.take(3), ['gpt-4o', 'claude-sonnet-4', 'mystery-model']);
      expect(find.text('42.5'), findsOneWidget);
      expect(find.text('0.0'), findsOneWidget);
      expect(find.text('N/A'), findsOneWidget);
      expect(find.text('Distribution'), findsNothing);
      expect(find.text('tok/s'), findsNothing);
      final factors = tester
          .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .map((w) => w.widthFactor)
          .toList();
      expect(factors.first, 1.0);
      expect(factors[1], 0.0);
      expect(factors[2], 0.0);
      expect(find.text('50%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('IP layout remains token based and icon free', (tester) async {
    await pump(tester, ipRows, grandTotal: 850000, headerLabel: 'IP');
    expect(find.byType(ModelIcon), findsNothing);
    expect(find.text('800K'), findsOneWidget);
    expect(find.text('94.1%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

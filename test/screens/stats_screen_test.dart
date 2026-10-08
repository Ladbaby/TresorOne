import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/usage_stats.dart';
import 'package:tresor_one/providers/stats_provider.dart';
import 'package:tresor_one/screens/dashboard/stats_screen.dart';
import 'package:tresor_one/widgets/token_usage_chart.dart';
import 'package:tresor_one/widgets/top_models_leaderboard.dart';

const sample = UsageStats(
  capturePayloads: true,
  range: StatsRangeInfo(from: '2026-01-01', to: '2026-01-08'),
  bucketSize: 'day',
  total: StatsTotal(inputTokens: 0, outputTokens: 0, requests: 0),
  models: [
    ModelStatsRow(
      downstreamId: 'ds-1',
      model: 'gpt-4o',
      inputTokens: 800000,
      outputTokens: 200000,
      cacheReadTokens: 400000,
      requestCount: 120,
    ),
    ModelStatsRow(
      downstreamId: 'ds-2',
      model: 'claude-sonnet-4',
      inputTokens: 60000,
      outputTokens: 40000,
      requestCount: 30,
    ),
  ],
);

class FakeStats extends Stats {
  int calls = 0;
  @override
  AsyncValue<UsageStats> build() => const AsyncData(sample);
  @override
  Future<void> refresh({String? preset, DateTime? from, DateTime? to}) async {
    calls++;
    if (preset != null) range = preset;
    if (from != null && to != null) range = 'custom';
    state = const AsyncData(sample);
  }
}

void main() {
  testWidgets('heatmap sums hourly buckets and includes the final UTC day', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08T01:00:00Z',
                inputTokens: 10,
                outputTokens: 2,
              ),
              TimeSeriesPoint(
                bucket: '2026-01-08T02:00:00Z',
                inputTokens: 20,
                outputTokens: 3,
              ),
            ],
            bucketSize: 'hour',
            range: StatsRangeInfo(
              from: '2026-01-08T00:00:00Z',
              to: '2026-01-08T23:59:59Z',
            ),
            heatmap: true,
          ),
        ),
      ),
    );
    expect(find.byTooltip('2026-01-08\n35 tokens'), findsOneWidget);
    expect(find.text('No days in this range.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('vertical bars handle all-zero totals without layout errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08',
                inputTokens: 0,
                outputTokens: 0,
              ),
            ],
            bucketSize: 'day',
            range: StatsRangeInfo(from: '2026-01-08', to: '2026-01-08'),
            heatmap: false,
          ),
        ),
      ),
    );
    expect(find.byTooltip('1/8\n0 tokens'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'phone filters scroll, Custom gates dates, and chart modes switch',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fake = FakeStats();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [statsProvider.overrideWith(() => fake)],
          child: const MaterialApp(home: StatsScreen()),
        ),
      );
      await tester.pump();
      expect(find.byType(ChoiceChip), findsNWidgets(5));
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .map((c) => (c.label as Text).data),
        ['7D', 'Today', '30D', '1Y', 'Custom'],
      );
      expect(find.text('Apply'), findsNothing);
      final before = fake.calls;
      await tester.ensureVisible(find.text('Custom'));
      await tester.tap(find.text('Custom'));
      await tester.pump();
      expect(find.text('Apply'), findsOneWidget);
      expect(fake.calls, before);
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(fake.range, 'custom');
      expect(fake.calls, before + 1);
      await tester.ensureVisible(find.text('Today'));
      await tester.tap(find.text('Today'));
      await tester.pump();
      expect(find.text('Apply'), findsNothing);
      // Two section toggles now share the SegmentedButton<bool> type, so the
      // chart assertion has to scope itself to the "Token Usage" row.
      final chartToggle = find.descendant(
        of: find.ancestor(
          of: find.text('Token Usage'),
          matching: find.byType(Row),
        ),
        matching: find.byType(SegmentedButton<bool>),
      );
      await tester.ensureVisible(chartToggle);
      await tester.tap(find.byIcon(Icons.grid_on));
      await tester.pump();
      expect(tester.widget<SegmentedButton<bool>>(chartToggle).selected, {
        true,
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '"Top Models" defaults to the leaderboard and switches to a table',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [statsProvider.overrideWith(() => FakeStats())],
          child: const MaterialApp(home: StatsScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Top Models'), findsOneWidget);
      expect(find.text('Top Models by Tokens'), findsNothing);

      // Leaderboard is the default: the cache ring caption is present, and no
      // table owns a Distribution column (providers/IPs are empty here).
      final leaderboard = find.byType(TopModelsLeaderboard);
      expect(leaderboard, findsOneWidget);
      expect(find.text('Cache Hit'), findsOneWidget);
      expect(find.text('Distribution'), findsNothing);
      // Scoped: the summary cards name the top model too.
      expect(
        find.descendant(of: leaderboard, matching: find.text('gpt-4o')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: leaderboard, matching: find.text('1M')),
        findsOneWidget,
      );

      final modelsToggle = find.descendant(
        of: find.ancestor(
          of: find.text('Top Models'),
          matching: find.byType(Row),
        ),
        matching: find.byType(SegmentedButton<bool>),
      );
      expect(tester.widget<SegmentedButton<bool>>(modelsToggle).selected, {
        false,
      });

      await tester.ensureVisible(modelsToggle);
      await tester.tap(find.byIcon(Icons.table_chart));
      await tester.pump();

      expect(tester.widget<SegmentedButton<bool>>(modelsToggle).selected, {
        true,
      });
      expect(find.byType(TopModelsLeaderboard), findsNothing);
      expect(find.text('Distribution'), findsOneWidget);
      // The table spells the column out in full instead of the ring caption.
      expect(find.text('Cache Hit Rate'), findsWidgets);
      // Providers and IPs keep their own tables throughout.
      expect(find.text('Top Providers by Tokens'), findsOneWidget);
      expect(find.text('Top IPs by Tokens'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

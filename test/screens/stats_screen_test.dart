import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/usage_stats.dart';
import 'package:tresor_one/providers/stats_provider.dart';
import 'package:tresor_one/screens/dashboard/stats_screen.dart';
import 'package:tresor_one/widgets/token_usage_chart.dart';

const sample = UsageStats(
  capturePayloads: true,
  range: StatsRangeInfo(from: '2026-01-01', to: '2026-01-08'),
  bucketSize: 'day',
  total: StatsTotal(inputTokens: 0, outputTokens: 0, requests: 0),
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
      await tester.ensureVisible(find.byType(SegmentedButton<bool>));
      await tester.tap(find.byIcon(Icons.grid_on));
      await tester.pump();
      expect(
        tester
            .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
            .selected,
        {true},
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

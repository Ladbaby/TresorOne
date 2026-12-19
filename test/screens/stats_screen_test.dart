import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/usage_stats.dart';
import 'package:tresor_one/providers/stats_provider.dart';
import 'package:tresor_one/screens/dashboard/stats_screen.dart';
import 'package:tresor_one/widgets/model_icon.dart';
import 'package:tresor_one/widgets/stats_leaderboard.dart';
import 'package:tresor_one/widgets/token_flow_graph.dart';
import 'package:tresor_one/widgets/token_usage_chart.dart';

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
  providers: [
    ProviderStatsRow(
      downstreamId: 'ds-1',
      name: 'OpenAI Prod',
      inputTokens: 800000,
      outputTokens: 200000,
      cacheReadTokens: 400000,
      requestCount: 120,
    ),
    ProviderStatsRow(
      downstreamId: 'ds-2',
      name: 'Anthropic Backup',
      inputTokens: 60000,
      outputTokens: 40000,
      requestCount: 30,
    ),
  ],
  ips: [
    IpStatsRow(
      clientIp: '192.168.1.24',
      inputTokens: 700000,
      outputTokens: 100000,
      cacheReadTokens: 200000,
      requestCount: 400,
    ),
    IpStatsRow(
      clientIp: '10.0.0.7',
      inputTokens: 40000,
      outputTokens: 10000,
      requestCount: 12,
    ),
  ],
  series: [
    TimeSeriesPoint(
      bucket: '2026-01-02',
      inputTokens: 80000,
      outputTokens: 20000,
      requestCount: 12,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-03',
      inputTokens: 120000,
      outputTokens: 30000,
      requestCount: 18,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-04',
      inputTokens: 60000,
      outputTokens: 15000,
      requestCount: 9,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-05',
      inputTokens: 140000,
      outputTokens: 36000,
      requestCount: 21,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-06',
      inputTokens: 90000,
      outputTokens: 22000,
      requestCount: 14,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-07',
      inputTokens: 160000,
      outputTokens: 41000,
      requestCount: 24,
    ),
    TimeSeriesPoint(
      bucket: '2026-01-08',
      inputTokens: 110000,
      outputTokens: 28000,
      requestCount: 17,
    ),
  ],
);

class FakeStats extends Stats {
  int calls = 0;

  /// Every width the screen handed down, in order.
  final List<double> widths = [];
  @override
  AsyncValue<UsageStats> build() => const AsyncData(sample);
  @override
  Future<void> refresh({String? preset, DateTime? from, DateTime? to}) async {
    calls++;
    if (preset != null) range = preset;
    if (from != null && to != null) range = 'custom';
    state = const AsyncData(sample);
  }

  @override
  Future<void> setChartWidth(double width) async {
    widths.add(width);
  }
}

class DecodeStats extends FakeStats {
  @override
  AsyncValue<UsageStats> build() => const AsyncData(
    UsageStats(
      capturePayloads: false,
      range: StatsRangeInfo(from: '2026-01-01', to: '2026-01-02'),
      total: StatsTotal(inputTokens: 10, outputTokens: 20, requests: 2),
      models: [
        ModelStatsRow(
          downstreamId: 'd',
          model: 'measured',
          inputTokens: 10,
          outputTokens: 20,
          decodeTokensPerSecond: 42.5,
        ),
        ModelStatsRow(
          downstreamId: 'd',
          model: 'unmeasured',
          inputTokens: 100,
          outputTokens: 100,
        ),
      ],
      providers: [
        ProviderStatsRow(
          downstreamId: 'd',
          name: 'Provider',
          inputTokens: 10,
          outputTokens: 20,
          decodeTokensPerSecond: 42.5,
        ),
      ],
      ips: [
        IpStatsRow(clientIp: '127.0.0.1', inputTokens: 10, outputTokens: 20),
      ],
    ),
  );
  @override
  Future<void> refresh({String? preset, DateTime? from, DateTime? to}) async {}
}

void main() {
  for (final width in [400.0, 1000.0]) {
    testWidgets(
      'historical decode survives capture off in both modes at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [statsProvider.overrideWith(DecodeStats.new)],
            child: const MaterialApp(home: Scaffold(body: StatsScreen())),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('42.5'), findsNothing);
        // The Overview section starts on the token-flow graph; the summary
        // cards (and their cache N/A) are one toggle away.
        await tester.ensureVisible(find.byTooltip('Cards'));
        await tester.tap(find.byTooltip('Cards'));
        await tester.pumpAndSettle();
        final ip = tester
            .widgetList<StatsLeaderboard>(find.byType(StatsLeaderboard))
            .singleWhere((widget) => widget.headerLabel == 'IP');
        expect(ip.sort, LeaderboardSort.totalTokens);
        expect(find.text('N/A'), findsWidgets);
        await tester.ensureVisible(find.byTooltip('Sort').first);
        await tester.tap(find.byTooltip('Sort').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Decode Speed').last);
        await tester.pumpAndSettle();
        final modelBoard = tester
            .widgetList<StatsLeaderboard>(find.byType(StatsLeaderboard))
            .singleWhere((widget) => widget.headerLabel == 'Model');
        final providerBoard = tester
            .widgetList<StatsLeaderboard>(find.byType(StatsLeaderboard))
            .singleWhere((widget) => widget.headerLabel == 'Provider');
        expect(modelBoard.sort, LeaderboardSort.decodeSpeed);
        expect(providerBoard.sort, LeaderboardSort.totalTokens);
        expect(find.text('42.5'), findsOneWidget);
        final toggles = find.byTooltip('Table');
        await tester.ensureVisible(toggles.at(0));
        await tester.tap(toggles.at(0));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('measured').last).dy,
          lessThan(tester.getTopLeft(find.text('unmeasured').last).dy),
        );
        await tester.ensureVisible(find.byTooltip('Sort').first);
        await tester.tap(find.byTooltip('Sort').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Total Tokens').last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('unmeasured').last).dy,
          lessThan(tester.getTopLeft(find.text('measured').last).dy),
        );
        await tester.ensureVisible(find.byTooltip('Table').at(1));
        await tester.tap(find.byTooltip('Table').at(1));
        await tester.pumpAndSettle();
        expect(find.text('Total Tokens'), findsWidgets);
        expect(find.text('Decode Speed'), findsNWidgets(2));
        expect(find.text('42.5'), findsNWidgets(2));
        expect(find.textContaining('tok/s'), findsNothing);
        expect(find.textContaining('Enable payload capture'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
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
    expect(find.byTooltip('1/8\nTotal 0 · In 0 · Out 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('sparse series space out instead of stretching into blocks', (
    tester,
  ) async {
    // Eight daily bars on a wide card used to be ~187px each — a row of blocks
    // rather than a timeline. The bars keep their capped width; the plot still
    // fills the card, with the surplus handed to the gaps between columns.
    tester.view.physicalSize = const Size(1400, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    double? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1400,
            child: TokenUsageChart(
              series: [
                for (var i = 0; i < 8; i++)
                  TimeSeriesPoint(
                    bucket: '2026-01-0${i + 1}',
                    inputTokens: 100 + i,
                    outputTokens: 10,
                  ),
              ],
              bucketSize: 'day',
              range: const StatsRangeInfo(from: '2026-01-01', to: '2026-01-08'),
              heatmap: false,
              onPlotWidth: (w) => reported = w,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // The chart reports the width left for bars so the caller can bucket
    // against it: the card's width minus the value axis.
    expect(reported, 1400.0 - 46.0);
    // ...and the plot spans the card, but each bar is still capped at 48px so
    // the room shows up as spacing rather than as fat blocks.
    final plot = tester.getSize(
      find
          .descendant(
            of: find.byType(TokenUsageChart),
            matching: find.byType(Column),
          )
          .first,
    );
    expect(plot.width, closeTo(1400.0, 1));
    for (final bar in tester.widgetList<ClipRRect>(find.byType(ClipRRect))) {
      expect(tester.getSize(find.byWidget(bar)).width, closeTo(48.0, 0.01));
    }
  });
  testWidgets('dense series fill the available width', (tester) async {
    double? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: TokenUsageChart(
              series: [
                for (var i = 0; i < 192; i++)
                  TimeSeriesPoint(
                    bucket: '2026-01-01T00:00:00Z',
                    inputTokens: 100 + i,
                    outputTokens: 10,
                  ),
              ],
              bucketSize: 'hour',
              range: const StatsRangeInfo(from: '2026-01-01', to: '2026-01-08'),
              heatmap: false,
              onPlotWidth: (w) => reported = w,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // 600px of card less the value axis is what the bars get to divide up.
    expect(reported, 600.0 - 46.0);
    // 192 bars is far past the 48px cap, so the plot takes everything it has.
    expect(tester.getSize(find.byType(TokenUsageChart)).width, 600.0);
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

  /// The leaderboard/table toggle that belongs to one section's heading row.
  /// Four [SegmentedButton]s share the `bool` type (chart + three rankings), so
  /// every assertion has to scope itself to the right heading.
  Finder toggleFor(String title) => find.descendant(
    of: find.ancestor(of: find.text(title), matching: find.byType(Row)),
    matching: find.byType(SegmentedButton<bool>),
  );

  testWidgets('Overview defaults to the flow graph and swaps to the cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [statsProvider.overrideWith(() => FakeStats())],
        child: const MaterialApp(home: StatsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // The section sits between the range selector and "Token Usage".
    expect(find.text('Overview'), findsOneWidget);

    // Default: the graph, not the cards.
    expect(find.byType(TokenFlowGraph), findsOneWidget);
    expect(find.text('TOTAL TOKENS'), findsNothing);
    expect(find.byTooltip('Cards'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Cards'));
    await tester.tap(find.byTooltip('Cards'));
    await tester.pumpAndSettle();

    expect(find.byType(TokenFlowGraph), findsNothing);
    expect(find.text('TOTAL TOKENS'), findsOneWidget);
    expect(find.text('CACHE HIT RATE'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Token flow'));
    await tester.tap(find.byTooltip('Token flow'));
    await tester.pumpAndSettle();

    expect(find.byType(TokenFlowGraph), findsOneWidget);
    expect(find.text('TOTAL TOKENS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the dimension menu sits left of the toggle and drives the graph',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [statsProvider.overrideWith(() => FakeStats())],
          child: const MaterialApp(home: StatsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Defaults to All — the full IPs → gateway → providers → models chain —
      // and is positioned left of the segmented control. The graph captions its
      // own stages, so scope the finder to the dimension menu rather than
      // matching any "Models" on the screen.
      final menuLabel = find.descendant(
        of: find.byType(PopupMenuButton<FlowRightSide>),
        matching: find.text('All'),
      );
      expect(menuLabel, findsOneWidget);
      expect(
        tester.getTopLeft(menuLabel).dx,
        lessThan(tester.getTopLeft(find.byTooltip('Cards')).dx),
      );

      final graph = tester.widget<TokenFlowGraph>(find.byType(TokenFlowGraph));
      expect(graph.rightSide, FlowRightSide.all);

      // The label is wrapped in IgnorePointer so the PopupMenuButton receives
      // the press; tap the button's rendered box instead of the text.
      // (the button's own hit target is suppressed, the menu catches the press)
      final menuButton = find.byWidgetPredicate(
        (w) => w is PopupMenuButton<FlowRightSide>,
      );
      await tester.ensureVisible(menuButton);
      await tester.tap(menuButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Providers').last);
      await tester.pumpAndSettle();

      expect(find.text('Providers'), findsOneWidget);
      expect(
        tester.widget<TokenFlowGraph>(find.byType(TokenFlowGraph)).rightSide,
        FlowRightSide.providers,
      );

      // "All" is the third option: providers and models together.
      await tester.tap(menuButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All').last);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TokenFlowGraph>(find.byType(TokenFlowGraph)).rightSide,
        FlowRightSide.all,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the graph reports the range total below the hub', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [statsProvider.overrideWith(() => FakeStats())],
        child: const MaterialApp(home: StatsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // `sample` reports no grand total; the caption still renders the figure.
    // Scoped to the graph: the usage chart's value axis also labels a zero.
    final caption = find.descendant(
      of: find.byType(TokenFlowGraph),
      matching: find.text('0'),
    );
    expect(caption, findsOneWidget);

    // It hangs off the *solid* state bar, not off the bottom of the graph: the
    // text must start below the hub's centre but stay well inside the card.
    final graphBox = tester.getRect(find.byType(TokenFlowGraph));
    final captionBox = tester.getRect(caption);
    expect(
      captionBox.top,
      greaterThan(graphBox.center.dy),
      reason: 'total should sit below the middle line',
    );
    expect(
      captionBox.bottom,
      lessThan(graphBox.bottom),
      reason: 'total should stay inside the graph, not fall below it',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('every "Top …" section defaults to the leaderboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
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

    // Renamed headings — the "by Tokens" suffix is gone from all three.
    expect(find.text('Top Models'), findsOneWidget);
    expect(find.text('Top Providers'), findsOneWidget);
    expect(find.text('Top IPs'), findsOneWidget);
    expect(find.text('Top Providers by Tokens'), findsNothing);
    expect(find.text('Top IPs by Tokens'), findsNothing);

    // All three render as leaderboards, so no table owns a Distribution column.
    expect(find.byType(StatsLeaderboard), findsNWidgets(3));
    expect(find.text('Distribution'), findsNothing);

    for (final title in ['Top Models', 'Top Providers', 'Top IPs']) {
      expect(
        tester.widget<SegmentedButton<bool>>(toggleFor(title)).selected,
        {false},
        reason: '$title should start on the leaderboard',
      );
    }

    // Each section's own caption above its name column.
    final models = find.byType(StatsLeaderboard).at(0);
    final providers = find.byType(StatsLeaderboard).at(1);
    final ips = find.byType(StatsLeaderboard).at(2);
    for (final (section, label) in [
      (models, 'Model'),
      (providers, 'Provider'),
      (ips, 'IP'),
    ]) {
      expect(
        find.descendant(of: section, matching: find.text(label)),
        findsOneWidget,
      );
    }

    // Scoped: the summary cards name the top model/provider/IP too.
    expect(
      find.descendant(of: models, matching: find.text('gpt-4o')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: providers, matching: find.text('OpenAI Prod')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: ips, matching: find.text('192.168.1.24')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('each ranking section switches to its own table independently', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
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

    // Switch only "Top Models" to the table.
    await tester.ensureVisible(toggleFor('Top Models'));
    await tester.tap(
      find.descendant(
        of: toggleFor('Top Models'),
        matching: find.byIcon(Icons.table_chart),
      ),
    );
    await tester.pump();

    expect(
      tester.widget<SegmentedButton<bool>>(toggleFor('Top Models')).selected,
      {true},
    );
    expect(find.byType(StatsLeaderboard), findsNWidgets(2));
    // The models table spells the column out in full instead of using a ring.
    expect(find.text('Cache Hit Rate'), findsOneWidget);
    expect(find.text('Distribution'), findsOneWidget);
    // Providers and IPs are untouched.
    expect(
      tester.widget<SegmentedButton<bool>>(toggleFor('Top Providers')).selected,
      {false},
    );
    expect(
      tester.widget<SegmentedButton<bool>>(toggleFor('Top IPs')).selected,
      {false},
    );

    // Switch "Top IPs" too, and the two tables coexist.
    await tester.ensureVisible(toggleFor('Top IPs'));
    await tester.tap(
      find.descendant(
        of: toggleFor('Top IPs'),
        matching: find.byIcon(Icons.table_chart),
      ),
    );
    await tester.pump();

    expect(find.byType(StatsLeaderboard), findsNWidgets(1));
    expect(find.text('Distribution'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('IP leaderboard drops its icon column', (tester) async {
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

    final ips = find.byType(StatsLeaderboard).at(2);
    // Client IPs have no vendor icon to resolve, so the whole column goes.
    expect(
      find.descendant(of: ips, matching: find.byType(ModelIcon)),
      findsNothing,
    );
    // Models and providers keep theirs.
    expect(
      find.descendant(
        of: find.byType(StatsLeaderboard).at(0),
        matching: find.byType(ModelIcon),
      ),
      findsNWidgets(2),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hour bars are labelled in local time, not the raw UTC hour', (
    tester,
  ) async {
    // Selecting "Today" asks for hour buckets, which the daemon keys in UTC.
    // The axis is a clock the user reads, so it must match the log viewer.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08T15:00:00Z',
                inputTokens: 10,
                outputTokens: 2,
              ),
            ],
            bucketSize: 'hour',
            range: StatsRangeInfo(from: '2026-01-08', to: '2026-01-08'),
            heatmap: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The tick under a bar carries only the hour: the axis is a sequence, and
    // the full timestamp is still on the tooltip.
    final local = DateTime.utc(2026, 1, 8, 15).toLocal();
    final expected = '${local.hour.toString().padLeft(2, '0')}:00';
    expect(find.text(expected), findsOneWidget);
    // The raw UTC hour must not appear when it differs from local time.
    if (local.hour != 15) {
      expect(find.text('15:00'), findsNothing);
    }
    // The tooltip keeps the full stamp, localised the same way, and breaks
    // the total into the two figures the stacked bar draws.
    final stamp =
        '${local.month}/${local.day} '
        '${local.hour.toString().padLeft(2, '0')}:00';
    expect(find.byTooltip('$stamp\nTotal 12 · In 10 · Out 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the screen hands the plot width to the provider', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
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
    await tester.pumpAndSettle();

    // The chart measures itself during layout and reports upwards, so the
    // provider can pick a bucket that suits the window. Without this the app
    // would keep asking the daemon for whatever the preset defaults to.
    expect(fake.widths, isNotEmpty);
    final measured = fake.widths.first;
    expect(measured, greaterThan(0));
    // A card in a 1200px window is narrower than the window but far from zero.
    expect(measured, lessThanOrEqualTo(1200));
    expect(tester.takeException(), isNull);
  });
  testWidgets('the bar chart labels its value axis and explains its colours', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08',
                inputTokens: 69000000,
                outputTokens: 1000000,
              ),
              TimeSeriesPoint(
                bucket: '2026-01-09',
                inputTokens: 30000000,
                outputTokens: 500000,
              ),
            ],
            bucketSize: 'day',
            range: StatsRangeInfo(from: '2026-01-08', to: '2026-01-09'),
            heatmap: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Without an axis a reader cannot turn a bar's height into a number, which
    // is exactly what was missing.
    expect(find.text('80M'), findsOneWidget);
    expect(find.text('0'), findsWidgets);
    // A fixed half-and-full axis gave exactly two gridlines whatever the data.
    // Four or five intervals is enough resolution to read a bar off.
    for (final label in ['20M', '40M', '60M']) {
      expect(
        find.text(label),
        findsOneWidget,
        reason: 'missing gridline $label',
      );
    }

    // The colour split is only meaningful if it is named on screen.
    expect(find.text('Input tokens'), findsOneWidget);
    expect(find.text('Output tokens'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an all-zero series still draws a readable axis', (tester) async {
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
    await tester.pumpAndSettle();
    expect(find.text('0'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the axis rounds its top tick to a readable number', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08',
                inputTokens: 1234567,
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
    await tester.pumpAndSettle();
    // A raw peak of 1.23M would put an unreadable figure at the top; instead
    // the axis steps in round numbers and every label is a multiple of the
    // step, so the reader can interpolate between gridlines.
    expect(find.text('1.5M'), findsOneWidget);
    expect(find.text('500K'), findsOneWidget);
    expect(find.text('1M'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the Clients "Other" puts its count before its name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: TokenFlowGraph(
              stats: UsageStats(
                capturePayloads: true,
                range: const StatsRangeInfo(
                  from: '2026-01-01',
                  to: '2026-01-08',
                ),
                bucketSize: 'day',
                total: const StatsTotal(
                  inputTokens: 100,
                  outputTokens: 50,
                  requests: 3,
                ),
                ips: const [
                  IpStatsRow(
                    clientIp: '10.0.0.1',
                    inputTokens: 2000000,
                    outputTokens: 0,
                  ),
                  IpStatsRow(
                    clientIp: '10.0.0.2',
                    inputTokens: 1500000,
                    outputTokens: 0,
                  ),
                  IpStatsRow(
                    clientIp: '10.0.0.3',
                    inputTokens: 1200000,
                    outputTokens: 0,
                  ),
                  IpStatsRow(
                    clientIp: '10.0.0.4',
                    inputTokens: 900000,
                    outputTokens: 0,
                  ),
                  IpStatsRow(
                    clientIp: '10.0.0.5',
                    inputTokens: 800000,
                    outputTokens: 0,
                  ),
                  IpStatsRow(
                    clientIp: '10.0.0.6',
                    inputTokens: 700000,
                    outputTokens: 0,
                  ),
                ],
                providers: const [],
                models: const [],
                series: const [],
              ),
              rightSide: FlowRightSide.all,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Everything past the node limit folds into "Other". In the Clients column
    // the count reads as a quantity of unlabelled traffic, so it comes first:
    // "2M Other", not "Other 2M".
    final other = find.text('Other');
    expect(other, findsOneWidget);

    // Order within Other's own row, not against the column: the IP rows above
    // also carry compact counts and comparing raw x positions would pick those
    // up instead.
    final row = find.ancestor(of: other, matching: find.byType(Row)).first;
    final labels = tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .map((t) => t.data)
        .whereType<String>()
        .toList();
    final nameIndex = labels.indexOf('Other');
    expect(
      nameIndex,
      greaterThan(0),
      reason: 'something must precede the name',
    );
    // Whatever comes first is the count: "1.5M Other", not "Other 1.5M".
    expect(labels.first, isNot('Other'));
    expect(labels.first, matches(r'^[\d.]+[KM]?$'));
    expect(tester.takeException(), isNull);
  });
  testWidgets('the bars grow up from the baseline instead of popping in', (
    tester,
  ) async {
    double barHeight() {
      // The tallest bar's outer ClipRRect is what scales; measure its box.
      final rects = tester
          .widgetList<ClipRRect>(find.byType(ClipRRect))
          .map((w) => tester.getSize(find.byWidget(w)))
          .toList();
      return rects.map((s) => s.height).reduce(math.max);
    }

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TokenUsageChart(
            series: [
              TimeSeriesPoint(
                bucket: '2026-01-08',
                inputTokens: 60,
                outputTokens: 40,
              ),
              TimeSeriesPoint(
                bucket: '2026-01-09',
                inputTokens: 30,
                outputTokens: 20,
              ),
            ],
            bucketSize: 'day',
            range: StatsRangeInfo(from: '2026-01-08', to: '2026-01-09'),
            heatmap: false,
          ),
        ),
      ),
    );

    // First frame: the controller has not advanced, so the bars have no height
    // yet. This is the moment the growth starts from.
    await tester.pump();
    final start = barHeight();
    await tester.pump(const Duration(milliseconds: 150));
    final middle = barHeight();
    await tester.pumpAndSettle();
    final settled = barHeight();

    expect(start, lessThan(middle), reason: 'bars must rise, not appear');
    expect(middle, lessThan(settled), reason: 'growth must be gradual');
    expect(settled, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unchanged series does not replay the growth', (tester) async {
    Widget chart(List<TimeSeriesPoint> series) => MaterialApp(
      home: Scaffold(
        body: TokenUsageChart(
          series: series,
          bucketSize: 'day',
          range: const StatsRangeInfo(from: '2026-01-08', to: '2026-01-09'),
          heatmap: false,
        ),
      ),
    );

    const series = [
      TimeSeriesPoint(bucket: '2026-01-08', inputTokens: 60, outputTokens: 40),
      TimeSeriesPoint(bucket: '2026-01-09', inputTokens: 30, outputTokens: 20),
    ];

    await tester.pumpWidget(chart(series));
    await tester.pumpAndSettle();
    final settled = tester.getSize(find.byType(ClipRRect).first).height;

    // A background poll hands over an equal-but-new list. Replaying here would
    // make the chart animate by itself about once a minute.
    await tester.pumpWidget(chart(List<TimeSeriesPoint>.of(series)));
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      tester.getSize(find.byType(ClipRRect).first).height,
      settled,
      reason: 'identical data must not restart the animation',
    );

    // Different data does replay.
    await tester.pumpWidget(
      chart(const [
        TimeSeriesPoint(
          bucket: '2026-01-08',
          inputTokens: 20,
          outputTokens: 10,
        ),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      tester.getSize(find.byType(ClipRRect).first).height,
      lessThan(settled),
      reason: 'new data should grow again from the baseline',
    );
  });
  testWidgets('switching back from the heatmap replays the growth', (
    tester,
  ) async {
    const series = [
      TimeSeriesPoint(bucket: '2026-01-08', inputTokens: 60, outputTokens: 40),
      TimeSeriesPoint(bucket: '2026-01-09', inputTokens: 30, outputTokens: 20),
    ];

    Widget chart(bool heatmap) => MaterialApp(
      home: Scaffold(
        body: TokenUsageChart(
          series: series,
          bucketSize: 'day',
          range: const StatsRangeInfo(from: '2026-01-08', to: '2026-01-09'),
          heatmap: heatmap,
        ),
      ),
    );

    await tester.pumpWidget(chart(false));
    await tester.pumpAndSettle();
    final settled = tester.getSize(find.byType(ClipRRect).first).height;

    // Away to the heatmap and back. The same state object is reused, so the
    // controller is still where the first run left it; without the view mode
    // in the signature the bars would reappear already grown.
    await tester.pumpWidget(chart(true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(chart(false));
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      tester.getSize(find.byType(ClipRRect).first).height,
      lessThan(settled),
      reason: 'returning to the bars should grow them again',
    );
  });

  testWidgets('Get started guide sits above the stats sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [statsProvider.overrideWith(FakeStats.new)],
        child: const MaterialApp(home: Scaffold(body: StatsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    // With no providers, apps or aliases in this test environment the guide is
    // in its fresh state and leads the body, above the range filter.
    expect(find.text('Get started'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Get started')).dy,
      lessThan(tester.getTopLeft(find.text('Overview')).dy),
    );
  });
}

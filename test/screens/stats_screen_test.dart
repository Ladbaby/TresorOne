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
    final caption = find.text('0');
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

    final local = DateTime.utc(2026, 1, 8, 15).toLocal();
    final expected =
        '${local.month}/${local.day} '
        '${local.hour.toString().padLeft(2, '0')}:00';
    expect(find.text(expected), findsOneWidget);
    // The raw UTC hour must not appear when it differs from local time.
    if (local.hour != 15) {
      expect(find.textContaining('1/8 15:00'), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}

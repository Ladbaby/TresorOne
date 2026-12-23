import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/log_provider.dart';
import 'package:tresor_one/screens/logs/log_viewer.dart';
import 'package:tresor_one/widgets/empty_state.dart';
import 'package:tresor_one/widgets/log_entry_card.dart';

/// Test seam: pins the connection state so the screen never reaches the
/// network. Production code always uses the real [ConnectionNotifier].
class _Connection extends connection.ConnectionNotifier {
  final connection.ConnectionState initial;
  _Connection(this.initial);

  @override
  connection.ConnectionState build() => initial;
}

/// Test seam: pins the log buffer so the screen renders a deterministic
/// list instead of starting an SSE stream.
class _LogBuffer extends LogNotifier {
  _LogBuffer(this._initial);
  final LogState _initial;

  @override
  LogState build() => _initial;
}

LogEntry _entry({
  required int id,
  String path = '/v1/chat/completions',
  String model = 'claude-opus',
  String method = 'POST',
  int status = 200,
}) {
  return LogEntry(
    id: id,
    timestamp: DateTime(2026, 6, 28, 10, 0, id),
    method: method,
    path: path,
    model: model,
    status: status,
    duration: 0.1,
  );
}

connection.ConnectionState _connectedState() {
  return connection.ConnectionState.connected(
    config: ConnectionConfig.remote(endpoint: 'https://daemon.test'),
    token: 'test-password',
  );
}

Widget _host({
  required connection.ConnectionState connectionState,
  required LogState logState,
}) {
  return ProviderScope(
    overrides: [
      connection.connectionNotifierProvider.overrideWith(
        () => _Connection(connectionState),
      ),
      logNotifierProvider.overrideWith(() => _LogBuffer(logState)),
    ],
    child: const MaterialApp(home: LogViewer()),
  );
}

/// Pump the screen and drain the post-frame microtask that enables streaming.
Future<void> _pumpViewer(
  WidgetTester tester, {
  required connection.ConnectionState connectionState,
  required LogState logState,
}) async {
  await tester.pumpWidget(
    _host(connectionState: connectionState, logState: logState),
  );
  await tester.pump();
}

void main() {
  group('LogViewer', () {
    testWidgets('disconnected daemon shows the not-connected empty state', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: connection.ConnectionState(
          config: ConnectionConfig.remote(endpoint: 'https://daemon.test'),
        ),
        logState: const LogState(),
      );

      expect(find.text('Not connected'), findsOneWidget);
      expect(
        find.text('Connect to a Tresor daemon to view logs'),
        findsOneWidget,
      );
      expect(find.byType(LogEntryCard), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('connected before backfill shows a loading spinner', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: const LogState(),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(LogEntryCard), findsNothing);
    });

    testWidgets(
      'connected with an empty backfilled buffer shows the empty state',
      (tester) async {
        await _pumpViewer(
          tester,
          connectionState: _connectedState(),
          logState: const LogState(backfilled: true),
        );

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byType(LogEntryCard), findsNothing);
        expect(find.text('No log entries'), findsOneWidget);
        expect(
          find.text('Logs will appear here when requests are processed'),
          findsOneWidget,
        );
      },
    );

    testWidgets('renders one card per buffered entry', (tester) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(
          entries: [
            _entry(id: 3, path: '/v1/messages'),
            _entry(id: 2, path: '/v1/chat/completions'),
            _entry(id: 1, path: '/v1/embeddings'),
          ],
        ),
      );

      expect(find.byType(LogEntryCard), findsNWidgets(3));
      expect(find.text('/v1/messages'), findsOneWidget);
      expect(find.text('/v1/chat/completions'), findsOneWidget);
      expect(find.text('/v1/embeddings'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('filter narrows the list to matching entries', (tester) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(
          entries: [
            _entry(id: 2, path: '/v1/messages', model: 'claude-opus'),
            _entry(id: 1, path: '/v1/embeddings', model: 'text-embedding-3'),
          ],
        ),
      );
      expect(find.byType(LogEntryCard), findsNWidgets(2));

      await tester.enterText(find.byType(TextField), 'embedding');
      await tester.pump();

      expect(find.byType(LogEntryCard), findsOneWidget);
      expect(find.text('/v1/embeddings'), findsOneWidget);
      expect(find.text('/v1/messages'), findsNothing);
    });

    testWidgets('filter is case-insensitive', (tester) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1, model: 'Claude-Opus')]),
      );

      await tester.enterText(find.byType(TextField), 'claude-opus');
      await tester.pump();

      expect(find.byType(LogEntryCard), findsOneWidget);
    });

    testWidgets('a filter with no matches reports the empty filter state', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1, path: '/v1/messages')]),
      );

      await tester.enterText(find.byType(TextField), 'no-such-entry');
      await tester.pump();

      expect(find.byType(LogEntryCard), findsNothing);
      expect(find.text('No log entries'), findsOneWidget);
      expect(find.text('No entries match the current filters'), findsOneWidget);
    });

    testWidgets('the Clear action empties the buffer and the filter', (
      tester,
    ) async {
      final logState = LogState(
        entries: [
          _entry(id: 2, path: '/v1/messages'),
          _entry(id: 1, path: '/v1/embeddings'),
        ],
        backfilled: true,
      );
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: logState,
      );

      await tester.enterText(find.byType(TextField), 'embeddings');
      await tester.pump();
      expect(find.byType(LogEntryCard), findsOneWidget);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pump();

      // Buffer is cleared, so the empty state takes over (no spinner) and the
      // filter text field was reset alongside it.
      expect(find.byType(LogEntryCard), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('No log entries'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the pause button toggles its label and the stream badge', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1)], isStreaming: true),
      );

      // Live: Pause affordance + Live badge.
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Paused'), findsNothing);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();

      // Paused: Resume affordance + Paused badge.
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byTooltip('Resume'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Live'), findsNothing);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();

      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an idle stream reports Offline in the badge', (tester) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1)], backfilled: true),
      );

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Live'), findsNothing);
    });

    testWidgets('the filter bar exposes a hint for the searchable fields', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1)]),
      );

      expect(find.text('Logs'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.decoration?.hintText,
        'Filter logs (model, path, provider, status, error)...',
      );
      // The Clear affordance only appears once a query is typed.
      expect(find.widgetWithText(TextButton, 'Clear'), findsNothing);
    });

    testWidgets('typing a query reveals the inline Clear button', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1)]),
      );

      await tester.enterText(find.byType(TextField), 'claude');
      await tester.pump();
      expect(find.widgetWithText(TextButton, 'Clear'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Clear'));
      await tester.pump();

      expect(find.widgetWithText(TextButton, 'Clear'), findsNothing);
      expect(find.byType(LogEntryCard), findsOneWidget);
    });

    testWidgets('an empty filtered list still renders the filter bar', (
      tester,
    ) async {
      await _pumpViewer(
        tester,
        connectionState: _connectedState(),
        logState: LogState(entries: [_entry(id: 1)]),
      );

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();

      expect(find.byType(EmptyState), findsOneWidget);
      // The filter field stays available so the user can recover.
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

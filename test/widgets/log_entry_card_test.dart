import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/widgets/http_status_badge.dart';
import 'package:tresor_one/widgets/log_entry_card.dart';
import 'package:tresor_one/widgets/log_level_badge.dart';
import 'package:tresor_one/widgets/method_badge.dart';

LogEntry _entry({
  String? level,
  String? message,
  String? resolvedModel,
  String? downstreamName,
  String? aliasGroup,
  String? error,
  String? diagnostic,
  String? usageScope,
  int status = 200,
  double duration = 0.1,
}) {
  return LogEntry(
    id: 1,
    timestamp: DateTime(2026, 6, 28, 10, 0, 0),
    method: 'POST',
    path: '/v1/chat/completions',
    model: 'claude-opus',
    resolvedModel: resolvedModel,
    downstreamName: downstreamName,
    aliasGroup: aliasGroup,
    status: status,
    duration: duration,
    level: level,
    message: message,
    error: error,
    diagnostic: diagnostic,
    usageScope: usageScope,
  );
}

Widget _host(Widget child) => ProviderScope(
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  group('LogEntryCard', () {
    testWidgets('debug entry renders the italic ◆ message body', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          LogEntryCard(
            entry: _entry(level: 'debug', message: 'matched alias'),
          ),
        ),
      );

      expect(find.byType(LogLevelBadge), findsOneWidget);
      expect(find.text('DEBUG'), findsOneWidget);
      expect(find.text('◆ '), findsOneWidget);
      expect(find.text('matched alias'), findsOneWidget);
    });

    testWidgets('request entry renders method, status, model, and alias chip', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          LogEntryCard(
            entry: _entry(
              level: 'info',
              resolvedModel: 'claude-sonnet',
              downstreamName: 'Anthropic',
              aliasGroup: 'default',
              status: 200,
            ),
          ),
        ),
      );

      expect(find.byType(LogLevelBadge), findsOneWidget);
      expect(find.text('INFO'), findsOneWidget);
      expect(find.byType(MethodBadge), findsOneWidget);
      expect(find.byType(HttpStatusBadge), findsOneWidget);
      expect(find.text('claude-opus'), findsOneWidget);
      expect(find.text('→'), findsOneWidget);
      expect(find.text('claude-sonnet'), findsOneWidget);
      expect(find.text('Anthropic'), findsOneWidget);
      expect(find.text('default'), findsOneWidget);
    });

    testWidgets(
      'mobile metadata wraps between fields instead of splitting them',
      (tester) async {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 320,
              child: LogEntryCard(
                entry: _entry(
                  resolvedModel: 'main-model:instruct',
                  downstreamName: 'zeta',
                  aliasGroup: 'claude-haiku-wsl',
                ),
              ),
            ),
          ),
        );
        for (final label in [
          'claude-opus',
          'main-model:instruct',
          'zeta',
          'claude-haiku-wsl',
        ]) {
          expect(tester.getSize(find.text(label)).height, lessThan(25));
        }
        expect(
          tester.getTopLeft(find.text('claude-haiku-wsl')).dy,
          greaterThan(tester.getTopLeft(find.text('claude-opus')).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('error entry surfaces ERR: ... in the body', (tester) async {
      await tester.pumpWidget(
        _host(
          LogEntryCard(
            entry: _entry(level: 'error', error: 'upstream timeout'),
          ),
        ),
      );

      expect(find.text('ERR: upstream timeout'), findsOneWidget);
    });
  });

  group('LogEntryFormat', () {
    test('duration formats sub-second values as ms', () {
      expect(LogEntryFormat.duration(0.123), '123ms');
    });

    test('duration formats multi-second values with one decimal', () {
      expect(LogEntryFormat.duration(1.234), '1.2s');
    });
  });

  group('integration entries', () {
    testWidgets('diagnostic replaces error as the failure reason', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          LogEntryCard(
            entry: _entry(
              status: 400,
              error: 'bad request',
              diagnostic: 'request:empty_body',
            ),
          ),
        ),
      );
      // The stage-prefixed diagnostic is more specific than the generic error,
      // so it is the one shown.
      expect(find.textContaining('request:empty_body'), findsOneWidget);
      expect(find.textContaining('bad request'), findsNothing);
    });

    testWidgets('falls back to error when no diagnostic is present', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(LogEntryCard(entry: _entry(status: 400, error: 'bad request'))),
      );
      expect(find.textContaining('bad request'), findsOneWidget);
    });
  });
}

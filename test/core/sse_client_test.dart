import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/core/sse_client.dart';

void main() {
  group('SseParser', () {
    test('emits a payload for data-only frames (no event: line) — '
        'regression for "logs are not refreshing in real time"', () {
      // Tresor's /api/logs/stream sends only `data:` lines. A
      // previous version of the parser required an `event:` line
      // and silently dropped every frame, so the Logs tab never
      // updated in real time.
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":1,"timestamp":"2026-08-03T12:00:00Z",'
        '"method":"POST","path":"/v1/chat/completions",'
        '"model":"gpt-4","status":200,"duration":1.234}\n\n',
      );
      expect(payloads, hasLength(1));
      expect(payloads.single['id'], 1);
    });

    test('treats comment lines (": heartbeat") as keep-alives', () {
      final parser = SseParser();
      final payloads = parser.feed(
        ': heartbeat\n'
        'data: {"id":2,"timestamp":"2026-08-03T12:00:01Z",'
        '"method":"POST","path":"/v1/chat/completions",'
        '"model":"gpt-4","status":200,"duration":0.567}\n\n',
      );
      expect(payloads, hasLength(1));
      expect(payloads.single['id'], 2);
    });

    test('emits multiple payloads in order', () {
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":1,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n'
        'data: {"id":2,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n'
        'data: {"id":3,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n',
      );
      expect(payloads.map((p) => p['id']), [1, 2, 3]);
    });

    test('joins multi-line data: fields with newlines', () {
      // The data field has internal newlines split across separate
      // `data:` lines. Per the SSE spec these are concatenated with
      // '\n' before dispatch. Here the joined value happens to be
      // valid JSON, so the parser should still emit a single frame.
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":4,"timestamp":"t",\n'
        'data: "method":"M","path":"P",\n'
        'data: "model":"m","status":200,"duration":1.0}\n\n',
      );
      expect(payloads, hasLength(1));
      expect(payloads.single['id'], 4);
    });

    test('carries incomplete trailing line into the next chunk', () {
      final parser = SseParser();
      // First chunk ends mid-line.
      final p1 = parser.feed('data: {"id":5,"tim');
      expect(p1, isEmpty);
      // Second chunk finishes the frame.
      final p2 = parser.feed(
        'estamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n',
      );
      expect(p2, hasLength(1));
      expect(p2.single['id'], 5);
    });

    test('skips unparseable data payloads without throwing', () {
      final parser = SseParser();
      final payloads = parser.feed('data: {not valid json\n\n');
      expect(payloads, isEmpty);
    });

    test('reset() drops any pending partial line', () {
      final parser = SseParser();
      parser.feed('data: {"id":6,"tim'); // partial
      parser.reset();
      // After reset, a new chunk starting with the continuation
      // would not be joined with the previous partial.
      final payloads = parser.feed(
        'estamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n',
      );
      expect(payloads, isEmpty);
    });

    test('dispatches a frame delivered with CRLF line endings — '
        'regression for "logs are not refreshing" on Windows', () {
      // The Go server (`fmt.Fprintln`) and dart:io HTTP reads can
      // deliver SSE frames with `\r\n` line endings. A previous
      // version of the parser split on `\n` only and saw each
      // blank-line terminator as `'\r'`, so frames accumulated in
      // the buffer and were never dispatched. The new parser
      // collapses CRLF up front so blank lines match again.
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":11,"timestamp":"2026-08-03T12:00:00Z",'
        '"method":"POST","path":"/v1/chat/completions",'
        '"model":"gpt-4","status":200,"duration":1.234}\r\n\r\n',
      );
      expect(payloads, hasLength(1));
      expect(payloads.single['id'], 11);
    });

    test('dispatches a frame delivered with bare CR line endings', () {
      // Per the SSE spec, CR alone is a valid line terminator. This
      // is rare in practice but the parser should still emit frames.
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":12,"timestamp":"2026-08-03T12:00:01Z",'
        '"method":"POST","path":"/v1/chat/completions",'
        '"model":"gpt-4","status":200,"duration":0.5}\r\r',
      );
      expect(payloads, hasLength(1));
      expect(payloads.single['id'], 12);
    });

    test('handles a stream that mixes LF, CRLF, and CR terminators', () {
      // Real-world servers are inconsistent about line endings.
      // Each event should still dispatch in order.
      final parser = SseParser();
      final payloads = parser.feed(
        'data: {"id":13,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\n\n'
        'data: {"id":14,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\r\n\r\n'
        'data: {"id":15,"timestamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\r\r',
      );
      expect(payloads.map((p) => p['id']), [13, 14, 15]);
    });

    test('carries partial line across a CRLF chunk boundary', () {
      // Regression guard: when a chunk boundary falls mid-line, the
      // unfinished data line must be deferred into the next call,
      // and the next chunk's CRLF line endings must close the frame
      // correctly. Equivalent to the existing LF-only partial-line
      // test (#4) but with CRLF terminators on chunk 2.
      final parser = SseParser();

      // First chunk: ends mid-data-line with no terminator — the
      // line stays in `_pendingLine` for chunk 2 to continue.
      final p1 = parser.feed('data: {"id":20,"tim');
      expect(p1, isEmpty);

      // Second chunk: completes the JSON and terminates the frame
      // using CRLF + a blank-line CRLF.
      final p2 = parser.feed(
        'estamp":"t","method":"M","path":"P",'
        '"model":"m","status":200,"duration":1.0}\r\n\r\n',
      );
      expect(p2, hasLength(1));
      expect(p2.single['id'], 20);
    });
  });
}

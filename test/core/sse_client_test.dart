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
  });
}

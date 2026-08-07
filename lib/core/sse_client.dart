import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, HttpClientResponse;
import 'dart:math' show Random;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/log_entry.dart';

/// Mutable SSE frame parser. Holds the partial-line buffer so the
/// caller can feed chunks as they arrive from the network and collect
/// any complete JSON payloads.
///
/// Extracted into its own class so the frame-parsing logic can be
/// unit tested without setting up a real `dart:io` HttpClient (which
/// has a wide surface area that is impractical to mock). The
/// SseClient delegates to this class from its stream listener.
///
/// The SSE spec (https://html.spec.whatwg.org/multipage/server-sent-events.html)
/// defines the following frame grammar:
///   - Lines starting with ':' are comments (often used as keep-alives).
///   - A line of the form `event: <name>` sets the event name; the name
///     is optional and defaults to "message".
///   - A line of the form `data: <value>` appends to the event payload.
///     Multiple consecutive `data:` lines are joined with '\n'.
///   - A blank line dispatches the current event (if any payload is set).
///
/// Tresor's `/api/logs/stream` sends only `data:` lines with no `event:`
/// line. A previous version of the parser required `event != null`
/// before dispatching, which silently dropped every log entry. The
/// current implementation dispatches on the blank-line delimiter as
/// long as any data was accumulated.
class SseParser {
  String _pendingLine = '';
  final StringBuffer _dataBuffer = StringBuffer();

  /// Feed one chunk of UTF-8 text from the SSE stream. Any complete
  /// JSON payloads (frames terminated by a blank line) are returned
  /// in order. The leftover partial line is carried into the next
  /// call to handle line boundaries that fall inside a chunk.
  List<Map<String, dynamic>> feed(String chunk) {
    final out = <Map<String, dynamic>>[];

    // Prepend leftover text from previous chunk to handle split lines.
    // The SSE spec permits LF, CRLF, or CR line terminators; Go's
    // `fmt.Fprintln` emits LF on Unix but CRLF on Windows, and raw
    // TCP reads from `dart:io HttpClient` can hand either to us
    // depending on the host. Collapse every recognized terminator
    // to plain LF so the existing split/parse logic (which only
    // knows about `\n`) just works. Per the SSE spec a `data:`
    // field cannot contain a raw CR or LF (lines are separated,
    // not embedded), so collapsing is safe.
    final text = (_pendingLine + chunk)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    _pendingLine = '';

    final parts = text.split('\n');
    // If the last element is non-empty, it's an incomplete line
    if (parts.last.isNotEmpty) {
      _pendingLine = parts.removeLast();
    }

    for (final rawLine in parts) {
      // Terminators were already collapsed to plain LF above; what
      // remains is exactly one logical line from the SSE frame.
      final line = rawLine;

      // Per the SSE spec, a leading ':' marks a comment line
      // (used by servers as keep-alive heartbeats). Ignore them.
      if (line.startsWith(':')) {
        continue;
      }
      if (line.isEmpty) {
        // Blank line ends the current event. Emit a frame whenever
        // we have any data — the SSE `event:` field is optional
        // (defaults to "message"), and Tresor's log stream sends
        // only `data:` lines, so requiring an `event:` field here
        // would silently drop every log entry.
        if (_dataBuffer.isNotEmpty) {
          try {
            final json =
                jsonDecode(_dataBuffer.toString()) as Map<String, dynamic>;
            out.add(json);
          } catch (_) {
            // Skip unparseable frames
          }
          _dataBuffer.clear();
        }
        continue;
      }
      if (line.startsWith('event:')) {
        // The `event:` field is part of the SSE spec but optional.
        // We don't dispatch on it (this stream only emits one type
        // of event), so just consume the line.
        continue;
      }
      if (line.startsWith('data:')) {
        // Per the SSE spec, a multi-line `data:` field is
        // represented as several consecutive `data:` lines whose
        // values are concatenated with newlines. Append a
        // newline between lines so JSON parsers can reassemble
        // multi-line strings correctly; for our single-line
        // payloads the trailing newline is harmless.
        if (_dataBuffer.isNotEmpty) {
          _dataBuffer.write('\n');
        }
        _dataBuffer.write(line.substring(5).trim());
      }
    }

    return out;
  }

  /// Reset the parser state. Called on disconnect/reconnect so a
  /// half-parsed frame from a previous connection doesn't bleed into
  /// the next one.
  void reset() {
    _pendingLine = '';
    _dataBuffer.clear();
  }
}

/// SSE parser for Tresor's log stream endpoint.
/// Uses dart:io HttpClient for true streaming (persistent connection).
class SseClient {
  final ApiClient _client;

  StreamController<LogEntry> _controller =
      StreamController<LogEntry>.broadcast();
  Timer? _reconnectTimer;
  bool _running = false;
  HttpClient? _httpClient;
  StreamSubscription<String>? _textSubscription;

  /// Parser state lives outside the stream listener so it can be
  /// reset on reconnect and so unit tests can exercise the same
  /// parsing code path as production.
  final SseParser _parser = SseParser();

  SseClient({required this._client});

  Stream<LogEntry> get stream => _controller.stream;

  /// Start the SSE connection. Emits [LogEntry] objects as they arrive.
  Future<void> connect() async {
    if (_running) return;
    _running = true;
    _connectWithBackoff();
  }

  void _connectWithBackoff([Duration backoff = Constants.sseMinBackoff]) {
    _reconnectTimer?.cancel();
    _textSubscription?.cancel();
    _parser.reset();

    final httpClient = HttpClient();
    _httpClient = httpClient;

    httpClient
        .getUrl(Uri.parse('${_client.baseUrl}${Constants.apiLogStream}'))
        .then((request) async {
          if (_client.token != null) {
            request.headers.set('Authorization', 'Bearer ${_client.token}');
          }
          request.headers.set('Accept', 'text/event-stream');
          request.headers.set('Cache-Control', 'no-cache');
          request.headers.set('Connection', 'keep-alive');

          // Use `request.close()` here, NOT `request.flush()`.
          // `HttpClientRequest` extends `IOSink`, whose `flush()`
          // returns `Future<this>` (the request itself) — not the
          // server's response. Calling `flush()` and treating the
          // result as `HttpClientResponse` causes a
          // `NoSuchMethodError: 'statusCode'` on every connect
          // attempt, which is silently caught by the `.catchError`
          // below and triggers an endless reconnect loop with no
          // log entries ever delivered to the UI.
          // `close()` is the correct way to finalize an SSE request
          // and obtain the response future.
          final response = await request.close();
          await _parseStream(response);
        })
        .catchError((e) {
          _httpClient?.close();
          _httpClient = null;
          if (_running) {
            _reconnectTimer = Timer(
              backoff,
              () => _connectWithBackoff(_nextBackoff(backoff)),
            );
          }
        });
  }

  Duration _nextBackoff(Duration current) {
    var next = Duration(
      milliseconds: current.inMilliseconds * 2 + Random().nextInt(1000),
    );
    if (next < Constants.sseMinBackoff) next = Constants.sseMinBackoff;
    if (next > Constants.sseMaxBackoff) next = Constants.sseMaxBackoff;
    return next;
  }

  /// Parse SSE frames from the streaming HTTP response.
  Future<void> _parseStream(HttpClientResponse response) async {
    if (response.statusCode != 200) {
      _httpClient?.close();
      _httpClient = null;
      if (_running) {
        _reconnectTimer = Timer(Constants.sseMinBackoff, () {
          _connectWithBackoff();
        });
      }
      return;
    }

    _textSubscription = response
        .transform(utf8.decoder)
        .listen(
          (chunk) {
            if (_controller.isClosed) return;
            for (final payload in _parser.feed(chunk)) {
              if (_controller.isClosed) return;
              // Defensively tolerate a single malformed entry.
              // The server occasionally emits placeholder entries
              // (debug / system messages) that lack fields like
              // `method`, `path`, `model`, or `duration`. Without
              // the try/catch here, one such frame aborts
              // `LogEntry.fromJson`, the exception escapes the
              // stream listener, and the entire SSE stream dies
              // — the user sees a frozen Logs tab that never
              // updates again. We swallow and continue so the
              // live stream stays alive even when individual
              // entries are incomplete.
              try {
                _controller.add(LogEntry.fromJson(payload));
              } catch (_) {
                // Skip this entry; let the stream keep flowing.
              }
            }
          },
          onDone: () {
            _textSubscription = null;
            _parser.reset();
            _httpClient?.close();
            _httpClient = null;
            if (_running && !_controller.isClosed) {
              _reconnectTimer = Timer(Constants.sseMinBackoff, () {
                _connectWithBackoff();
              });
            }
          },
          onError: (e) {
            _textSubscription = null;
            _parser.reset();
            _httpClient?.close();
            _httpClient = null;
            if (_running) {
              _reconnectTimer = Timer(Constants.sseMinBackoff, () {
                _connectWithBackoff();
              });
            }
          },
          cancelOnError: true,
        );
  }

  /// Disconnect and clean up resources.
  void disconnect() {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _textSubscription?.cancel();
    _textSubscription = null;
    _httpClient?.close();
    _httpClient = null;
    _controller.close();
    _controller = StreamController<LogEntry>.broadcast();
    _parser.reset();
  }
}

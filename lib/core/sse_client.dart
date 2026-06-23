import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, HttpClientResponse;
import 'dart:math' show Random;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/log_entry.dart';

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
  String _pendingLine = '';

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
    _pendingLine = '';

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

          final response = await request.flush();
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

    final StringBuffer dataBuffer = StringBuffer();
    String? event;

    _textSubscription = response
        .transform(utf8.decoder)
        .listen(
          (chunk) {
            if (_controller.isClosed) return;

            // Prepend leftover text from previous chunk to handle split lines
            final text = _pendingLine + chunk;
            _pendingLine = '';

            final parts = text.split('\n');
            // If the last element is non-empty, it's an incomplete line
            if (parts.last.isNotEmpty) {
              _pendingLine = parts.removeLast();
            }

            for (final line in parts) {
              if (line.isEmpty) {
                if (dataBuffer.isNotEmpty && event != null) {
                  try {
                    final json =
                        jsonDecode(dataBuffer.toString())
                            as Map<String, dynamic>;
                    if (!_controller.isClosed) {
                      _controller.add(LogEntry.fromJson(json));
                    }
                  } catch (_) {
                    // Skip unparseable frames
                  }
                  dataBuffer.clear();
                  event = null;
                }
              } else if (line.startsWith('event:')) {
                event = line.substring(6).trim();
              } else if (line.startsWith('data:')) {
                dataBuffer.write(line.substring(5).trim());
              }
            }
          },
          onDone: () {
            _textSubscription = null;
            _pendingLine = '';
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
            _pendingLine = '';
            _httpClient?.close();
            _httpClient = null;
            if (_running) {
              _reconnectTimer = Timer(Constants.sseMinBackoff, () {
                _connectWithBackoff();
              });
            }
          },
        );
  }

  /// Disconnect and clean up resources.
  void disconnect() {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _textSubscription?.cancel();
    _textSubscription = null;
    _pendingLine = '';
    _httpClient?.close();
    _httpClient = null;
    _controller.close();
    _controller = StreamController<LogEntry>.broadcast();
  }
}

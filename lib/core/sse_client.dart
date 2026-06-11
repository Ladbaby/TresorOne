import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/log_entry.dart';

/// SSE parser for Tresor's log stream endpoint.
/// Uses the `http` package to open a long-lived GET connection.
class SseClient {
  final ApiClient _client;
  final String? _token;

  StreamController<LogEntry> _controller =
      StreamController<LogEntry>.broadcast();
  Timer? _reconnectTimer;
  bool _running = false;

  SseClient({required ApiClient client, String? token})
    : _client = client,
      _token = token ?? client.token;

  Stream<LogEntry> get stream => _controller.stream;

  /// Start the SSE connection. Emits [LogEntry] objects as they arrive.
  Future<void> connect() async {
    if (_running) return;
    _running = true;
    _connectWithBackoff();
  }

  void _connectWithBackoff([Duration backoff = Constants.sseMinBackoff]) {
    _reconnectTimer?.cancel();

    _client
        .get(Constants.apiLogStream, queryParameters: {'token': _token ?? ''})
        .then((response) {
          if (response.statusCode == 200) {
            _parseStream(response);
          } else {
            if (_running) {
              _reconnectTimer = Timer(
                backoff,
                () => _connectWithBackoff(_nextBackoff(backoff)),
              );
            }
          }
        })
        .catchError((e) {
          if (_running) {
            _reconnectTimer = Timer(
              backoff,
              () => _connectWithBackoff(_nextBackoff(backoff)),
            );
          }
        });
  }

  Duration _nextBackoff(Duration current) {
    var next = Duration(milliseconds: current.inMilliseconds * 3);
    if (next < Constants.sseMinBackoff) next = Constants.sseMinBackoff;
    if (next > Constants.sseMaxBackoff) next = Constants.sseMaxBackoff;
    return next;
  }

  /// Parse SSE frames from the HTTP response stream.
  void _parseStream(http.Response response) {
    try {
      // SSE frames are delimited by empty lines.
      final body = response.body;
      final lines = body.split('\n');
      String? event;
      final StringBuffer dataBuffer = StringBuffer();

      for (final line in lines) {
        if (line.isEmpty) {
          // End of frame
          if (dataBuffer.isNotEmpty && event != null) {
            try {
              final json =
                  jsonDecode(dataBuffer.toString()) as Map<String, dynamic>;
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
    } catch (_) {
      // Connection error — will reconnect
    }

    // Keep listening for more data
    if (_running && !_controller.isClosed) {
      // The http package doesn't support streaming responses well,
      // so we poll with a long timeout. For a production app, use
      // http.ByteStream or a dedicated SSE package.
      _reconnectTimer = Timer(Constants.sseMinBackoff, () {
        if (_running) _connectWithBackoff();
      });
    }
  }

  /// Disconnect and clean up resources.
  void disconnect() {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _controller.close();
    _controller = StreamController<LogEntry>.broadcast();
  }
}

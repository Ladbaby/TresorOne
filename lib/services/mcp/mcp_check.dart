/// Whether a server actually answers, found the only way that tells: by
/// connecting to it the way an agent would.
///
/// A stdio server is started, asked to `initialize` and to list its tools, and
/// ended. A URL server is asked the same over HTTP (streamable HTTP or a plain
/// SSE stream). Nothing is written anywhere; the result lives in memory for the
/// session.
///
/// Ported from magpie's `internal/library/mcp_check.go`, trimmed to what a
/// client that only writes config files needs: no WSL re-checks, no sign-in
/// probes, no browser heuristics.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/mcp_server.dart';

/// What a check found.
enum McpCheckState { ok, auth, error }

/// One tool a server listed.
class McpToolInfo {
  final String name;
  final String description;

  const McpToolInfo({required this.name, required this.description});
}

/// What checking one server found.
class McpCheckResult {
  final McpCheckState state;

  /// How many tools the server has, counting every one even past the list cap.
  final int tools;

  /// The first tools it listed, for the page to show.
  final List<McpToolInfo> toolList;

  /// The kind of failure, for the page to put in its own words: `notfound`,
  /// `start`, `exited`, `timeout`, `http`, `refused`, `unreachable`,
  /// `protocol`, `auth`, `novar`.
  final String? why;

  /// The exit code, or the HTTP status.
  final int? code;

  /// The last line it wrote to stderr, or the error's text.
  final String? detail;

  /// When it was checked.
  final DateTime at;

  const McpCheckResult({
    required this.state,
    this.tools = 0,
    this.toolList = const [],
    this.why,
    this.code,
    this.detail,
    required this.at,
  });

  factory McpCheckResult.ok({
    int tools = 0,
    List<McpToolInfo> toolList = const [],
  }) => McpCheckResult(
    state: McpCheckState.ok,
    tools: tools,
    toolList: toolList,
    at: DateTime.now(),
  );

  factory McpCheckResult.error(String why, {int? code, String? detail}) =>
      McpCheckResult(
        state: McpCheckState.error,
        why: why,
        code: code,
        detail: detail,
        at: DateTime.now(),
      );
}

/// The most tool names a check keeps. The count is still exact.
const int maxMcpToolList = 50;

/// How long one step (`initialize`, `tools/list`) may take. Magpie's own
/// budgets: a command runs on this machine, a URL may be slow to answer.
const Duration stdioStepBudget = Duration(seconds: 30);
const Duration remoteStepBudget = Duration(seconds: 60);

/// The MCP protocol version this client speaks.
const String mcpProtocolVersion = '2024-11-05';

/// Checks one server, returning what it found.
///
/// Never throws: every failure becomes an [McpCheckResult] with a `why`.
Future<McpCheckResult> checkMcpServer(
  McpServer server, {
  Map<String, String> hostEnv = const {},
}) async {
  final missing = _missingVars(server, hostEnv);
  if (missing.isNotEmpty) {
    return McpCheckResult.error('novar', detail: missing.join(', '));
  }
  if (server.isRemote) return _checkRemote(server);
  return _checkStdio(server, hostEnv);
}

/// The `$NAME` variables a server's command, args or env reference that this
/// machine does not have. Magpie fails the check on these rather than spawning
/// a server with an empty value.
List<String> _missingVars(McpServer server, Map<String, String> hostEnv) {
  final names = <String>{};
  final pattern = RegExp(
    r'\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)',
  );
  void scan(String text) {
    for (final m in pattern.allMatches(text)) {
      final name = m.group(1) ?? m.group(2);
      if (name != null && name.isNotEmpty) names.add(name);
    }
  }

  scan(server.command);
  server.args.forEach(scan);
  server.env.values.forEach(scan);
  return names.where((n) => !hostEnv.containsKey(n)).toList()..sort();
}

// ============================================================================
// stdio
// ============================================================================

Future<McpCheckResult> _checkStdio(
  McpServer server,
  Map<String, String> hostEnv,
) async {
  final Process process;
  try {
    process = await Process.start(
      _expandVars(server.command, hostEnv),
      [for (final a in server.args) _expandVars(a, hostEnv)],
      environment: {
        ...hostEnv,
        for (final e in server.env.entries)
          e.key: _expandVars(e.value, hostEnv),
      },
      runInShell:
          server.command.endsWith('.cmd') || server.command.endsWith('.bat'),
    );
  } on ProcessException catch (e) {
    return McpCheckResult.error(
      e.errorCode == 2 ? 'notfound' : 'start',
      detail: e.message,
    );
  } on Object catch (e) {
    return McpCheckResult.error('start', detail: '$e');
  }

  final stderrLines = <String>[];
  final stderrSub = process.stderr
      .transform(const SystemEncoding().decoder)
      .transform(const LineSplitter())
      .listen((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        stderrLines.add(trimmed);
        if (stderrLines.length > 5) stderrLines.removeAt(0);
      });

  final client = _StdioClient(process);
  try {
    return await _stdioHandshake(
      client,
      () => stderrLines.isEmpty ? null : stderrLines.last,
    );
  } finally {
    client.close();
    await stderrSub.cancel();
    try {
      process.kill();
    } on Object {
      // Already gone.
    }
    unawaited(process.exitCode.then((_) {}, onError: (_) {}));
  }
}

Future<McpCheckResult> _stdioHandshake(
  _StdioClient client,
  String? Function() lastStderr,
) async {
  final init = await client.request(
    'initialize',
    params: {
      'protocolVersion': mcpProtocolVersion,
      'capabilities': <String, Object?>{},
      'clientInfo': {'name': 'TresorOne', 'version': '1'},
    },
  );
  if (init == null) {
    if (client.exited) {
      return McpCheckResult.error(
        'exited',
        code: client.exitCode,
        detail: lastStderr(),
      );
    }
    return McpCheckResult.error('timeout', detail: lastStderr());
  }
  if (init['error'] != null) {
    return McpCheckResult.error('protocol', detail: '${init['error']}');
  }

  client.notify('notifications/initialized');

  final tools = <McpToolInfo>[];
  var total = 0;
  String? cursor;
  for (var page = 0; page < 20; page++) {
    final list = await client.request(
      'tools/list',
      params: {'cursor': ?cursor},
    );
    if (list == null) {
      // A server that initialized but did not list tools still counts as a
      // working server; the page then shows no tool count.
      if (page == 0 && tools.isEmpty) return McpCheckResult.ok();
      break;
    }
    if (list['error'] != null) {
      if (page == 0 && tools.isEmpty) return McpCheckResult.ok();
      break;
    }
    final result = list['result'];
    final rawTools = result is Map ? result['tools'] : null;
    if (rawTools is List) {
      total += rawTools.length;
      for (final t in rawTools) {
        if (t is! Map) continue;
        if (tools.length >= maxMcpToolList) continue;
        tools.add(
          McpToolInfo(
            name: '${t['name'] ?? ''}',
            description: '${t['description'] ?? ''}',
          ),
        );
      }
    }
    final next = result is Map ? result['nextCursor'] : null;
    if (next is! String || next.isEmpty) break;
    cursor = next;
  }
  return McpCheckResult.ok(tools: total, toolList: tools);
}

/// A newline-delimited JSON-RPC client over a child process's stdio.
class _StdioClient {
  final Process process;
  final _queue = _MessageQueue();
  int _nextId = 1;
  bool exited = false;
  int? exitCode;

  _StdioClient(this.process) {
    process.stdout
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            final message = _parseMessage(line.trim());
            if (message != null) _queue.add(message);
          },
          onError: (_) {},
          onDone: _queue.close,
        );
    unawaited(
      process.exitCode.then((code) {
        exited = true;
        exitCode = code;
        _queue.close();
      }, onError: (_) {}),
    );
  }

  /// Sends [method] and waits for the response with its id, or null on timeout.
  Future<Map<String, Object?>?> request(
    String method, {
    Map<String, Object?>? params,
    Duration timeout = stdioStepBudget,
  }) async {
    final id = _nextId++;
    _send({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': ?params});
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) return null;
      final message = await _queue.next(remaining);
      if (message == null) return null;
      if (message['id'] == id) return message;
    }
  }

  void notify(String method, {Map<String, Object?>? params}) {
    _send({'jsonrpc': '2.0', 'method': method, 'params': ?params});
  }

  void _send(Map<String, Object?> message) {
    try {
      process.stdin.writeln(jsonEncode(message));
    } on Object {
      // Broken pipe: the read side reports the exit.
    }
  }

  void close() {
    try {
      process.stdin.close();
    } on Object {
      // Already closed.
    }
  }
}

Map<String, Object?>? _parseMessage(String line) {
  if (line.isEmpty) return null;
  try {
    final decoded = jsonDecode(line);
    if (decoded is Map) {
      return {for (final e in decoded.entries) '${e.key}': e.value};
    }
  } on FormatException {
    // A server that prints a banner on stdout: skip it.
  }
  return null;
}

/// A minimal async message queue, so `request` can pull one message at a time
/// and time out waiting for the rest.
class _MessageQueue {
  final _buffer = <Map<String, Object?>>[];
  final _waiters = <Completer<Map<String, Object?>?>>[];
  bool _closed = false;

  void add(Map<String, Object?> message) {
    final waiter = _waiters.isEmpty ? null : _waiters.removeAt(0);
    if (waiter != null) {
      waiter.complete(message);
    } else {
      _buffer.add(message);
    }
  }

  void close() {
    _closed = true;
    for (final w in _waiters) {
      w.complete(null);
    }
    _waiters.clear();
  }

  Future<Map<String, Object?>?> next(Duration timeout) async {
    if (_buffer.isNotEmpty) return _buffer.removeAt(0);
    if (_closed) return null;
    final completer = Completer<Map<String, Object?>?>();
    _waiters.add(completer);
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _waiters.remove(completer);
        return null;
      },
    );
  }
}

// ============================================================================
// HTTP / SSE
// ============================================================================

Future<McpCheckResult> _checkRemote(McpServer server) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final init = await _rpcPost(
      client,
      server,
      id: 1,
      method: 'initialize',
      params: {
        'protocolVersion': mcpProtocolVersion,
        'capabilities': <String, Object?>{},
        'clientInfo': {'name': 'TresorOne', 'version': '1'},
      },
    );
    if (init.failure != null) return init.failure!;

    final tools = <McpToolInfo>[];
    var total = 0;
    String? cursor;
    for (var page = 0; page < 20; page++) {
      final list = await _rpcPost(
        client,
        server,
        id: 2 + page,
        method: 'tools/list',
        params: {'cursor': ?cursor},
        sessionId: init.sessionId,
      );
      if (list.result == null) {
        if (page == 0 && tools.isEmpty) return McpCheckResult.ok();
        break;
      }
      final rawTools = list.result!['tools'];
      if (rawTools is List) {
        total += rawTools.length;
        for (final t in rawTools) {
          if (t is! Map) continue;
          if (tools.length >= maxMcpToolList) continue;
          tools.add(
            McpToolInfo(
              name: '${t['name'] ?? ''}',
              description: '${t['description'] ?? ''}',
            ),
          );
        }
      }
      final next = list.result!['nextCursor'];
      if (next is! String || next.isEmpty) break;
      cursor = next;
    }

    return McpCheckResult.ok(tools: total, toolList: tools);
  } finally {
    client.close(force: true);
  }
}

/// The outcome of one JSON-RPC POST: either a [result] or a [failure].
class _RpcOutcome {
  final Map<String, Object?>? result;
  final McpCheckResult? failure;
  final String? sessionId;

  const _RpcOutcome({this.result, this.failure, this.sessionId});
}

Future<_RpcOutcome> _rpcPost(
  HttpClient client,
  McpServer server, {
  required int id,
  required String method,
  Map<String, Object?>? params,
  String? sessionId,
}) async {
  final uri = Uri.tryParse(server.url);
  if (uri == null) {
    return _RpcOutcome(
      failure: McpCheckResult.error('unreachable', detail: server.url),
    );
  }
  final body = jsonEncode({
    'jsonrpc': '2.0',
    'id': id,
    'method': method,
    'params': ?params,
  });

  try {
    final request = await client.postUrl(uri).timeout(remoteStepBudget);
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/json, text/event-stream',
    );
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    if (sessionId != null && sessionId.isNotEmpty) {
      request.headers.set('mcp-session-id', sessionId);
    }
    for (final h in server.headers.entries) {
      request.headers.set(h.key, h.value);
    }
    request.write(body);
    final response = await request.close().timeout(remoteStepBudget);
    final text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(remoteStepBudget);
    final status = response.statusCode;
    final responseSession = response.headers.value('mcp-session-id');

    if (status == 401 || status == 403) {
      return _RpcOutcome(failure: McpCheckResult.error('auth', code: status));
    }
    if (status < 200 || status >= 300) {
      return _RpcOutcome(
        failure: McpCheckResult.error(
          'http',
          code: status,
          detail: _firstLine(text),
        ),
      );
    }

    for (final m in _messagesOf(text)) {
      if (m['id'] != id) continue;
      if (m['error'] != null) {
        return _RpcOutcome(
          failure: McpCheckResult.error('protocol', detail: '${m['error']}'),
        );
      }
      final result = m['result'];
      return _RpcOutcome(
        result: result is Map
            ? {for (final e in result.entries) '${e.key}': e.value}
            : <String, Object?>{},
        sessionId: responseSession,
      );
    }

    // No matching response. For `initialize` that is a broken handshake; for a
    // later call it just means nothing was listed.
    if (method == 'initialize') {
      return _RpcOutcome(
        failure: McpCheckResult.error('protocol', detail: _firstLine(text)),
      );
    }
    return const _RpcOutcome(result: null);
  } on TimeoutException {
    return _RpcOutcome(failure: McpCheckResult.error('timeout'));
  } on SocketException catch (e) {
    return _RpcOutcome(
      failure: McpCheckResult.error('unreachable', detail: e.message),
    );
  } on HandshakeException catch (e) {
    return _RpcOutcome(
      failure: McpCheckResult.error('refused', detail: e.message),
    );
  } on HttpException catch (e) {
    return _RpcOutcome(
      failure: McpCheckResult.error('protocol', detail: e.message),
    );
  } on Object catch (e) {
    return _RpcOutcome(
      failure: McpCheckResult.error('unreachable', detail: '$e'),
    );
  }
}

/// Every JSON-RPC message in a response body: either one JSON document, or the
/// `data:` lines of an SSE stream.
List<Map<String, Object?>> _messagesOf(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const [];
  final out = <Map<String, Object?>>[];
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        out.add({for (final e in decoded.entries) '${e.key}': e.value});
      } else if (decoded is List) {
        for (final e in decoded) {
          if (e is Map) {
            out.add({for (final m in e.entries) '${m.key}': m.value});
          }
        }
      }
      if (out.isNotEmpty) return out;
    } on FormatException {
      // Not JSON; fall through to SSE scanning.
    }
  }
  for (final line in const LineSplitter().convert(text)) {
    final t = line.trim();
    if (!t.startsWith('data:')) continue;
    final message = _parseMessage(t.substring(5).trim());
    if (message != null) out.add(message);
  }
  return out;
}

String? _firstLine(String text) {
  for (final line in const LineSplitter().convert(text)) {
    final t = line.trim();
    if (t.isNotEmpty) return t.length > 200 ? '${t.substring(0, 200)}…' : t;
  }
  return null;
}

/// Expands `$NAME` in [value] from [env], leaving unknown names as they are
/// (the missing-var check already refused those).
String _expandVars(String value, Map<String, String> env) {
  return value.replaceAllMapped(
    RegExp(r'\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)'),
    (m) {
      final name = m.group(1) ?? m.group(2)!;
      return env[name] ?? m.group(0)!;
    },
  );
}

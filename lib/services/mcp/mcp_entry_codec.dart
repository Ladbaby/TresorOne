/// One MCP server as one agent's config file spells it.
///
/// Pure functions: no I/O, no file formats beyond a plain JSON map (the Codex
/// TOML table is assembled by the config writer from the same key/value pairs).
/// This is the port of magpie's `mcpFile.encode` and `mcpFile.decode` in
/// `internal/library/mcp.go`, trimmed to the transports we support and to the
/// agents in [defaultMcpTargets].
///
/// **Coercion is deliberate.** Magpie reads a user's file leniently — `args` may
/// arrive as a list or a single string, an entry with a `url` is remote and one
/// with a `command` is local, `type: sse` or `transport: sse` names SSE — and
/// finding an existing server has to read the user's file the same way its
/// agent will. Do not tighten these into strict casts.
library;

import '../../models/mcp_server.dart';
import 'mcp_targets.dart';

/// The object a format keeps its servers under, in a JSON file.
///
/// Throws for [McpFileFormat.codex], whose servers are TOML tables rather than
/// a JSON object.
String mcpContainerKey(McpFileFormat format) {
  switch (format) {
    case McpFileFormat.codex:
      throw ArgumentError('codex keeps its servers in TOML tables');
    case McpFileFormat.opencode:
    case McpFileFormat.crush:
      return 'mcp';
    case McpFileFormat.zed:
      return 'context_servers';
    default:
      return 'mcpServers';
  }
}

/// The entry [server] becomes in [format]'s file, as an ordered JSON map.
///
/// Returns null for [McpFileFormat.codex], which is written as a TOML table by
/// [codexTableEntries] instead.
Map<String, Object?>? encodeMcpEntry(McpFileFormat format, McpServer server) {
  if (format == McpFileFormat.codex) return null;
  final remote = server.isRemote;

  Map<String, Object?> withOptional(
    Map<String, Object?> base, {
    Map<String, String> headers = const {},
    Map<String, String> env = const {},
    List<String> args = const [],
  }) => {
    ...base,
    if (args.isNotEmpty) 'args': args,
    if (env.isNotEmpty) 'env': env,
    if (headers.isNotEmpty) 'headers': headers,
  };

  switch (format) {
    case McpFileFormat.claude:
    case McpFileFormat.crush:
      if (remote) {
        return withOptional({
          'type': server.transport.wire,
          'url': server.url,
        }, headers: server.headers);
      }
      return {
        'type': 'stdio',
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
      };
    case McpFileFormat.gemini:
      if (server.transport == McpTransport.http) {
        return withOptional({'httpUrl': server.url}, headers: server.headers);
      }
      if (server.transport == McpTransport.sse) {
        return withOptional({'url': server.url}, headers: server.headers);
      }
      return {
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
      };
    case McpFileFormat.qwen:
      // Qwen Code reads a bare `url` as SSE (0.28/0.29) or nothing (1.0), so
      // `type: sse` is named and `httpUrl` carries streamable HTTP — magpie
      // does the same.
      if (server.transport == McpTransport.http) {
        return withOptional({'httpUrl': server.url}, headers: server.headers);
      }
      if (server.transport == McpTransport.sse) {
        return withOptional({
          'type': 'sse',
          'url': server.url,
        }, headers: server.headers);
      }
      return {
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
      };
    case McpFileFormat.opencode:
      if (remote) {
        return withOptional({
          'type': 'remote',
          'url': server.url,
        }, headers: server.headers)..['enabled'] = true;
      }
      return {
        'type': 'local',
        'command': [server.command, ...server.args],
        if (server.env.isNotEmpty) 'environment': server.env,
        'enabled': true,
      };
    case McpFileFormat.cursor:
    case McpFileFormat.zed:
    case McpFileFormat.piNative:
      if (remote) {
        return withOptional({'url': server.url}, headers: server.headers);
      }
      return {
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
      };
    case McpFileFormat.copilot:
      if (remote) {
        return withOptional({
          'type': server.transport.wire,
          'url': server.url,
        }, headers: server.headers)..['tools'] = ['*'];
      }
      return {
        'type': 'local',
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
        'tools': ['*'],
      };
    case McpFileFormat.kimi:
      if (remote) {
        return withOptional({
          'url': server.url,
          'transport': server.transport.wire,
        }, headers: server.headers);
      }
      return {
        'command': server.command,
        'args': server.args,
        if (server.env.isNotEmpty) 'env': server.env,
      };
    case McpFileFormat.cline:
      if (remote) {
        return {
          'transport': {
            'type': server.transport == McpTransport.sse
                ? 'sse'
                : 'streamableHttp',
            'url': server.url,
            if (server.headers.isNotEmpty) 'headers': server.headers,
          },
        };
      }
      return {
        'transport': {
          'type': 'stdio',
          'command': server.command,
          'args': server.args,
          if (server.env.isNotEmpty) 'env': server.env,
        },
      };
    case McpFileFormat.codex:
      return null;
  }
}

/// The `[mcp_servers.<name>]` body for [server], as `(key, rawTomlLiteral)`.
///
/// Values are already TOML literals, ready for `setTomlBlock`. Codex's remote
/// shape is `url` + `http_headers`; a stdio one is `command` + `args` + `env`.
List<(String, String)> codexTableEntries(McpServer server) {
  String quote(String value) => _tomlString(value);

  if (server.isRemote) {
    return [
      ('url', quote(server.url)),
      if (server.headers.isNotEmpty)
        ('http_headers', _tomlInlineTable(server.headers)),
    ];
  }
  return [
    ('command', quote(server.command)),
    ('args', _tomlArray(server.args)),
    if (server.env.isNotEmpty) ('env', _tomlInlineTable(server.env)),
  ];
}

/// Reads one entry the user's file has, as the format spells it.
///
/// Returns null when the entry is not a server this app could hold (no address
/// at all, an unreadable type). [name] is the key the entry was found under.
McpServer? decodeMcpEntry(
  McpFileFormat format,
  String name,
  Map<String, Object?> raw,
) {
  String str(String key) {
    final v = raw[key];
    return v is String ? v : (v == null ? '' : '$v');
  }

  List<String> list(String key) {
    final v = raw[key];
    if (v is List) return [for (final e in v) '$e'];
    if (v is String && v.isNotEmpty) return [v];
    return const [];
  }

  Map<String, String> map(String key) {
    final v = raw[key];
    if (v is! Map) return const {};
    return {for (final e in v.entries) '${e.key}': '${e.value}'};
  }

  McpServer remote(String transport, String url, Map<String, String> headers) =>
      McpServer(
        name: name,
        transport: McpTransport.parse(transport),
        url: url,
        headers: headers,
      );

  McpServer local(String command, List<String> args, Map<String, String> env) =>
      McpServer(
        name: name,
        transport: McpTransport.stdio,
        command: command,
        args: args,
        env: env,
      );

  final McpServer out;
  switch (format) {
    case McpFileFormat.opencode:
      if (str('type') == 'remote') {
        out = remote('http', str('url'), map('headers'));
      } else {
        final command = list('command');
        if (command.isEmpty) return null;
        out = local(
          command.first,
          command.sublist(1),
          map('environment').isNotEmpty ? map('environment') : map('env'),
        );
      }
    case McpFileFormat.gemini:
      final httpUrl = str('httpUrl');
      if (httpUrl.isNotEmpty) {
        out = remote('http', httpUrl, map('headers'));
      } else if (str('url').isNotEmpty) {
        // Gemini CLI's bare `url` is SSE; Qwen's may name `type: http`.
        final type = str('type');
        out = remote(
          type == 'http' ? 'http' : 'sse',
          str('url'),
          map('headers'),
        );
      } else {
        out = local(str('command'), list('args'), map('env'));
      }
    case McpFileFormat.qwen:
      final httpUrl = str('httpUrl');
      if (httpUrl.isNotEmpty) {
        out = remote('http', httpUrl, map('headers'));
      } else if (str('url').isNotEmpty) {
        out = remote(
          str('type') == 'http' ? 'http' : 'sse',
          str('url'),
          map('headers'),
        );
      } else {
        out = local(str('command'), list('args'), map('env'));
      }
    case McpFileFormat.kimi:
      if (str('url').isNotEmpty) {
        out = remote(
          str('transport') == 'sse' ? 'sse' : 'http',
          str('url'),
          map('headers'),
        );
      } else {
        out = local(str('command'), list('args'), map('env'));
      }
    case McpFileFormat.cline:
      final transport = raw['transport'];
      if (transport is! Map) return null;
      final t = {for (final e in transport.entries) '${e.key}': e.value};
      final type = t['type'];
      if (type == 'stdio' || type == null) {
        final cmd = t['command'];
        out = local(
          cmd is String ? cmd : '',
          t['args'] is List
              ? [for (final a in t['args'] as List) '$a']
              : const [],
          t['env'] is Map
              ? {
                  for (final e in (t['env'] as Map).entries)
                    '${e.key}': '${e.value}',
                }
              : const {},
        );
        if (out.command.isEmpty) return null;
      } else {
        out = remote(
          type == 'sse' ? 'sse' : 'http',
          t['url'] is String ? t['url'] as String : '',
          t['headers'] is Map
              ? {
                  for (final e in (t['headers'] as Map).entries)
                    '${e.key}': '${e.value}',
                }
              : const {},
        );
      }
    case McpFileFormat.claude:
    case McpFileFormat.crush:
    case McpFileFormat.cursor:
    case McpFileFormat.copilot:
    case McpFileFormat.zed:
    case McpFileFormat.piNative:
    case McpFileFormat.codex:
      // An entry with a `url` is remote, whatever the type says; a `type` of
      // `sse` names SSE, everything else is streamable HTTP. This is magpie's
      // catch-all branch (Claude Code, Cursor, Copilot, Crush, Zed, Codex, Pi).
      final url = str('url');
      final type = str('type');
      if (url.isNotEmpty) {
        out = remote(type == 'sse' ? 'sse' : 'http', url, map('headers'));
      } else {
        out = local(
          str('command'),
          list('args'),
          map('env').isNotEmpty ? map('env') : map('environment'),
        );
      }
  }

  if (out.transport == McpTransport.stdio && out.command.isEmpty) return null;
  if (out.isRemote && out.url.isEmpty) return null;
  return out;
}

/// TOML-aware variants for Codex's `config.toml`, where a key may arrive as a
/// single string (from a hand-written file) rather than a list.
Map<String, Object?> codexEntryFromTable(
  String name,
  Map<String, Object?> table,
) {
  final out = <String, Object?>{...table};
  // Codex spells the headers `http_headers`; the shared decoder reads `headers`.
  if (out['http_headers'] is Map && out['headers'] == null) {
    out['headers'] = out['http_headers'];
  }
  if (out['args'] is String) out['args'] = [out['args']];
  return {'name': name, ...out};
}

String _tomlString(String value) {
  final escaped = value
      .replaceAll('\\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t');
  return '"$escaped"';
}

String _tomlArray(List<String> values) =>
    '[${values.map(_tomlString).join(', ')}]';

String _tomlInlineTable(Map<String, String> entries) {
  final body = entries.entries
      .map((e) => '${_tomlKey(e.key)} = ${_tomlString(e.value)}')
      .join(', ');
  return '{$body}';
}

String _tomlKey(String key) {
  if (RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(key)) return key;
  return _tomlString(key);
}

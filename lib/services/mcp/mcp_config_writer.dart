/// Writes one MCP server into one agent's config file, and takes it out again.
///
/// **Never re-serialize a user's config.** Every format here is edited by the
/// existing line-splice trios in `lib/services/config_edit/`: `setJsonPath` /
/// `removeJsonPath` for JSON and JSONC (comments, key order and indentation
/// elsewhere survive byte-for-byte), `setTomlBlock` / `removeTomlBlock` for
/// Codex's `config.toml`. Reading is the tolerant side — `readJsonPath` for
/// JSON, `scanToml` for TOML — because finding a server has to see the file the
/// way its agent does, not as we would have written it.
library;

import 'dart:convert';

import '../../models/mcp_server.dart';
import '../config_edit/json_edit.dart';
import '../config_edit/json_splice.dart';
import '../config_edit/toml_edit.dart';
import 'mcp_entry_codec.dart';
import 'mcp_targets.dart';

/// The new text of [format]'s file with [server]'s entry written.
///
/// Throws [JsonParseException] / [TomlEditException] when the document cannot
/// be scanned — the caller must not write the file then.
String putMcpEntry(String text, McpFileFormat format, McpServer server) {
  if (format == McpFileFormat.codex) {
    return setTomlBlock(
      text,
      TomlBlockValue(
        segments: ['mcp_servers', server.name],
        entries: codexTableEntries(server),
      ),
      // An MCP server's table is named by its header, and can appear only
      // once: no identity key inside the body to match on.
      replacePlainTable: true,
    );
  }
  final container = mcpContainerKey(format);
  final entry = encodeMcpEntry(format, server)!;
  return setJsonPath(text, [container, server.name], entry);
}

/// The new text with [name]'s entry removed. Returns [text] unchanged when the
/// entry is not there.
String removeMcpEntry(String text, McpFileFormat format, String name) {
  if (format == McpFileFormat.codex) {
    return removeTomlBlock(text, 'mcp_servers.$name', null, null);
  }
  final container = mcpContainerKey(format);
  return removeJsonPath(text, [container, name]);
}

/// Every server [format]'s file holds, keyed by name.
///
/// A file that cannot be read (malformed JSON, a TOML construct the scanner
/// refuses) yields an empty map: the page then shows no found servers rather
/// than failing to open.
Map<String, McpServer> readMcpEntries(String text, McpFileFormat format) {
  if (text.trim().isEmpty) return const {};
  if (format == McpFileFormat.codex) return _readCodexEntries(text);

  final container = mcpContainerKey(format);
  final Object? raw;
  try {
    raw = readJsonPath(text, [container]);
  } on JsonParseException {
    return const {};
  }
  if (raw is! Map) return const {};
  final out = <String, McpServer>{};
  for (final e in raw.entries) {
    final name = '${e.key}';
    final value = e.value;
    if (value is! Map) continue;
    final decoded = decodeMcpEntry(format, name, {
      for (final f in value.entries) '${f.key}': f.value,
    });
    if (decoded != null) out[name] = decoded;
  }
  return out;
}

/// Codex's servers are `[mcp_servers.<name>]` tables, so reading them means
/// walking the scan: every entry whose table is `mcp_servers.<name>` belongs to
/// that server, and a bare `[mcp_servers]` table's scalars do not.
Map<String, McpServer> _readCodexEntries(String text) {
  final Map<String, Object?> tables;
  try {
    final scanned = scanToml(text);
    tables = <String, Object?>{};
    for (final entry in scanned.entries) {
      final dot = entry.table.indexOf('.');
      if (dot < 0) continue;
      if (entry.table.substring(0, dot) != 'mcp_servers') continue;
      final server = entry.table.substring(dot + 1);
      if (server.isEmpty || server.contains('.')) continue;
      final raw = text.substring(entry.valueStart, entry.valueEnd).trim();
      final body =
          (tables[server] ??= <String, Object?>{}) as Map<String, Object?>;
      body[entry.key] = _decodeTomlScalarOrList(raw);
    }
  } on TomlEditException {
    return const {};
  }

  final out = <String, McpServer>{};
  for (final e in tables.entries) {
    final body = e.value;
    if (body is! Map) continue;
    final decoded = decodeMcpEntry(
      McpFileFormat.codex,
      e.key,
      codexEntryFromTable(e.key, {
        for (final f in body.entries) '${f.key}': f.value,
      }),
    );
    if (decoded != null) out[e.key] = decoded;
  }
  return out;
}

/// One TOML value as a Dart value: a quoted string, a bool/number, or a
/// bracketed list of quoted strings. An inline table is kept as its raw text —
/// enough for `decodeMcpEntry` to read a `headers`/`env` map's presence.
Object? _decodeTomlScalarOrList(String raw) {
  final value = tomlUnquote(raw);
  if (value != null) return value;
  if (raw == 'true') return true;
  if (raw == 'false') return false;
  if (raw.startsWith('[') && raw.endsWith(']')) {
    final inner = raw.substring(1, raw.length - 1).trim();
    if (inner.isEmpty) return const <String>[];
    return _splitTomlList(
      inner,
    ).map((p) => tomlUnquote(p.trim()) ?? p.trim()).toList();
  }
  if (raw.startsWith('{') && raw.endsWith('}')) {
    return _parseTomlInlineTable(raw.substring(1, raw.length - 1));
  }
  final n = num.tryParse(raw);
  if (n != null) return n;
  return raw;
}

/// Splits `a, b, c` at top-level commas, respecting quotes.
List<String> _splitTomlList(String inner) {
  final parts = <String>[];
  var start = 0;
  var quote = '';
  for (var i = 0; i < inner.length; i++) {
    final c = inner[i];
    if (quote.isNotEmpty) {
      if (c == '\\' && i + 1 < inner.length) {
        i++;
        continue;
      }
      if (c == quote) quote = '';
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      continue;
    }
    if (c == ',') {
      parts.add(inner.substring(start, i).trim());
      start = i + 1;
    }
  }
  final tail = inner.substring(start).trim();
  if (tail.isNotEmpty) parts.add(tail);
  return parts;
}

Map<String, String> _parseTomlInlineTable(String inner) {
  final out = <String, String>{};
  for (final part in _splitTomlList(inner)) {
    final eq = part.indexOf('=');
    if (eq < 0) continue;
    final key =
        tomlUnquote(part.substring(0, eq).trim()) ??
        part.substring(0, eq).trim();
    final value = part.substring(eq + 1).trim();
    out[key] = tomlUnquote(value) ?? value;
  }
  return out;
}

/// The entry for [server] as a pretty JSON string, for "Copy config".
String mcpEntryJson(McpServer server) {
  final entry =
      encodeMcpEntry(McpFileFormat.claude, server) ??
      <String, Object?>{'command': server.command, 'args': server.args};
  return const JsonEncoder.withIndent('  ').convert({
    'mcpServers': {server.name: entry},
  });
}

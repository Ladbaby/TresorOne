/// Line-oriented TOML editing, sufficient for Codex's `config.toml`.
///
/// A full TOML round-trip needs source spans, and the packages on pub.dev parse
/// to an AST without them (they reformat on write). Since the only document we
/// touch is Codex's config — top-level scalars plus one `[model_providers.tresor]`
/// table we own — a line scanner is both smaller and safer than a parser.
///
/// When the file contains constructs a line scanner cannot prove safe for the
/// region we want to change (multi-line strings, array-of-tables context), the
/// edit throws [TomlEditException] and the caller refuses the whole client. A
/// refused file is left byte-identical.
library;

/// Where a table's body lives, excluding the header line.
class TomlTableRegion {
  /// Offsets into the document.
  final int bodyStart;
  final int bodyEnd;

  /// The `[header]` line's own start offset (for removal or replacement).
  final int headerStart;
  final int headerEnd;

  const TomlTableRegion({
    required this.bodyStart,
    required this.bodyEnd,
    required this.headerStart,
    required this.headerEnd,
  });
}

/// A `key = value` line inside the document.
class TomlEntry {
  final String key;

  /// Offsets of the key text.
  final int keyStart;
  final int keyEnd;

  /// Offsets of the value text (after `=`, trimmed of surrounding spaces).
  final int valueStart;
  final int valueEnd;

  /// Offsets of the whole line, terminator excluded.
  final int lineStart;
  final int lineEnd;

  /// The table this entry belongs to; '' for the top level.
  final String table;

  const TomlEntry({
    required this.key,
    required this.keyStart,
    required this.keyEnd,
    required this.valueStart,
    required this.valueEnd,
    required this.lineStart,
    required this.lineEnd,
    required this.table,
  });
}

/// The document cannot be edited safely by this scanner.
class TomlEditException implements Exception {
  final String message;
  final int offset;

  const TomlEditException(this.message, [this.offset = 0]);

  @override
  String toString() => 'TomlEditException: $message';
}

/// Marker comment written above keys we introduce, so a user who later finds
/// `model_provider = "tresor"` knows where it came from and how to undo it.
const String tomlEditMarker =
    '# Added by TresorOne — remove to restore this file';

/// Splits into lines, keeping each one's start offset and terminator length.
List<_Line> _lines(String text) {
  final out = <_Line>[];
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    if (text[i] != '\n') continue;
    final hasCr = i > start && text[i - 1] == '\r';
    out.add(_Line(start: start, end: hasCr ? i - 1 : i, next: i + 1));
    start = i + 1;
  }
  if (start <= text.length) {
    out.add(_Line(start: start, end: text.length, next: text.length));
  }
  return out;
}

class _Line {
  final int start;
  final int end;
  final int next;

  const _Line({required this.start, required this.end, required this.next});

  bool get isBlank => start == end;
}

/// Finds `[table]` headers and `key = value` entries, skipping comments.
///
/// Throws [TomlEditException] when a `"""` multi-line string or a continuation
/// line is present — the scanner cannot attribute subsequent lines correctly.
({Map<String, TomlTableRegion> tables, List<TomlEntry> entries}) scanToml(
  String text,
) {
  final tables = <String, TomlTableRegion>{};
  final entries = <TomlEntry>[];
  final lines = _lines(text);
  var currentTable = '';
  int? currentBodyStart;

  void closeTable(int bodyEnd) {
    if (currentBodyStart == null) return;
    final existing = tables[currentTable];
    tables[currentTable] = TomlTableRegion(
      bodyStart: currentBodyStart!,
      bodyEnd: bodyEnd,
      headerStart: existing?.headerStart ?? currentBodyStart!,
      headerEnd: existing?.headerEnd ?? currentBodyStart!,
    );
    currentBodyStart = null;
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final raw = text.substring(line.start, line.end);
    final trimmed = raw.trimLeft();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    if (trimmed.startsWith('[[')) {
      throw TomlEditException(
        'array-of-tables ([[...]]) is not supported',
        line.start,
      );
    }

    if (trimmed.startsWith('[')) {
      final close = trimmed.indexOf(']');
      if (close < 0) {
        throw TomlEditException('unterminated table header', line.start);
      }
      closeTable(line.start);
      currentTable = _normalizeKey(trimmed.substring(1, close).trim());
      currentBodyStart = line.next;
      tables[currentTable] = TomlTableRegion(
        bodyStart: line.next,
        bodyEnd: line.next,
        headerStart: line.start,
        headerEnd: line.end,
      );
      continue;
    }

    final eq = trimmed.indexOf('=');
    if (eq < 0) {
      // A bare line inside a table is only legal as part of a multi-line value.
      throw TomlEditException(
        'unrecognised line (multi-line value or continuation?)',
        line.start,
      );
    }
    if (trimmed.contains('"""')) {
      throw TomlEditException(
        'multi-line strings (""") are not supported',
        line.start,
      );
    }
    final keyRaw = trimmed.substring(0, eq).trim();
    if (keyRaw.endsWith(r'\')) {
      throw TomlEditException('multi-line key', line.start);
    }
    final keyOffset = line.start + (raw.length - trimmed.length);
    final valueRaw = trimmed.substring(eq + 1);
    final valueTrimmed = valueRaw.trim();
    if (valueTrimmed.isEmpty) {
      throw TomlEditException('empty value', line.start);
    }
    final valueStart =
        keyOffset + eq + 1 + (valueRaw.length - valueRaw.trimLeft().length);
    entries.add(
      TomlEntry(
        key: _normalizeKey(keyRaw),
        keyStart: keyOffset,
        keyEnd: keyOffset + keyRaw.length,
        valueStart: valueStart,
        valueEnd: valueStart + valueTrimmed.length,
        lineStart: line.start,
        lineEnd: line.end,
        table: currentTable,
      ),
    );
  }
  closeTable(text.length);
  // Fix up the final table's body end, which closeTable(text.length) covers.
  if (tables.containsKey(currentTable) && currentTable.isNotEmpty) {
    final t = tables[currentTable]!;
    tables[currentTable] = TomlTableRegion(
      bodyStart: t.bodyStart,
      bodyEnd: text.length,
      headerStart: t.headerStart,
      headerEnd: t.headerEnd,
    );
  }
  return (tables: tables, entries: entries);
}

String _normalizeKey(String key) {
  final parts = key.split('.');
  return parts
      .map((p) {
        var s = p.trim();
        if (s.length >= 2 &&
            ((s.startsWith('"') && s.endsWith('"')) ||
                (s.startsWith("'") && s.endsWith("'")))) {
          s = s.substring(1, s.length - 1);
        }
        return s;
      })
      .join('.');
}

/// The raw (still quoted) value of `table.key`, or null when absent.
String? readTomlValue(String text, String table, String key) {
  final scanned = scanToml(text);
  for (final e in scanned.entries) {
    if (e.table == table && e.key == key) {
      return text.substring(e.valueStart, e.valueEnd);
    }
  }
  return null;
}

/// Sets `table.key` to [rawValue] (a TOML literal such as `"tresor"` or `true`).
///
/// Creates the table section when it is missing. [rawValue] must already be a
/// valid TOML literal — callers pass [tomlString] / [tomlBool].
String setTomlValue(
  String text,
  String table,
  String key,
  String rawValue, {
  bool mark = true,
}) {
  final scanned = scanToml(text);
  for (final e in scanned.entries) {
    if (e.table != table && table.isNotEmpty) continue;
    if (table.isEmpty && e.table.isNotEmpty) continue;
    if (e.key != key) continue;
    return text.replaceRange(e.valueStart, e.valueEnd, rawValue);
  }

  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final line = '$key = $rawValue';
  final marker = mark ? '$tomlEditMarker$newline' : '';

  final region = scanned.tables[table];
  if (region != null) {
    // Append inside the table, before any trailing blank lines.
    final insertAt = _trimTrailingBlankLines(
      text,
      region.bodyStart,
      region.bodyEnd,
    );
    return text.replaceRange(insertAt, insertAt, '$line$newline');
  }

  if (table.isEmpty) {
    // Top-level key: insert at the end of the top-level region (before the first
    // table header, past any trailing blank lines) so removal restores exactly.
    final firstHeader = scanned.tables.entries
        .where((e) => e.key.isNotEmpty)
        .map((e) => e.value.headerStart)
        .fold<int?>(null, (a, b) => a == null ? b : (a < b ? a : b));
    final regionEnd = firstHeader ?? text.length;
    final insertAt = _trimTrailingBlankLines(text, 0, regionEnd);
    return text.replaceRange(insertAt, insertAt, '$marker$line$newline');
  }

  // Append a new table block at EOF.
  final needsNewline = text.isNotEmpty && !text.endsWith('\n');
  final gap = text.trimRight().isEmpty ? '' : newline;
  return '$text${needsNewline ? newline : ''}$gap'
      '[$table]$newline$marker$line$newline';
}

/// Removes `table.key`, and the whole table block when we created it and it is
/// now empty. Returns [text] unchanged when the key is absent.
String removeTomlValue(
  String text,
  String table,
  String key, {
  bool dropEmptyTable = false,
}) {
  final scanned = scanToml(text);
  TomlEntry? target;
  for (final e in scanned.entries) {
    if (e.table == table && e.key == key) {
      target = e;
      break;
    }
  }
  if (target == null) return text;

  var next = _removeLine(text, target.lineStart, target.lineEnd);
  // Drop the marker comment we wrote, when it sits right above.
  next = _removePrecedingMarker(next, target.lineStart);

  if (!dropEmptyTable || table.isEmpty) return next;

  final after = scanToml(next);
  final region = after.tables[table];
  if (region == null) return next;
  final body = next.substring(region.bodyStart, region.bodyEnd);
  final remaining = after.entries.where((e) => e.table == table).length;
  if (remaining > 0) return next;
  if (body.trim().isNotEmpty) return next;

  // Remove the header line, the following blank lines, and the blank separator
  // we inserted above the block — otherwise an apply/revert cycle leaves a stray
  // empty line behind.
  var start = region.headerStart;
  if (start > 0) {
    final prevStart = next.lastIndexOf('\n', start - 2);
    final prev = next.substring(prevStart + 1, start).trim();
    if (prev.isEmpty && prevStart >= 0) start = prevStart + 1;
  }
  var end = region.headerEnd;
  while (end < next.length && (next[end] == '\r' || next[end] == '\n')) {
    end++;
  }
  return next.replaceRange(start, end, '');
}

int _trimTrailingBlankLines(String text, int start, int end) {
  var i = end;
  while (i > start) {
    final c = text[i - 1];
    if (c == '\n' || c == '\r' || c == ' ' || c == '\t') {
      i--;
      continue;
    }
    break;
  }
  // Keep at least the newline that terminates the previous line.
  final nl = text.lastIndexOf('\n', i - 1);
  return nl >= start ? nl + 1 : start;
}

String _removeLine(String text, int lineStart, int lineEnd) {
  var end = lineEnd;
  if (end < text.length && text[end] == '\r') end++;
  if (end < text.length && text[end] == '\n') end++;
  return text.replaceRange(lineStart, end, '');
}

String _removePrecedingMarker(String text, int lineStart) {
  if (lineStart <= 0) return text;
  final prevStart = text.lastIndexOf('\n', lineStart - 2);
  final start = prevStart >= 0 ? prevStart + 1 : 0;
  final prev = text.substring(start, lineStart).trim();
  if (prev != tomlEditMarker) return text;
  return text.replaceRange(start, lineStart, '');
}

/// A TOML basic string literal.
String tomlString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return '"$escaped"';
}

/// Strips quotes from a TOML string literal; returns null if it is not one.
String? tomlUnquote(String? raw) {
  if (raw == null || raw.length < 2) return null;
  if (!raw.startsWith('"') || !raw.endsWith('"')) return null;
  return raw
      .substring(1, raw.length - 1)
      .replaceAll(r'\"', '"')
      .replaceAll(r'\\', r'\');
}

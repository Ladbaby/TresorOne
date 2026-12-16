/// Line-oriented TOML editing, sufficient for the configs we rewrite
/// (`[model_providers.tresor]`, `[[providers]]`, `models."tresor/x"`).
///
/// A full TOML round-trip needs source spans, and the packages on pub.dev parse
/// to an AST without them (they reformat on write). A line scanner is both
/// smaller and safer than a parser: it edits the exact bytes of the region we
/// own and copies every other byte through untouched.
///
/// When the file contains constructs a line scanner cannot prove safe for the
/// region we want to change (multi-line strings, dotted-key continuations), the
/// edit throws [TomlEditException] and the caller refuses the whole client. A
/// refused file is left byte-identical.
library;

/// A `[table]` or `[[array-of-tables]]` block, located by line offsets.
class TomlBlock {
  /// Normalized header, e.g. `providers` or `models.tresor/gpt-4o`.
  final String key;

  /// True for `[[...]]`.
  final bool isArray;

  /// Zero-based index among blocks with the same [key], for arrays. Always 0
  /// for a plain table.
  final int index;

  /// Offsets of the header line, terminator excluded.
  final int headerStart;
  final int headerEnd;

  /// Offsets of the body: everything after the header line's terminator up to
  /// the start of the next header (or EOF).
  final int bodyStart;
  final int bodyEnd;

  const TomlBlock({
    required this.key,
    required this.isArray,
    required this.index,
    required this.headerStart,
    required this.headerEnd,
    required this.bodyStart,
    required this.bodyEnd,
  });

  /// The whole block, header included.
  int get blockStart => headerStart;
  int get blockEnd => bodyEnd;

  TomlBlock copyWith({int? bodyEnd}) => TomlBlock(
    key: key,
    isArray: isArray,
    index: index,
    headerStart: headerStart,
    headerEnd: headerEnd,
    bodyStart: bodyStart,
    bodyEnd: bodyEnd ?? this.bodyEnd,
  );
}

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

/// Finds `[table]` / `[[array-of-tables]]` headers and `key = value` entries,
/// skipping comments.
///
/// Throws [TomlEditException] when a `"""` multi-line string or a continuation
/// line is present — the scanner cannot attribute subsequent lines correctly.
({
  Map<String, TomlTableRegion> tables,
  List<TomlEntry> entries,
  List<TomlBlock> blocks,
})
scanToml(String text) {
  final tables = <String, TomlTableRegion>{};
  final entries = <TomlEntry>[];
  final blocks = <TomlBlock>[];
  final counts = <String, int>{};
  final lines = _lines(text);
  var currentTable = '';
  int? currentBodyStart;
  var currentIsArray = false;
  var currentIndex = 0;
  var currentHeaderStart = 0;
  var currentHeaderEnd = 0;

  void closeTable(int bodyEnd) {
    if (currentBodyStart == null) return;
    if (currentIsArray) {
      // Array elements are separate rows; the plain-table map keeps the first
      // one so `[providers]`-style lookups still find something.
      blocks.add(
        TomlBlock(
          key: currentTable,
          isArray: true,
          index: currentIndex,
          headerStart: currentHeaderStart,
          headerEnd: currentHeaderEnd,
          bodyStart: currentBodyStart!,
          bodyEnd: bodyEnd,
        ),
      );
    } else {
      tables[currentTable] = TomlTableRegion(
        bodyStart: currentBodyStart!,
        bodyEnd: bodyEnd,
        headerStart: currentHeaderStart,
        headerEnd: currentHeaderEnd,
      );
      blocks.add(
        TomlBlock(
          key: currentTable,
          isArray: false,
          index: 0,
          headerStart: currentHeaderStart,
          headerEnd: currentHeaderEnd,
          bodyStart: currentBodyStart!,
          bodyEnd: bodyEnd,
        ),
      );
    }
    currentBodyStart = null;
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final raw = text.substring(line.start, line.end);
    final trimmed = raw.trimLeft();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    final isArray = trimmed.startsWith('[[');
    if (isArray || trimmed.startsWith('[')) {
      final close = isArray ? trimmed.indexOf(']]') : trimmed.indexOf(']');
      if (close < 0) {
        throw TomlEditException('unterminated table header', line.start);
      }
      closeTable(line.start);
      final inner = trimmed.substring(isArray ? 2 : 1, close).trim();
      if (inner.isEmpty) {
        throw TomlEditException('empty table header', line.start);
      }
      currentTable = _normalizeKey(inner);
      currentIsArray = isArray;
      currentIndex = counts[currentTable] ?? 0;
      counts[currentTable] = currentIndex + 1;
      currentHeaderStart = line.start;
      currentHeaderEnd = line.end;
      currentBodyStart = line.next;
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
  return (tables: tables, entries: entries, blocks: blocks);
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
  // Keep at least the newline that terminates the previous line. `i` is 0 when
  // the region is empty and starts at the top of the document, and
  // `lastIndexOf` rejects a negative start, so guard it.
  if (i <= start) return start;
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

/// A TOML array of tables element rendered for writing.
class TomlBlockValue {
  /// Header segments, e.g. `['models', 'tresor/gpt-4o']`.
  final List<String> segments;

  /// True to write `[[key]]`, false for `[key]`.
  final bool isArray;

  /// Key/value pairs in write order, values already TOML literals.
  final List<(String, String)> entries;

  const TomlBlockValue({
    required this.segments,
    required this.entries,
    this.isArray = false,
  });

  /// The header as [scanToml] normalizes it, for lookups against a scan.
  String get key => segments.join('.');

  /// The block as it appears in a file, always newline-terminated.
  String render(String newline) {
    final header = isArray
        ? '[[${tomlDotted(segments)}]]'
        : '[${tomlDotted(segments)}]';
    final body = entries
        .map((e) => '${tomlDotted([e.$1])} = ${e.$2}')
        .join(newline);
    return body.isEmpty ? '$header$newline' : '$header$newline$body$newline';
  }
}

/// Replaces the block for [block]'s key when we own one, and appends it
/// otherwise.
///
/// "Own" means the block already carries the identity key we wrote (`name` for
/// `[[providers]]`, `provider` for `[[models]]`), so a user's own entries stay
/// untouched and a second copy is never added. An array-of-tables block we don't
/// recognize is appended beside, not overwritten.
///
/// Pass [replacePlainTable] to treat a plain `[key]` table as ours whenever the
/// key matches — for a table whose name *is* its identity, like
/// `[mcp_servers.github]`, which can appear only once.
String setTomlBlock(
  String text,
  TomlBlockValue block, {
  String? identityKey,
  String? identityValue,
  bool replacePlainTable = false,
}) {
  final scanned = scanToml(text);
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final rendered = block.render(newline);

  if (identityKey != null || (replacePlainTable && !block.isArray)) {
    final ours = _findOwnedBlock(
      text,
      scanned,
      block.key,
      block.isArray,
      identityKey,
      identityValue,
    );
    if (ours != null) {
      return text.replaceRange(ours.blockStart, ours.blockEnd, rendered);
    }
  }

  // Append at EOF, keeping a blank line between blocks.
  final needsNewline = text.isNotEmpty && !text.endsWith('\n');
  final gap = text.trim().isEmpty ? '' : newline;
  return '$text${needsNewline ? newline : ''}$gap'
      '$tomlEditMarker$newline$rendered';
}

/// Removes the block we own for [key], leaving a block we don't own alone.
///
/// Returns [text] unchanged when no block carries our identity. A null
/// [identityKey] means the header itself is the identity — `[mcp_servers.x]`
/// can appear only once, so the block with that key is the one to remove.
String removeTomlBlock(
  String text,
  String key,
  String? identityKey,
  String? identityValue, {
  bool isArray = false,
}) {
  final scanned = scanToml(text);
  final ours = _findOwnedBlock(
    text,
    scanned,
    key,
    isArray,
    identityKey,
    identityValue,
  );
  if (ours == null) return text;

  var start = ours.blockStart;
  // Drop the marker comment we wrote, when it sits right above.
  if (start > 0) {
    final prevStart = text.lastIndexOf('\n', start - 2);
    final lineStart = prevStart >= 0 ? prevStart + 1 : 0;
    if (text.substring(lineStart, start).trim() == tomlEditMarker) {
      start = lineStart;
    }
  }
  // We appended the block after a blank separator; take that with us too, or
  // an apply/revert cycle leaves the trailing empty line behind. `start - 1` is
  // the `\n` ending the user's last line, `start - 2` the blank line's own.
  if (start >= 2 && text[start - 2] == '\n') {
    start -= 2;
  } else if (start >= 2 && text[start - 2] == '\r' && text[start - 3] == '\n') {
    start -= 3;
  }
  // Take the block's own terminator with it, or the blank line between blocks
  // collapses into the one we removed.
  var end = ours.blockEnd;
  if (end > start && text[end - 1] == '\n') {
    end--;
    if (end > start && text[end - 1] == '\r') end--;
  }
  return text.replaceRange(start, end, '');
}

TomlBlock? _findOwnedBlock(
  String text,
  ({
    Map<String, TomlTableRegion> tables,
    List<TomlEntry> entries,
    List<TomlBlock> blocks,
  })
  scanned,
  String key,
  bool isArray,
  String? identityKey,
  String? identityValue,
) {
  for (final block in scanned.blocks) {
    if (block.key != key || block.isArray != isArray) continue;
    // The header is the identity: nothing inside the block to match.
    if (identityKey == null) return block;
    for (final e in scanned.entries) {
      if (e.table != key) continue;
      if (e.lineStart < block.headerStart || e.lineStart >= block.bodyEnd) {
        continue;
      }
      if (e.key != identityKey) continue;
      final raw = text.substring(e.valueStart, e.valueEnd);
      if (identityValue == null || tomlUnquote(raw) == identityValue) {
        return block;
      }
    }
  }
  return null;
}

/// A TOML basic string literal.
String tomlString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return '"$escaped"';
}

/// A dotted key built from explicit segments, quoting any that need it.
///
/// Segments are given rather than split out of a string because model ids
/// contain dots of their own: `['models', 'gpt-4.1']` is unambiguous, while
/// splitting `models.gpt-4.1` on `.` would produce three keys.
String tomlDotted(List<String> segments) =>
    segments.map(_tomlKeySegment).join('.');

String _tomlKeySegment(String segment) {
  final bare = RegExp(r'^[A-Za-z0-9_-]+$');
  if (bare.hasMatch(segment)) return segment;
  return tomlString(segment);
}

/// A TOML inline table: `{ Authorization = "Bearer sk-1" }`.
///
/// Inline tables may not contain newlines, so this is safe on one line.
String tomlInlineTable(Map<String, String> entries) {
  if (entries.isEmpty) return '{}';
  final body = entries.entries
      .map((e) => '${_tomlKeySegment(e.key)} = ${e.value}')
      .join(', ');
  return '{ $body }';
}

/// A single-line TOML array: `["off", "low", "high"]`. Values are raw literals.
String tomlArray(List<String> rawValues) => '[${rawValues.join(', ')}]';

/// Strips quotes from a TOML string literal; returns null if it is not one.
String? tomlUnquote(String? raw) {
  if (raw == null || raw.length < 2) return null;
  if (!raw.startsWith('"') || !raw.endsWith('"')) return null;
  return raw
      .substring(1, raw.length - 1)
      .replaceAll(r'\"', '"')
      .replaceAll(r'\\', r'\');
}

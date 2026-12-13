/// dotenv editing (Gemini CLI's `~/.gemini/.env`).
///
/// Only `KEY=value` lines we target are rewritten; every other line — comments,
/// blanks, unrelated variables — is preserved verbatim, including the file's line
/// endings and any `export ` prefix.
library;

/// Marker comment placed above keys we introduce.
const String envEditMarker = '# Added by TresorOne';

class _EnvLine {
  final String key;

  /// Offsets spanning `export FOO` (or `FOO`), excluding the `=`.
  final int keyStart;
  final int keyEnd;

  /// Where the replacement value should start (just past `=`).
  final int valueStart;

  /// The line's own end, terminator excluded.
  final int lineEnd;

  final int lineStart;

  /// True when the line is `export KEY=...`.
  final bool hasExport;

  const _EnvLine({
    required this.key,
    required this.keyStart,
    required this.keyEnd,
    required this.valueStart,
    required this.lineEnd,
    required this.lineStart,
    required this.hasExport,
  });
}

final RegExp _envLinePattern = RegExp(
  r'^(\s*)(export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$',
);

List<_EnvLine> _scan(String text) {
  final out = <_EnvLine>[];
  var start = 0;
  for (var i = 0; i <= text.length; i++) {
    final atEnd = i == text.length;
    if (!atEnd && text[i] != '\n') continue;
    final end = !atEnd && i > start && text[i - 1] == '\r' ? i - 1 : i;
    final raw = text.substring(start, end);
    final m = _envLinePattern.firstMatch(raw);
    if (m != null && !raw.trimLeft().startsWith('#')) {
      final indentLen = m.group(1)!.length;
      final exportLen = m.group(2)?.length ?? 0;
      final key = m.group(3)!;
      final keyStart = start + indentLen + exportLen;
      out.add(
        _EnvLine(
          key: key,
          keyStart: keyStart,
          keyEnd: keyStart + key.length,
          valueStart: start + raw.indexOf('=', keyStart - start) + 1,
          lineEnd: end,
          lineStart: start,
          hasExport: exportLen > 0,
        ),
      );
    }
    start = i + 1;
  }
  return out;
}

/// The value of [key], with surrounding quotes stripped.
String? readEnvValue(String text, String key) {
  for (final line in _scan(text)) {
    if (line.key != key) continue;
    return _unquote(text.substring(line.valueStart, line.lineEnd).trim());
  }
  return null;
}

/// Sets [key] to [value], replacing the first matching line or appending.
String setEnvValue(String text, String key, String value) {
  final rendered = _needsQuotes(value)
      ? '"${value.replaceAll('"', r'\"')}"'
      : value;
  for (final line in _scan(text)) {
    if (line.key != key) continue;
    return text.replaceRange(line.valueStart, line.lineEnd, rendered);
  }

  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final needsNewline = text.isNotEmpty && !text.endsWith('\n');
  final gap = text.trimRight().isEmpty ? '' : newline;
  return '$text${needsNewline ? newline : ''}$gap$envEditMarker$newline'
      '$key=$rendered$newline';
}

/// Removes [key]. No-op when absent.
String removeEnvValue(String text, String key) {
  for (final line in _scan(text)) {
    if (line.key != key) continue;
    var end = line.lineEnd;
    if (end < text.length && text[end] == '\r') end++;
    if (end < text.length && text[end] == '\n') end++;

    var start = line.lineStart;
    // `_scan` only yields assignment lines, so walk back through the raw text
    // rather than an index: the marker may follow a comment or a blank line.
    final marker = _precedingLine(text, start);
    if (marker != null && marker.text.trim() == envEditMarker) {
      start = marker.start;
      // The blank line we inserted above the marker goes too, so an
      // append-then-remove cycle restores the file exactly.
      final before = _precedingLine(text, start);
      if (before != null && before.text.trim().isEmpty) start = before.start;
    }
    return text.replaceRange(start, end, '');
  }
  return text;
}

/// The line ending at [offset] (excluding its terminator), or null at BOF.
({int start, int end, String text})? _precedingLine(String text, int offset) {
  if (offset <= 0) return null;
  final end = offset - 1; // the '\n' that terminated the previous line
  final start = text.lastIndexOf('\n', end - 1) + 1;
  var lineEnd = end;
  if (lineEnd > start && text[lineEnd - 1] == '\r') lineEnd--;
  return (start: start, end: lineEnd, text: text.substring(start, lineEnd));
}

String _unquote(String raw) {
  if (raw.length >= 2) {
    if (raw.startsWith('"') && raw.endsWith('"')) {
      return raw.substring(1, raw.length - 1).replaceAll(r'\"', '"');
    }
    if (raw.startsWith("'") && raw.endsWith("'")) {
      return raw.substring(1, raw.length - 1);
    }
  }
  return raw;
}

/// Values containing whitespace or shell-special characters need quoting.
bool _needsQuotes(String value) =>
    value.isEmpty || RegExp(r'''[\s"'\$`\\#]''').hasMatch(value);

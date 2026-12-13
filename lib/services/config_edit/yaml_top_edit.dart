/// Top-level scalar editing for YAML configs (Aider's `~/.aider.conf.yml`).
///
/// Deliberately line-oriented, mirroring the regex substitution
/// `LocalModeService` already uses for `tresor_local.yaml`. Using a real YAML
/// parser here would re-serialize the file and drop the user's comments and
/// ordering for a two-key change.
///
/// Refuses to touch a key whose value is a nested block, because flattening it to
/// a scalar would silently destroy configuration.
library;

/// The document cannot be edited safely by this scanner.
class YamlEditException implements Exception {
  final String message;
  final int line;

  const YamlEditException(this.message, [this.line = 0]);

  @override
  String toString() => 'YamlEditException: $message (line $line)';
}

/// Marker comment placed above keys we introduce.
const String yamlEditMarker = '# Added by TresorOne';

class _YamlLine {
  final int index;
  final int start;
  final int end;

  const _YamlLine(this.index, this.start, this.end);

  bool get isBlank => start == end;
}

List<_YamlLine> _lines(String text) {
  final out = <_YamlLine>[];
  var start = 0;
  var index = 0;
  for (var i = 0; i < text.length; i++) {
    if (text[i] != '\n') continue;
    final end = i > start && text[i - 1] == '\r' ? i - 1 : i;
    out.add(_YamlLine(index++, start, end));
    start = i + 1;
  }
  out.add(_YamlLine(index, start, text.length));
  return out;
}

/// The raw scalar text of top-level [key], or null when absent.
///
/// Throws [YamlEditException] when [key] owns a nested block.
String? readYamlTop(String text, String key) {
  final lines = _lines(text);
  final pattern = RegExp('^${RegExp.escape(key)}\\s*:(.*)\$');
  for (var i = 0; i < lines.length; i++) {
    final raw = text.substring(lines[i].start, lines[i].end);
    final m = pattern.firstMatch(raw);
    if (m == null) continue;
    _assertNotBlock(lines, i, text, key);
    return _unquote(m.group(1)!.trim());
  }
  return null;
}

/// Sets top-level [key] to [value], quoting only when the plain scalar would be
/// misread.
///
/// Appends the key when it is missing, carrying the marker comment.
String setYamlTop(String text, String key, String value) {
  final lines = _lines(text);
  final pattern = RegExp('^${RegExp.escape(key)}\\s*:(.*)\$');
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final rendered = '${_renderScalar(key, value)}$newline';

  for (var i = 0; i < lines.length; i++) {
    final raw = text.substring(lines[i].start, lines[i].end);
    final m = pattern.firstMatch(raw);
    if (m == null) continue;
    _assertNotBlock(lines, i, text, key);
    return text.replaceRange(
      lines[i].start,
      lines[i].end,
      '$key: $rendered'.trimRight(),
    );
  }

  // Missing: append, keeping a trailing newline on the file.
  final needsNewline = text.isNotEmpty && !text.endsWith('\n');
  final gap = text.trimRight().isEmpty ? '' : newline;
  return '$text${needsNewline ? newline : ''}$gap$yamlEditMarker$newline'
      '$key: $rendered';
}

/// Removes top-level [key]. No-op when absent.
///
/// Also removes the marker comment and the blank line separating it from the
/// original content, so append-then-remove restores the file exactly.
String removeYamlTop(String text, String key) {
  final lines = _lines(text);
  final pattern = RegExp('^${RegExp.escape(key)}\\s*:');
  for (var i = 0; i < lines.length; i++) {
    final raw = text.substring(lines[i].start, lines[i].end);
    if (!pattern.hasMatch(raw)) continue;
    var end = lines[i].end;
    if (end < text.length && text[end] == '\r') end++;
    if (end < text.length && text[end] == '\n') end++;
    var start = lines[i].start;
    if (i > 0 &&
        text.substring(lines[i - 1].start, lines[i - 1].end).trim() ==
            yamlEditMarker) {
      start = lines[i - 1].start;
      // The blank line we inserted above the marker goes too.
      if (i > 1 &&
          text.substring(lines[i - 2].start, lines[i - 2].end).trim().isEmpty) {
        start = lines[i - 2].start;
      }
    }
    return text.replaceRange(start, end, '');
  }
  return text;
}

/// Rejects `key:` followed by an indented block: we would have to rewrite the
/// whole structure, not one line.
void _assertNotBlock(
  List<_YamlLine> lines,
  int index,
  String text,
  String key,
) {
  for (var j = index + 1; j < lines.length; j++) {
    final raw = text.substring(lines[j].start, lines[j].end);
    if (raw.trim().isEmpty) continue;
    if (raw.startsWith(' ') || raw.startsWith('\t')) {
      throw YamlEditException(
        '"$key" holds a nested block; refusing to replace it with a scalar',
        j,
      );
    }
    // A `- ` list item at column 0 belongs to the previous key too.
    if (raw.startsWith('- ')) {
      throw YamlEditException(
        '"$key" holds a list; refusing to replace it with a scalar',
        j,
      );
    }
    return;
  }
}

String _renderScalar(String key, String value) {
  if (value.isEmpty) return '""';
  // A URL is a plain YAML scalar; quoting it would just make the file uglier and
  // the diff noisier. Only quote what would genuinely be misread: a `:` followed
  // by a space, a leading indicator character, or a token that parses as
  // something else.
  final needsQuotes =
      RegExp(r''':\s|^[\[\]{},&*!|>%@`"#]|\s$|^\s''').hasMatch(value) ||
      RegExp(
        r'^(true|false|null|yes|no|on|off|~)$',
        caseSensitive: false,
      ).hasMatch(value) ||
      RegExp(r'^-?\d+(\.\d+)?$').hasMatch(value);
  if (!needsQuotes) return value;
  return "'${value.replaceAll("'", "''")}'";
}

String _unquote(String raw) {
  if (raw.length >= 2) {
    if (raw.startsWith("'") && raw.endsWith("'")) {
      return raw.substring(1, raw.length - 1).replaceAll("''", "'");
    }
    if (raw.startsWith('"') && raw.endsWith('"')) {
      return raw.substring(1, raw.length - 1);
    }
  }
  return raw;
}

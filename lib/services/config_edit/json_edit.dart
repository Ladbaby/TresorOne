/// Format-preserving JSON / JSONC support.
///
/// The rule this file exists to enforce: never `json.decode` a config and write
/// it back. That destroys comments (JSONC is the norm for editor configs) and
/// reformats the whole file, turning a one-value change into an unreviewable
/// diff.
///
/// So: [blankJsonComments] blanks comment text *without changing the length*, a
/// span scanner then finds where each value lives, and callers splice only the
/// bytes that change (`json_splice.dart`). `dart:convert` is still used for
/// reading and verification, but only on blanked copies — never to produce the
/// document we write.
library;

import 'dart:convert';

/// Where a JSON value sits in the source text.
class JsonSpan {
  final int start;

  /// Exclusive.
  final int end;

  const JsonSpan(this.start, this.end);

  int get length => end - start;
}

/// One member of an object (or, for arrays, one indexed entry).
class JsonMember {
  final String key;

  /// Span of the value only — not the key, not the colon.
  final JsonSpan value;

  /// Span covering `"key": value` plus its trailing comma when present.
  final JsonSpan full;

  const JsonMember({
    required this.key,
    required this.value,
    required this.full,
  });
}

/// One object or array node, at the path that reaches it.
class JsonNode {
  /// Keys from the root; empty for the root node.
  final List<String> path;

  final bool isObject;

  /// Span of the whole node, braces included.
  final JsonSpan span;

  final List<JsonMember> members;

  const JsonNode({
    required this.path,
    required this.isObject,
    required this.span,
    required this.members,
  });

  JsonMember? member(String key) {
    for (final m in members) {
      if (m.key == key) return m;
    }
    return null;
  }
}

/// The document could not be scanned. Never write a file that raised this.
class JsonParseException implements Exception {
  final String message;
  final int offset;

  const JsonParseException(this.message, this.offset);

  @override
  String toString() => 'JsonParseException at $offset: $message';
}

/// Replaces `//` and `/* */` comments with spaces, preserving every offset.
///
/// Comments inside string literals are left alone. Length preservation is the
/// contract the whole file depends on: a span found in the blanked text is a
/// span in the original.
String blankJsonComments(String text) {
  final out = StringBuffer();
  var i = 0;
  final n = text.length;
  while (i < n) {
    final c = text[i];
    if (c == '"') {
      final start = i++;
      while (i < n) {
        if (text[i] == r'\') {
          i += 2;
          continue;
        }
        if (text[i] == '"') {
          i++;
          break;
        }
        i++;
      }
      out.write(text.substring(start, i > n ? n : i));
      continue;
    }
    if (c == '/' && i + 1 < n && text[i + 1] == '/') {
      while (i < n && text[i] != '\n') {
        out.write(' ');
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && text[i + 1] == '*') {
      out.write('  ');
      i += 2;
      while (i < n) {
        if (text[i] == '*' && i + 1 < n && text[i + 1] == '/') {
          out.write('  ');
          i += 2;
          break;
        }
        out.write(text[i] == '\n' ? '\n' : ' ');
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Comments blanked *and* trailing commas removed (as spaces), ready for
/// `jsonDecode`. Length is preserved too, though nothing depends on it here.
String stripJsonForDecode(String text) {
  final blanked = blankJsonComments(text);
  final chars = blanked.split('');
  for (var k = 0; k < chars.length; k++) {
    if (chars[k] != ',') continue;
    var j = k + 1;
    while (j < chars.length && _isWhitespace(chars[j])) {
      j++;
    }
    if (j < chars.length && (chars[j] == '}' || chars[j] == ']')) {
      chars[k] = ' ';
    }
  }
  return chars.join();
}

/// Decodes a JSON or JSONC document.
///
/// Throws [FormatException] on malformed input; callers turn that into
/// [JsonParseException] via [scanJson] or check it explicitly.
Object? decodeJsonDocument(String text) => jsonDecode(stripJsonForDecode(text));

/// Map key for the node at [path].
///
/// NUL cannot appear in a JSON key, so it is a safe separator; keeping it behind a
/// function means every caller agrees on it (a stray space version silently made
/// every lookup miss).
String jsonNodeKey(List<String> path) => path.join(String.fromCharCode(0));

/// The value at [path], or null when absent.
///
/// Reads the whole (blanked) document rather than splicing spans: reading is not
/// where the formatting-preservation risk lives.
Object? readJsonPath(String text, List<String> path) {
  Object? cursor;
  try {
    cursor = decodeJsonDocument(text);
  } on FormatException {
    return null;
  }
  for (final key in path) {
    if (cursor is Map) {
      cursor = cursor[key];
    } else if (cursor is List) {
      final index = int.tryParse(key);
      if (index == null || index < 0 || index >= cursor.length) return null;
      cursor = cursor[index];
    } else {
      return null;
    }
  }
  return cursor;
}

/// Scans [text] (comments and trailing commas allowed) into a map of nodes keyed
/// by their path joined with NUL, with `''` as the root key.
///
/// Throws [JsonParseException] when the document is malformed — which is the
/// signal that the caller must abort rather than write.
Map<String, JsonNode> scanJson(String text) {
  final blanked = blankJsonComments(text);
  final scanner = _Scanner(blanked);
  scanner.parseValue(const []);
  return scanner.nodes;
}

/// True when [text] parses as JSON/JSONC.
bool isValidJson(String text) {
  try {
    scanJson(text);
    return true;
  } on JsonParseException {
    return false;
  }
}

class _Scanner {
  final String src;
  int _i = 0;
  final Map<String, JsonNode> nodes = {};

  _Scanner(this.src);

  JsonSpan parseValue(List<String> path) {
    _ws();
    if (_i >= src.length) {
      throw JsonParseException('unexpected end of input', _i);
    }
    final c = src[_i];
    if (c == '{') return _parseObject(path);
    if (c == '[') return _parseArray(path);
    return _parseScalar();
  }

  JsonSpan _parseScalar() {
    final start = _i;
    if (src[_i] == '"') {
      _i++;
      while (_i < src.length) {
        if (src[_i] == r'\') {
          _i += 2;
          continue;
        }
        if (src[_i] == '"') {
          _i++;
          return JsonSpan(start, _i);
        }
        _i++;
      }
      throw JsonParseException('unterminated string', start);
    }
    while (_i < src.length && !',}] \t\r\n'.contains(src[_i])) {
      _i++;
    }
    if (_i == start) {
      throw JsonParseException('expected a value', start);
    }
    return JsonSpan(start, _i);
  }

  JsonSpan _parseObject(List<String> path) {
    final start = _i;
    _i++; // '{'
    final members = <JsonMember>[];
    while (true) {
      _ws();
      if (_i >= src.length) {
        throw JsonParseException('unterminated object', start);
      }
      if (src[_i] == '}') {
        _i++;
        break;
      }
      if (src[_i] != '"') {
        throw JsonParseException('expected an object key', _i);
      }
      final keyStart = _i;
      _parseScalar(); // consumes the quoted key
      final key = _unquote(src.substring(keyStart, _i));
      _ws();
      if (_i >= src.length || src[_i] != ':') {
        throw JsonParseException('expected ":" after key', _i);
      }
      _i++;
      final valueSpan = parseValue([...path, key]);
      // Capture the member end BEFORE skipping whitespace: `_ws` walks past the
      // newline, and an insertion point after it would put a comma on its own
      // line.
      var end = _i;
      _ws();
      if (_i < src.length && src[_i] == ',') {
        _i++;
        end = _i;
      }
      members.add(
        JsonMember(key: key, value: valueSpan, full: JsonSpan(keyStart, end)),
      );
    }
    nodes[path.join('\u0000')] = JsonNode(
      path: path,
      isObject: true,
      span: JsonSpan(start, _i),
      members: members,
    );
    return JsonSpan(start, _i);
  }

  JsonSpan _parseArray(List<String> path) {
    final start = _i;
    _i++; // '['
    final members = <JsonMember>[];
    var index = 0;
    while (true) {
      _ws();
      if (_i >= src.length) {
        throw JsonParseException('unterminated array', start);
      }
      if (src[_i] == ']') {
        _i++;
        break;
      }
      final itemStart = _i;
      final valueSpan = parseValue(path);
      var end = _i;
      _ws();
      if (_i < src.length && src[_i] == ',') {
        _i++;
        end = _i;
      }
      members.add(
        JsonMember(
          key: '${index++}',
          value: valueSpan,
          full: JsonSpan(itemStart, end),
        ),
      );
    }
    nodes[path.join('\u0000')] = JsonNode(
      path: path,
      isObject: false,
      span: JsonSpan(start, _i),
      members: members,
    );
    return JsonSpan(start, _i);
  }

  void _ws() {
    while (_i < src.length && _isWhitespace(src[_i])) {
      _i++;
    }
  }
}

bool _isWhitespace(String c) => c == ' ' || c == '\t' || c == '\n' || c == '\r';

/// Decodes a raw JSON string literal (comments already blanked away).
String _unquote(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is String) return decoded;
  } on FormatException {
    // Fall through: a key with a malformed escape still needs to be usable.
  }
  return raw.length >= 2 ? raw.substring(1, raw.length - 1) : raw;
}

/// Encodes [value] as compact JSON — the shape a spliced value takes.
String encodeJsonValue(Object? value) => jsonEncode(value);

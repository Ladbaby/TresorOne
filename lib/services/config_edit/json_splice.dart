/// Splicing operations built on [scanJson].
///
/// Each operation returns the whole new document text and touches only the bytes
/// belonging to the value it targets, so comments, blank lines, key order and
/// indentation elsewhere survive byte-for-byte.
library;

import 'dart:convert';

import 'json_edit.dart';

/// Indentation unit observed in a document, used for inserted members.
class JsonIndent {
  final String unit;
  const JsonIndent(this.unit);

  factory JsonIndent.detect(String text) {
    final match = RegExp(r'\n([ \t]+)\S').firstMatch(text);
    if (match == null) return const JsonIndent('  ');
    final run = match.group(1)!;
    if (run.startsWith('\t')) return const JsonIndent('\t');
    return JsonIndent(run.length >= 4 ? '    ' : '  ');
  }
}

/// Sets [path] to [value], preserving the rest of the document.
///
/// Replaces an existing value in place, or creates whatever parent objects are
/// missing. Throws [JsonParseException] when the document cannot be scanned — in
/// which case the caller must not write.
String setJsonPath(String text, List<String> path, Object? value) {
  if (path.isEmpty) throw ArgumentError('path must not be empty');
  final nodes = scanJson(text);
  final parentPath = path.sublist(0, path.length - 1);
  final key = path.last;
  final unit = JsonIndent.detect(text);

  final parent = nodes[parentPath.join('\u0000')];
  if (parent != null) {
    final existing = parent.members.where((m) => m.key == key).toList();
    if (existing.isNotEmpty) {
      // Every occurrence, not just the first: see [_replaceValues].
      return _replaceValues(text, existing, encodeJsonValue(value));
    }
    return _insertMember(text, parent, key, encodeJsonValue(value), unit);
  }

  // The parent chain does not exist yet: wrap the value in the missing objects
  // and insert the outermost one into the nearest ancestor that does exist.
  final ancestor = _nearestExisting(nodes, parentPath);
  if (ancestor == null) {
    throw JsonParseException('document has no root object', 0);
  }
  final missing = parentPath.sublist(ancestor.path.length);
  // Render the created chain with the document's own indentation, so it reads
  // like the surrounding config instead of arriving as one minified line.
  //
  // `wrapped` becomes the *body* of `missing.first`'s value: walk the remaining
  // levels inside-out. The outermost key is supplied by `_insertMember`.
  final indent = _childIndent(text, ancestor, unit);
  Object? wrapped = <String, Object?>{key: value};
  for (var i = missing.length - 1; i >= 1; i--) {
    wrapped = <String, Object?>{missing[i]: wrapped};
  }
  final literal = _renderObjectAt(wrapped, indent, _newlineFor(text), unit);
  return _insertMember(text, ancestor, missing.first, literal, unit);
}

/// Replaces every member's value in [members] with [literal], right to left so
/// earlier spans stay valid.
///
/// A repeated key is invalid JSON, and [readJsonPath] (which goes through
/// `jsonDecode`) resolves it last-wins. Replacing only the first occurrence would
/// rewrite a value the tool never reads, so the audit would report the field as
/// already in sync while the effective value never changed.
String _replaceValues(String text, List<JsonMember> members, String literal) {
  final ordered = [...members]..sort((a, b) => b.value.start - a.value.start);
  var out = text;
  for (final member in ordered) {
    out = out.replaceRange(member.value.start, member.value.end, literal);
  }
  return out;
}

/// Renders [value] (a map) starting at [indent].
String _renderObjectAt(
  Object? value,
  String indent,
  String newline,
  JsonIndent unit,
) {
  if (value is! Map || value.isEmpty) return encodeJsonValue(value);
  final inner = '$indent${unit.unit}';
  final entries = value.entries
      .map(
        (e) =>
            '$inner${jsonEncode(e.key.toString())}: '
            '${_renderObjectAt(e.value, inner, newline, unit)}',
      )
      .join(',$newline');
  return '{$newline$entries$newline$indent}';
}

/// Removes [path]. Returns [text] unchanged when it is already absent, so
/// reverting a field that was never there is a no-op.
///
/// With [dropEmptyParent], an emptied parent object is removed too — that is how
/// a `provider.tresor` block we created gets undone.
String removeJsonPath(
  String text,
  List<String> path, {
  bool dropEmptyParent = false,
}) {
  if (path.isEmpty) throw ArgumentError('path must not be empty');
  final parentPath = path.sublist(0, path.length - 1);
  final parent = scanJson(text)[parentPath.join('\u0000')];
  if (parent == null) return text;
  final member = parent.member(path.last);
  if (member == null) return text;

  final next = _removeMember(text, member);
  if (!dropEmptyParent || parentPath.isEmpty) return next;

  final after = scanJson(next)[parentPath.join('\u0000')];
  if (after != null && after.isObject && after.members.isEmpty) {
    return removeJsonPath(next, parentPath, dropEmptyParent: true);
  }
  return next;
}

/// True when the object at [path] exists and has no members.
bool isJsonObjectEmpty(String text, List<String> path) {
  final node = scanJson(text)[path.join('\u0000')];
  return node != null && node.isObject && node.members.isEmpty;
}

/// The value at [path] after applying [mutate] to the (blanked) document.
///
/// Used to verify a splice produced what we intended before it reaches disk.
Object? readJsonPathAfter(
  String text,
  List<String> path,
  String Function(String) mutate,
) => readJsonPath(mutate(text), path);

JsonNode? _nearestExisting(Map<String, JsonNode> nodes, List<String> path) {
  for (var len = path.length; len >= 0; len--) {
    final node = nodes[path.sublist(0, len).join('\u0000')];
    if (node != null) return node;
  }
  return null;
}

/// Inserts `"key": <rawValue>` into [parent], matching its formatting.
String _insertMember(
  String text,
  JsonNode parent,
  String key,
  String rawValue,
  JsonIndent unit,
) {
  final newline = text.contains('\r\n') ? '\r\n' : '\n';
  final closeIndent = _lineIndent(text, parent.span.end - 1);

  if (parent.members.isEmpty) {
    // Empty object: rebuild only the braces' interior, with a blank line before
    // the closing brace so the braces align with the rest of the document.
    final childIndent = '$closeIndent${unit.unit}';
    final body = '$childIndent${jsonEncode(key)}: $rawValue';
    return text.replaceRange(
      parent.span.start + 1,
      parent.span.end - 1,
      '$newline$body$newline$closeIndent',
    );
  }

  // `full.end` sits after the member's comma (or after its value when it is the
  // last member), never past trailing whitespace.
  final last = parent.members.last;

  // An object that lives on one line (`{"a": 1, "b": 2}`) stays on one line: a
  // newline here would reformat a document we only meant to add a key to.
  if (!_isMultiline(text, parent)) {
    final hasCommaAlready = text
        .substring(last.full.start, last.full.end)
        .trimRight()
        .endsWith(',');
    final separator = hasCommaAlready ? ' ' : ', ';
    return text.replaceRange(
      last.full.end,
      last.full.end,
      '$separator${jsonEncode(key)}: $rawValue',
    );
  }

  final childIndent = _childIndent(text, parent, unit);
  final hasComma = text
      .substring(last.full.start, last.full.end)
      .trimRight()
      .endsWith(',');
  final separator = hasComma ? '' : ',';
  final insertion =
      '$separator$newline$childIndent${jsonEncode(key)}: $rawValue';
  return text.replaceRange(last.full.end, last.full.end, insertion);
}

/// Removes a member together with whichever comma keeps the document valid and
/// the whole line when the member owned one.
String _removeMember(String text, JsonMember member) {
  final start = member.full.start;
  final end = member.full.end;
  final hasComma = text.substring(start, end).trimRight().endsWith(',');
  final ownLine = _startsLine(text, start);
  final lineStart = _lineStartBefore(text, start);

  // Where the removal ends: a line-owning member takes its terminator with it so
  // we do not leave a blank line behind.
  final cutEnd = ownLine ? _pastLineEnd(text, end) : end;
  final cutStart = ownLine ? lineStart : start;

  if (hasComma) {
    return text.replaceRange(cutStart, cutEnd, '');
  }
  // Last member: the comma that opened the way for it is now dangling. It sits at
  // the end of the *previous* member's line, so remove just the comma itself —
  // starting from that line's beginning would eat the previous member too.
  final before = text.substring(0, start);
  final trimmed = before.trimRight().length;
  if (trimmed > 0 && before[trimmed - 1] == ',') {
    // On its own line, the closing brace must keep a line break of its own.
    final newline = ownLine ? _newlineFor(text) : '';
    return text.replaceRange(trimmed - 1, cutEnd, newline);
  }
  return text.replaceRange(cutStart, cutEnd, '');
}

/// True when the node spans more than one line.
bool _isMultiline(String text, JsonNode node) {
  final slice = text.substring(node.span.start, node.span.end);
  return slice.contains('\n');
}

/// The document's line ending.
String _newlineFor(String text) => text.contains('\r\n') ? '\r\n' : '\n';

/// True when only whitespace precedes [offset] on its line.
bool _startsLine(String text, int offset) {
  for (var i = offset - 1; i >= 0; i--) {
    final c = text[i];
    if (c == '\n') return true;
    if (c != ' ' && c != '\t' && c != '\r') return false;
  }
  return true;
}

int _lineStartBefore(String text, int offset) {
  // `lastIndexOf` throws for a negative start, which happens for offset 0.
  if (offset <= 0) return 0;
  final nl = text.lastIndexOf('\n', offset - 1);
  return nl >= 0 ? nl + 1 : 0;
}

/// Offset just past the end of the line containing [offset].
int _pastLineEnd(String text, int offset) {
  var i = offset;
  while (i < text.length && (text[i] == ' ' || text[i] == '\t')) {
    i++;
  }
  if (i < text.length && text[i] == '\r') i++;
  if (i < text.length && text[i] == '\n') i++;
  return i;
}

String _lineIndent(String text, int offset) {
  final start = _lineStartBefore(text, offset);
  final run = StringBuffer();
  for (var i = start; i < text.length; i++) {
    if (text[i] == ' ' || text[i] == '\t') {
      run.write(text[i]);
    } else {
      break;
    }
  }
  return run.toString();
}

/// Indentation for a child of [parent], inferred from its existing members.
String _childIndent(String text, JsonNode parent, JsonIndent unit) {
  for (final m in parent.members) {
    final observed = _lineIndent(text, m.full.start);
    if (observed.isNotEmpty) return observed;
  }
  return '${_lineIndent(text, parent.span.start)}${unit.unit}';
}

/// A CRLF-tolerant line splitter shared by the line-oriented editors.
///
/// Splitting on `\n` alone leaves the `\r` inside the line, which makes both
/// offset arithmetic and `endsWith` checks wrong on Windows files. The edits in
/// `config_edit/` and `skills/` all work on offsets into the original text, so
/// they all need the same split.
library;

/// One line of [source], as offsets into it (terminator excluded).
class TextLine {
  final int index;

  /// Offset of the first character of the line.
  final int start;

  /// Offset one past the last character, with `\r`/`\n` excluded.
  final int end;

  const TextLine(this.index, this.start, this.end);

  bool get isBlank => start == end;

  String textIn(String source) => source.substring(start, end);
}

/// Every line of [text], including a trailing empty one when [text] ends with a
/// line break.
List<TextLine> splitTextLines(String text) {
  final out = <TextLine>[];
  var start = 0;
  var index = 0;
  for (var i = 0; i < text.length; i++) {
    if (text[i] != '\n') continue;
    final end = i > start && text[i - 1] == '\r' ? i - 1 : i;
    out.add(TextLine(index++, start, end));
    start = i + 1;
  }
  out.add(TextLine(index, start, text.length));
  return out;
}

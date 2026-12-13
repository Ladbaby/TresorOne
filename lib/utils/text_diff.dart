/// Line diffing for the apply-preview dialog.
///
/// Deliberately hand-rolled: the standard LCS table is ~80 lines, files here are
/// a few hundred lines, and a package would still need a Flutter renderer on top.
library;

/// One line of a unified diff.
class DiffLine {
  /// ' ' for context, '-' for removed, '+' for added.
  final String kind;
  final String text;

  const DiffLine(this.kind, this.text);

  bool get isAdded => kind == '+';
  bool get isRemoved => kind == '-';
  bool get isContext => kind == ' ';
}

/// A contiguous changed region with surrounding context.
class DiffHunk {
  /// 1-based starting line in the old file.
  final int oldStart;

  /// 1-based starting line in the new file.
  final int newStart;

  final List<DiffLine> lines;

  const DiffHunk({
    required this.oldStart,
    required this.newStart,
    required this.lines,
  });

  /// `@@ -a,b +c,d @@`
  String get header {
    final oldCount = lines.where((l) => !l.isAdded).length;
    final newCount = lines.where((l) => !l.isRemoved).length;
    return '@@ -$oldStart,$oldCount +$newStart,$newCount @@';
  }
}

/// Above this many lines the O(n·m) table is not worth the memory; callers get an
/// empty hunk list plus [TextDiff.tooLarge] so the UI can fall back to showing
/// the files side by side.
const int diffLineLimit = 2000;

/// A computed diff.
class TextDiff {
  final List<DiffHunk> hunks;

  /// True when the inputs exceeded [diffLineLimit] and [hunks] is incomplete.
  final bool tooLarge;

  const TextDiff({required this.hunks, this.tooLarge = false});

  bool get hasChanges => hunks.isNotEmpty;
}

/// Computes a unified diff of [before] → [after] with [context] lines around
/// each change.
TextDiff computeTextDiff(String before, String after, {int context = 3}) {
  if (before == after) {
    return const TextDiff(hunks: []);
  }
  final oldLines = _splitLines(before);
  final newLines = _splitLines(after);
  if (oldLines.length > diffLineLimit || newLines.length > diffLineLimit) {
    return const TextDiff(hunks: [], tooLarge: true);
  }

  // Classic LCS table over line indices.
  final n = oldLines.length;
  final m = newLines.length;
  final lcs = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      lcs[i][j] = oldLines[i] == newLines[j]
          ? lcs[i + 1][j + 1] + 1
          : (lcs[i + 1][j] >= lcs[i][j + 1] ? lcs[i + 1][j] : lcs[i][j + 1]);
    }
  }

  // Walk the table producing a flat edit script.
  final script = <_Edit>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (oldLines[i] == newLines[j]) {
      script.add(_Edit(DiffLine(' ', oldLines[i]), i + 1, j + 1));
      i++;
      j++;
    } else if (lcs[i + 1][j] >= lcs[i][j + 1]) {
      script.add(_Edit(DiffLine('-', oldLines[i]), i + 1, j + 1));
      i++;
    } else {
      script.add(_Edit(DiffLine('+', newLines[j]), i + 1, j + 1));
      j++;
    }
  }
  while (i < n) {
    script.add(_Edit(DiffLine('-', oldLines[i]), i + 1, j + 1));
    i++;
  }
  while (j < m) {
    script.add(_Edit(DiffLine('+', newLines[j]), i + 1, j + 1));
    j++;
  }

  return TextDiff(hunks: _toHunks(script, context));
}

class _Edit {
  final DiffLine line;
  final int oldLine;
  final int newLine;

  const _Edit(this.line, this.oldLine, this.newLine);
}

List<DiffHunk> _toHunks(List<_Edit> script, int context) {
  // Indices of changed entries, merged into ranges with context.
  final changed = <int>[];
  for (var i = 0; i < script.length; i++) {
    if (!script[i].line.isContext) changed.add(i);
  }
  if (changed.isEmpty) return [];

  final ranges = <({int start, int end})>[];
  var start = changed.first - context;
  var end = changed.first + context;
  for (final idx in changed.skip(1)) {
    final nextStart = idx - context;
    final nextEnd = idx + context;
    if (nextStart <= end + 1) {
      end = nextEnd;
    } else {
      ranges.add((start: start, end: end));
      start = nextStart;
      end = nextEnd;
    }
  }
  ranges.add((start: start, end: end));

  final hunks = <DiffHunk>[];
  for (final range in ranges) {
    final from = range.start.clamp(0, script.length - 1);
    final to = range.end.clamp(from, script.length - 1);
    final slice = script.sublist(from, to + 1);
    final first = slice.first;
    hunks.add(
      DiffHunk(
        oldStart: first.oldLine,
        newStart: first.newLine,
        lines: [for (final e in slice) e.line],
      ),
    );
  }
  return hunks;
}

/// Splits on `\n`, dropping a `\r` left by CRLF so the dialog does not render
/// stray carriage returns. A trailing newline does not produce a phantom line.
List<String> _splitLines(String text) {
  if (text.isEmpty) return const [];
  final raw = text.split('\n');
  if (raw.isNotEmpty && raw.last.isEmpty) raw.removeLast();
  return [
    for (final line in raw)
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
  ];
}

/// Renders [diff] back to unified-diff text (used by tests and any future
/// "copy diff" affordance).
String renderUnifiedDiff(TextDiff diff) {
  final out = StringBuffer();
  for (final hunk in diff.hunks) {
    out.writeln(hunk.header);
    for (final line in hunk.lines) {
      out.writeln('${line.kind}${line.text}');
    }
  }
  return out.toString();
}

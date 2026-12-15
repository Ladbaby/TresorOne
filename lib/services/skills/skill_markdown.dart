/// Reading a `SKILL.md`'s front matter, and writing one from scratch.
///
/// A skill is a folder with a `SKILL.md` in it, and that file starts with a
/// YAML front matter block:
///
/// ```markdown
/// ---
/// name: my-skill
/// description: Writes release notes. Use when asked for a changelog.
/// ---
///
/// # my-skill
///
/// Write what the agent should do when this skill is used.
/// ```
///
/// **Read-only on the existing block.** This scanner reads the five keys the
/// agents care about and never rewrites them; editing a `SKILL.md` through
/// TresorOne writes the whole text the user approved in the diff dialog, byte
/// for byte. Using a real YAML parser here would re-serialize the block and drop
/// the user's ordering, quoting and comments for what is, at most, a
/// description change — the same reasoning [yaml_top_edit.dart] states.
///
/// The opposite of tolerant: a block that does not read as YAML is *not* an
/// error, it is a tag. A wrongly-typed value leaves every other field read,
/// mirroring magpie's `parseMeta`.
library;

/// The parsed front matter of a `SKILL.md`.
class SkillMeta {
  /// Raw `name` as written, trimmed. Empty when unsaid or unreadable.
  final String name;

  /// `description`, whitespace-collapsed. Empty when unsaid or unreadable.
  final String description;

  /// `disable-model-invocation: true` — the agent only loads it when typed.
  final bool manual;

  /// `user-invocable`. Defaults true; [hasUserInvocable] tells the two apart.
  final bool userInvocable;
  final bool hasUserInvocable;

  /// `argument-hint`, verbatim.
  final String argumentHint;

  /// Non-null when the block could not be read as YAML at all.
  final String? error;

  /// False when the file has no `---` block, which is legal: it is then just a
  /// markdown file, and the skill is named by its folder.
  final bool hasFrontmatter;

  const SkillMeta({
    this.name = '',
    this.description = '',
    this.manual = false,
    this.userInvocable = true,
    this.hasUserInvocable = false,
    this.argumentHint = '',
    this.error,
    this.hasFrontmatter = false,
  });
}

/// The keys we recognise. Anything else in the block is ignored, not an error —
/// real skills carry `license`, `metadata`, `allowed-tools`, version maps.
const _knownKeys = {
  'name',
  'description',
  'disable-model-invocation',
  'user-invocable',
  'argument-hint',
};

/// Reads the front matter of [text].
///
/// Never throws. A file with no block yields [SkillMeta.hasFrontmatter] false; a
/// block that cannot be read yields an [SkillMeta.error] **and** whatever fields
/// were understood before the failure.
SkillMeta parseSkillMeta(String text) {
  // Normalise before looking for the delimiters so a Windows file reads the
  // same as a Unix one; the caller's own text is never modified.
  final normalised = text.replaceAll('\r\n', '\n');
  if (!normalised.startsWith('---\n') && normalised.trimRight() != '---') {
    return const SkillMeta();
  }
  final lines = normalised.split('\n');

  // The terminator is a line that is exactly `---`. Deliberately tighter than
  // magpie's `strings.Cut(rest, "\n---")`, which would also match `----foo`.
  var end = -1;
  for (var i = 1; i < lines.length; i++) {
    if (lines[i].trim() == '---') {
      end = i;
      break;
    }
  }
  if (end < 0) {
    return const SkillMeta(
      hasFrontmatter: true,
      error: 'unterminated front matter',
    );
  }

  var name = '';
  var description = '';
  var manual = false;
  var userInvocable = true;
  var hasUserInvocable = false;
  var argumentHint = '';
  String? error;

  var i = 1;
  while (i < end) {
    final raw = lines[i];
    if (raw.trim().isEmpty || raw.trimLeft().startsWith('#')) {
      i++;
      continue;
    }
    // A top-level key starts at column 0. Anything indented here is a
    // continuation we already consumed, or junk.
    if (raw.startsWith(' ') || raw.startsWith('\t')) {
      i++;
      continue;
    }
    final colon = raw.indexOf(':');
    if (colon <= 0) {
      error ??= 'line ${i + 1} is not a "key: value" pair';
      i++;
      continue;
    }
    final key = raw.substring(0, colon).trim();
    final rest = raw.substring(colon + 1).trim();

    if (!_knownKeys.contains(key)) {
      // Unknown key. Skip its value, including a nested block, and move on.
      i++;
      while (i < end &&
          (lines[i].trim().isEmpty ||
              lines[i].startsWith(' ') ||
              lines[i].startsWith('\t'))) {
        i++;
      }
      continue;
    }

    // A block scalar (`>`, `>-`, `|`, `|-`, `|+`) followed by an indented
    // paragraph is how long descriptions get written; folding it is required,
    // not optional.
    if (rest.isEmpty || _isBlockIndicator(rest)) {
      final collected = <String>[];
      i++;
      while (i < end &&
          (lines[i].trim().isEmpty ||
              lines[i].startsWith(' ') ||
              lines[i].startsWith('\t'))) {
        collected.add(lines[i]);
        i++;
      }
      final value = _readBlockScalar(rest, collected);
      switch (key) {
        case 'name':
          name = value;
        case 'description':
          description = value;
        case 'argument-hint':
          argumentHint = value;
      }
      continue;
    }

    final value = _unquote(rest);
    switch (key) {
      case 'name':
        name = value;
      case 'description':
        description = value;
      case 'argument-hint':
        argumentHint = value;
      case 'disable-model-invocation':
        // A wrongly-typed value is "not said", never a crash and never a flip
        // of the other fields.
        manual = _boolOf(value) ?? false;
      case 'user-invocable':
        final parsed = _boolOf(value);
        if (parsed != null) {
          userInvocable = parsed;
          hasUserInvocable = true;
        }
    }
    i++;
  }

  return SkillMeta(
    name: name.trim(),
    // magpie's strings.Fields collapse: a folded block, a wrapped line and a
    // quoted multi-line all describe one sentence.
    description: description.split(RegExp(r'\s+')).join(' ').trim(),
    manual: manual,
    userInvocable: userInvocable,
    hasUserInvocable: hasUserInvocable,
    argumentHint: argumentHint.trim(),
    error: error,
    hasFrontmatter: true,
  );
}

bool _isBlockIndicator(String value) =>
    value == '>' ||
    value == '>-' ||
    value == '>+' ||
    value == '|' ||
    value == '|-' ||
    value == '|+';

/// The text of a block scalar, given its indicator and the indented lines.
///
/// `>` folds (newlines become spaces), `|` keeps them; a trailing `-` strips the
/// final newline, `+` keeps it. We only need the value, so the exact number of
/// trailing newlines matters less than the words being right.
String _readBlockScalar(String indicator, List<String> lines) {
  final folded = indicator.startsWith('>');
  final indent = _commonIndent(lines);
  final body = [
    for (final line in lines)
      if (line.trim().isEmpty) '' else line.substring(_cut(line, indent)),
  ];
  // Drop trailing blank lines either way; the caller trims.
  while (body.isNotEmpty && body.last.isEmpty) {
    body.removeLast();
  }
  if (folded) {
    return body.map((l) => l.trim()).where((l) => l.isNotEmpty).join(' ');
  }
  return body.join('\n');
}

int _commonIndent(List<String> lines) {
  int? indent;
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    var n = 0;
    while (n < line.length && (line[n] == ' ' || line[n] == '\t')) {
      n++;
    }
    indent = indent == null ? n : (n < indent ? n : indent);
  }
  return indent ?? 0;
}

int _cut(String line, int indent) =>
    line.length <= indent ? line.length : indent;

bool? _boolOf(String value) {
  switch (value.toLowerCase()) {
    case 'true':
    case 'yes':
    case 'on':
      return true;
    case 'false':
    case 'no':
    case 'off':
      return false;
    default:
      return null;
  }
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

/// The body of a `SKILL.md` with its front matter stripped, for rendering.
///
/// A raw `---` renders as a horizontal rule and the YAML as prose, so the reader
/// shows the block separately and hands this to the markdown renderer. When
/// there is no block the text is returned unchanged.
String skillBody(String text) {
  final normalised = text.replaceAll('\r\n', '\n');
  if (!normalised.startsWith('---\n')) return text;
  final lines = normalised.split('\n');
  for (var i = 1; i < lines.length; i++) {
    if (lines[i].trim() == '---') {
      return lines.sublist(i + 1).join('\n').trimLeft();
    }
  }
  return text;
}

// ============================================================================
// Names
// ============================================================================

/// The longest a skill folder name may be.
const int maxSkillNameLength = 64;

/// The longest a skill description may be, in runes.
const int maxSkillDescriptionLength = 1024;

/// The body a newly created skill gets after its heading.
const String defaultSkillBody =
    'Write what the agent should do when this skill is used.\n';

/// [name] reduced to what a folder name can hold: ASCII letters, digits, `-`
/// and `_`; runs of anything else become one `-`; the ends are trimmed; capped at
/// [maxSkillNameLength]. Mirrors magpie's `fitName`.
String fitSkillName(String name) {
  final out = StringBuffer();
  var lastDash = false;
  for (final rune in name.runes) {
    final ch = String.fromCharCode(rune);
    final ok =
        (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        ch == '-' ||
        ch == '_';
    if (ok) {
      out.write(ch);
      lastDash = false;
    } else if (!lastDash) {
      out.write('-');
      lastDash = true;
    }
  }
  var result = out.toString();
  while (result.startsWith('-')) {
    result = result.substring(1);
  }
  while (result.endsWith('-')) {
    result = result.substring(0, result.length - 1);
  }
  if (result.length > maxSkillNameLength) {
    result = result.substring(0, maxSkillNameLength);
  }
  return result;
}

/// True when sanitising [name] would lose a letter or a digit.
///
/// A name written in a script that is not ASCII — a Chinese skill name, say —
/// collapses to nothing useful, so the folder name must win instead of the
/// frontmatter. Magpie found 35 such skills collapsing to 16 names this way.
bool dropsLetters(String name) {
  for (final rune in name.runes) {
    if (rune >= 0x80 && _isLetterOrDigit(rune)) return true;
  }
  return false;
}

/// Rough letter/digit test for non-ASCII runes.
///
/// Deliberately generous: this only decides "the folder name should win", and a
/// false positive costs nothing while a false negative renames someone's skill
/// to a single dash.
bool _isLetterOrDigit(int rune) {
  // CJK, kana, hangul, Cyrillic, Greek, Arabic, Hebrew and the accented Latin
  // ranges all sit above 0x80 and below the symbol blocks.
  if (rune >= 0x00C0 && rune <= 0x024F) return true;
  if (rune >= 0x0370 && rune <= 0x05FF) return true;
  if (rune >= 0x0600 && rune <= 0x06FF) return true;
  if (rune >= 0x0900 && rune <= 0x0DFF) return true;
  if (rune >= 0x0E00 && rune <= 0x0EFF) return true;
  if (rune >= 0x3040 && rune <= 0x30FF) return true;
  if (rune >= 0x3400 && rune <= 0x4DBF) return true;
  if (rune >= 0x4E00 && rune <= 0x9FFF) return true;
  if (rune >= 0xAC00 && rune <= 0xD7AF) return true;
  if (rune >= 0xF900 && rune <= 0xFAFF) return true;
  return false;
}

/// The name a skill goes by, given its folder and its front matter.
///
/// The front matter's `name` wins when it survives sanitising; when it would
/// lose letters, or sanitises to nothing, the folder name is used. Mirrors
/// magpie's `nameFor`.
String skillNameFor({required String folderName, required SkillMeta meta}) {
  final declared = meta.name.trim();
  if (declared.isEmpty) return folderName;
  if (dropsLetters(declared)) return folderName;
  final fitted = fitSkillName(declared);
  if (fitted.isEmpty) return folderName;
  return fitted;
}

/// Names the library folder cannot hold, because the library root *is* the
/// skills container here (magpie nests skills one level deeper and does not have
/// this problem).
const _reservedSkillNames = {'library.json', 'backups', '.tresor-skills'};

/// Why [name] cannot be a skill's folder name, or null when it can.
///
/// Returns a short machine-readable kind, not a sentence: the caller localizes.
/// One of `empty`, `separator`, `dot`, `badChars`, `reserved`.
String? checkSkillName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'empty';
  if (trimmed == '.' || trimmed == '..') return 'dot';
  if (trimmed.contains('/') || trimmed.contains('\\')) return 'separator';
  if (trimmed.startsWith('.')) return 'reserved';
  if (_reservedSkillNames.contains(trimmed.toLowerCase())) return 'reserved';
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(trimmed)) return 'badChars';
  if (trimmed.length > maxSkillNameLength) return 'badChars';
  return null;
}

// ============================================================================
// Emit
// ============================================================================

/// A brand-new `SKILL.md`, in the shape magpie's `createSkill` writes.
///
/// [name] must already have passed [checkSkillName]: a name that cannot be a
/// folder name cannot be a YAML key here either.
String emitSkillMarkdown({
  required String name,
  required String description,
  String body = defaultSkillBody,
}) {
  final collapsed = description.split(RegExp(r'\s+')).join(' ').trim();
  final renderedDescription = _renderScalar(collapsed);
  final out = StringBuffer()
    ..write('---\n')
    ..write('name: $name\n')
    ..write('description: $renderedDescription\n')
    ..write('---\n')
    ..write('\n')
    ..write('# $name\n')
    ..write('\n');
  final normalised = body.replaceAll('\r\n', '\n');
  if (normalised.isNotEmpty) {
    out.write(normalised);
    if (!normalised.endsWith('\n')) out.write('\n');
  }
  return out.toString();
}

/// Quotes a scalar only when the plain form would be misread.
///
/// Same predicate [yaml_top_edit.dart] uses: a `: `, a leading indicator
/// character, a trailing space, or a token that parses as something else. A
/// description is almost never one of those, and quoting it anyway would make
/// every generated file uglier than a hand-written one.
String _renderScalar(String value) {
  if (value.isEmpty) return '""';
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

/// The opening sentence of a skill description, for a one-line row.
///
/// A `SKILL.md` description is written for an agent to read — two or three
/// sentences telling it when to reach for this skill — and the whole block is
/// far too long for a list. The first sentence says what the skill *is*, so
/// that is what a row shows; the reader still shows the whole description.
///
/// A description with no sentence break comes back whole. A full stop that is
/// not an end — a single-letter initial, or `e.g.`/`i.e.`/`etc.`/`vs.` — is
/// stepped over rather than cut at.
String firstSentence(String description) {
  final text = description.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return '';
  for (final match in RegExp(r'[.!?](?=\s|$)').allMatches(text)) {
    final word = text.substring(0, match.start).split(' ').last;
    if (word.length == 1 ||
        const {'e.g', 'i.e', 'etc', 'vs'}.contains(word.toLowerCase())) {
      continue;
    }
    return text.substring(0, match.end);
  }
  return text;
}

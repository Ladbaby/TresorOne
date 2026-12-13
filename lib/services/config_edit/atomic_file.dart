import 'dart:convert';
import 'dart:io';

/// A config file as read from disk, with the bits we must round-trip preserved.
///
/// `writeConfigFileAtomic` takes one of these and a replacement body so that the
/// BOM, line endings and (implicitly) everything else the caller did not touch
/// survive unchanged. Reading a file never normalizes it.
class ConfigDocument {
  /// Absolute path.
  final String path;

  /// Decoded contents with the BOM stripped. Edits are splices against this
  /// string, so it must be the exact on-disk text or the offsets lie.
  final String text;

  /// The file started with a UTF-8 BOM.
  final bool hasBom;

  /// The file's dominant line ending is CRLF. Used when inserting new lines so
  /// a Windows config does not end up with mixed endings.
  final bool crlf;

  /// False when the file did not exist; [text] is then empty and an apply
  /// creates it.
  final bool exists;

  const ConfigDocument({
    required this.path,
    required this.text,
    this.hasBom = false,
    this.crlf = false,
    this.exists = true,
  });

  /// Line ending to use for inserted lines.
  String get newline => crlf ? '\r\n' : '\n';

  /// Split into lines, dropping the terminators, keeping indices meaningful for
  /// line-oriented editors.
  List<String> get lines => const LineSplitter().convert(text);

  ConfigDocument withText(String replacement) => ConfigDocument(
    path: path,
    text: replacement,
    hasBom: hasBom,
    crlf: crlf,
    exists: exists,
  );
}

/// Reads [path] without normalizing anything. A missing file yields
/// `exists: false` rather than throwing: adapters treat "absent" as a valid
/// state (the field was never set, and a revert must keep it absent).
Future<ConfigDocument> readConfigDocument(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    return ConfigDocument(path: path, text: '', exists: false);
  }
  // Read bytes so a UTF-8 BOM survives: the UTF-8 decoder drops it, and a
  // dropped BOM turns into a whole-file diff on the next write.
  final bytes = await file.readAsBytes();
  final hasBom =
      bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF;
  final text = utf8.decode(
    hasBom ? bytes.sublist(3) : bytes,
    allowMalformed: true,
  );
  return ConfigDocument(
    path: path,
    text: text,
    hasBom: hasBom,
    crlf: _isCrlf(text),
    exists: true,
  );
}

/// True when the text's first line break is CRLF. Files with a single ending
/// style are the norm; a mixed file keeps whichever comes first so we do not
/// rewrite the whole thing.
bool _isCrlf(String text) {
  final nl = text.indexOf('\n');
  return nl > 0 && text.codeUnitAt(nl - 1) == 0x0D;
}

/// Writes [body] over the file described by [original], preserving its BOM.
///
/// Writes a sibling temp file and renames it into place: an in-place
/// `writeAsString` truncates first, so a crash mid-write would leave a 0-byte
/// config. On Windows `rename` refuses to replace an existing file, hence the
/// delete-then-rename fallback; the tiny non-atomic window that opens is
/// covered by [createBeforeTresorCopy].
///
/// Throws [ConfigFileLockedException] when the target cannot be replaced
/// (typically an editor holding the file open on Windows).
Future<void> writeConfigDocumentAtomic(
  ConfigDocument original,
  String body,
) async {
  final file = File(original.path);
  final dir = file.parent;
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }

  final payload = original.hasBom ? '\uFEFF$body' : body;
  final tmp = File('${dir.path}/.${_basename(original.path)}.tresor.tmp');
  try {
    await tmp.writeAsString(payload, flush: true);
  } on FileSystemException catch (e) {
    throw ConfigFileLockedException(original.path, e);
  }

  try {
    await tmp.rename(original.path);
  } on FileSystemException {
    // Windows: MoveFileEx without MOVEFILE_REPLACE_EXISTING. Drop the target
    // first. A concurrent reader may briefly see "no file"; the before-copy is
    // the recovery path.
    try {
      if (await file.exists()) await file.delete();
      await tmp.rename(original.path);
    } on FileSystemException catch (e) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } on FileSystemException {
        // Best effort; a stale temp file is harmless.
      }
      throw ConfigFileLockedException(original.path, e);
    }
  }
}

/// Copies the pristine file aside as `<name>.before-tresor` the first time we
/// touch it. Never overwrites an existing copy: the earliest snapshot is the
/// one worth keeping.
Future<void> createBeforeTresorCopy(ConfigDocument original) async {
  if (!original.exists) return;
  final backup = File('${original.path}.before-tresor');
  if (await backup.exists()) return;
  try {
    await File(original.path).copy(backup.path);
  } on FileSystemException {
    // A missing backup must not block the apply; the stash still restores.
  }
}

String _basename(String path) {
  final i = path.lastIndexOf(Platform.isWindows ? '\\' : '/');
  final j = Platform.isWindows ? path.lastIndexOf('/') : -1;
  final cut = i > j ? i : j;
  return cut >= 0 ? path.substring(cut + 1) : path;
}

/// The target config file could not be replaced.
class ConfigFileLockedException implements Exception {
  final String path;
  final Object cause;

  const ConfigFileLockedException(this.path, this.cause);

  @override
  String toString() =>
      'ConfigFileLockedException: cannot write $path (is an editor holding it '
      'open?) — $cause';
}

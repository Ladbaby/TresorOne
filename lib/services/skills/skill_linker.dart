/// Getting a skill's folder into an agent's `skills` directory, and taking it
/// back out again — without ever touching something we did not put there.
///
/// Three tiers, tried in order:
///
/// 1. **Symlink.** `Link.create` on macOS/Linux is a real symlink; on Windows it
///    is a *true* symlink too, which needs Developer Mode or an elevated
///    process. It succeeds for most desktop users and is preferred because an
///    edit in the library is immediately seen by the agent.
/// 2. **Junction (Windows only).** When tier 1 fails for lack of privilege,
///    `mklink /J` needs none, so it usually works. A junction needs a local NTFS
///    volume — a library on a network share cannot be junctioned, which is why
///    there is a third tier at all.
/// 3. **Marked copy.** Write a `.tresor-skills` marker naming the library folder
///    and a hash, then copy the tree. Slower and stale after an edit, but it
///    always works.
///
/// Ownership is what makes removal safe. A link is ours when its target is the
/// library's folder; a folder is ours only when its marker names *this* skill. A
/// plain folder with the skill's name is the user's, and is never replaced or
/// deleted — that case is reported instead.
library;

import 'dart:io';

import '../../models/skill.dart';

/// The marker file a copied skill carries.
const String skillMarkerFile = '.tresor-skills';

/// One write attempt's outcome.
enum LinkOutcome {
  /// A link (or junction) now points at the library folder.
  linked,

  /// A marked copy was made instead.
  copied,

  /// The agent already had its own entry there. Nothing was written.
  foreign,

  /// Every tier failed; see the message.
  failed,
}

class LinkResult {
  final LinkOutcome outcome;
  final String path;

  /// Why it failed, or why a copy was made.
  final String? detail;

  const LinkResult(this.outcome, this.path, {this.detail});

  bool get ok => outcome == LinkOutcome.linked || outcome == LinkOutcome.copied;
}

/// True when [path] exists as *something* — a file, a directory or a link.
bool _existsAny(String path) {
  if (Link(path).existsSync()) return true;
  if (Directory(path).existsSync()) return true;
  if (File(path).existsSync()) return true;
  return false;
}

String _basename(String path) {
  final fwd = path.lastIndexOf('/');
  final back = path.lastIndexOf('\\');
  final cut = fwd > back ? fwd : back;
  return cut >= 0 ? path.substring(cut + 1) : path;
}

String _parentOf(String path) {
  final fwd = path.lastIndexOf('/');
  final back = path.lastIndexOf('\\');
  final cut = fwd > back ? fwd : back;
  return cut > 0 ? path.substring(0, cut) : '';
}

String _normTarget(String path) {
  return path
      .replaceAll('\\', '/')
      .replaceAll(RegExp(r'/+$'), '')
      .toLowerCase();
}

/// What [path] currently is, for a skill called [skillName] coming from
/// [libraryDir].
///
/// [recordedHash] is the hash the index remembers for the copy we last wrote, so
/// a copy the library has since moved past can be reported as [stale].
Future<SkillPlacement> detectPlacement({
  required String targetId,
  required String path,
  required String libraryDir,
  required String skillName,
  String recordedHash = '',
  String libraryHash = '',
}) async {
  final link = Link(path);
  if (link.existsSync()) {
    String target;
    try {
      target = link.targetSync();
    } on FileSystemException {
      target = '';
    }
    final ours = _normTarget(target) == _normTarget(libraryDir);
    return SkillPlacement(
      targetId: targetId,
      path: path,
      kind: ours ? PlacementKind.oursLink : PlacementKind.foreign,
    );
  }

  final dir = Directory(path);
  if (dir.existsSync()) {
    final marker = File('$path${Platform.pathSeparator}$skillMarkerFile');
    if (marker.existsSync()) {
      final text = _readMarker(marker);
      // The marker names the folder we copied from. A renamed folder must not
      // claim to be a different skill, so the name is checked too.
      final from = _markerSource(text);
      final recorded = _markerHash(text);
      final oursFrom = _normTarget(from) == _normTarget(libraryDir);
      final oursName = _basename(from).toLowerCase() == skillName.toLowerCase();
      if (oursFrom && oursName) {
        final stale =
            libraryHash.isNotEmpty &&
            (recorded.isEmpty
                ? recordedHash != libraryHash
                : recorded != libraryHash);
        return SkillPlacement(
          targetId: targetId,
          path: path,
          kind: PlacementKind.oursCopy,
          stale: stale,
        );
      }
    }
    return SkillPlacement(
      targetId: targetId,
      path: path,
      kind: PlacementKind.foreign,
    );
  }

  return SkillPlacement(
    targetId: targetId,
    path: path,
    kind: PlacementKind.absent,
  );
}

String _readMarker(File marker) {
  try {
    return marker.readAsStringSync();
  } on FileSystemException {
    return '';
  }
}

/// The `copied from <path>` line's path, or '' when the marker is unreadable.
String _markerSource(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.startsWith('copied from ')) {
      // `copied from <dir> by TresorOne` — a path may contain spaces, so cut on
      // the trailing marker rather than on whitespace.
      final rest = trimmed.substring('copied from '.length);
      final by = rest.indexOf(' by TresorOne');
      return (by >= 0 ? rest.substring(0, by) : rest).trim();
    }
  }
  return '';
}

String _markerHash(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.startsWith('hash ')) return trimmed.substring(5).trim();
  }
  return '';
}

String _markerBody(String libraryDir, String hash) =>
    'copied from $libraryDir by TresorOne, and copied again when it changes\n'
    'hash $hash\n';

/// Puts the skill at [libraryDir] at [path], following the link ladder.
///
/// [forceCopy] skips the two link tiers — for an agent known not to follow
/// links. [hash] is written into a copy's marker so a later scan can tell a stale
/// copy from a current one.
Future<LinkResult> ensureSkillAt({
  required String path,
  required String libraryDir,
  required String hash,
  bool forceCopy = false,
}) async {
  final existing = await detectPlacement(
    targetId: '',
    path: path,
    libraryDir: libraryDir,
    skillName: _basename(libraryDir),
    libraryHash: hash,
  );

  switch (existing.kind) {
    case PlacementKind.foreign:
      // Someone else's entry. Say so and write nothing.
      return LinkResult(
        LinkOutcome.foreign,
        path,
        detail: 'a folder of your own is already there',
      );
    case PlacementKind.oursLink:
      return LinkResult(LinkOutcome.linked, path);
    case PlacementKind.oursCopy:
      if (!existing.stale && existing.kind == PlacementKind.oursCopy) {
        // A current copy is already in place. Re-copying every scan would churn
        // the filesystem for nothing.
        final marker = File('$path${Platform.pathSeparator}$skillMarkerFile');
        if (_markerHash(_readMarker(marker)) == hash) {
          return LinkResult(LinkOutcome.copied, path);
        }
      }
      _removeExisting(path);
    case PlacementKind.absent:
      break;
  }

  final parent = _parentOf(path);
  if (parent.isNotEmpty) {
    try {
      Directory(parent).createSync(recursive: true);
    } on FileSystemException catch (e) {
      return LinkResult(
        LinkOutcome.failed,
        path,
        detail: 'could not create ${parent}: ${e.message}',
      );
    }
  }

  if (!forceCopy) {
    final linked = await _tryLinkTiers(path: path, libraryDir: libraryDir);
    if (linked == null) return LinkResult(LinkOutcome.linked, path);
  }

  // Tier 3: a marked copy.
  try {
    _copyTree(source: libraryDir, dest: path);
    File('$path${Platform.pathSeparator}$skillMarkerFile')
      ..writeAsStringSync(_markerBody(libraryDir, hash));
    return LinkResult(LinkOutcome.copied, path);
  } on FileSystemException catch (e) {
    // Clean up a half-written copy so the next scan does not see a broken
    // folder carrying our marker.
    try {
      final partial = Directory(path);
      if (partial.existsSync()) partial.deleteSync(recursive: true);
    } on FileSystemException {
      // Best effort.
    }
    return LinkResult(
      LinkOutcome.failed,
      path,
      detail: 'could not copy: ${e.message}',
    );
  }
}

/// Puts a link to [target] at [path], through the same three tiers
/// [ensureSkillAt] uses.
///
/// This is the *library side* of a link: adopting a skill kept in
/// `~/.agents/skills` leaves the folder where it is and links the library to
/// it. The folder is the user's and stays theirs, so a link is only ever made,
/// never a copy of their folder into ours. Returns null on success, or the last
/// error when every tier failed.
Future<String?> linkFolderAt({
  required String path,
  required String target,
}) async {
  final parent = _parentOf(path);
  if (parent.isNotEmpty) {
    try {
      Directory(parent).createSync(recursive: true);
    } on FileSystemException catch (e) {
      return 'could not create ${parent}: ${e.message}';
    }
  }
  if (_exists(path)) _removeExisting(path);
  return _tryLinkTiers(path: path, libraryDir: target);
}

bool _exists(String path) =>
    Link(path).existsSync() ||
    Directory(path).existsSync() ||
    File(path).existsSync();

/// Tries the two link tiers. Returns null on success, or the last error when
/// both failed and a copy should be attempted.
Future<String?> _tryLinkTiers({
  required String path,
  required String libraryDir,
}) async {
  try {
    // Windows creates a true symlink here, which needs Developer Mode or an
    // elevated process; macOS and Linux have no such restriction.
    await Link(path).create(libraryDir);
    return null;
  } on FileSystemException catch (e) {
    if (!Platform.isWindows) return e.message;
  }

  // Tier 2. `mklink` is the only privilege-free way to make a directory link on
  // NTFS. It is a cmd built-in, so it needs `cmd /c`; both paths are ours, so
  // there is nothing user-supplied to interpolate.
  try {
    final result = await Process.run('cmd', [
      '/c',
      'mklink',
      '/J',
      path,
      libraryDir,
    ]);
    // mklink's stdout is localised — judge by the exit code and, more
    // importantly, by whether the link is actually there.
    if (result.exitCode == 0 && Link(path).existsSync()) return null;
    return 'mklink exited ${result.exitCode}';
  } on ProcessException catch (e) {
    return e.message;
  }
}

/// Deletes whatever is at [path], link or folder, without following a link.
///
/// Only ever called for an entry [detectPlacement] already called ours.
void _removeExisting(String path) {
  final link = Link(path);
  if (link.existsSync()) {
    try {
      link.deleteSync();
    } on FileSystemException {
      // Fall through to the directory delete: on Windows a junction is a link
      // to Dart but deleting it via Link can report it missing.
    }
  }
  final dir = Directory(path);
  if (dir.existsSync()) {
    // Recursive delete does not follow links, so deleting a junction removes
    // only the junction, never the library folder behind it.
    dir.deleteSync(recursive: true);
  }
  final file = File(path);
  if (file.existsSync()) file.deleteSync();
}

/// Copies [source] to [dest], skipping symlinks and the marker file.
///
/// A symlink *inside* a skill is skipped rather than dereferenced: copying a
/// user's stray link is how you end up copying all of `/usr`.
void _copyTree({required String source, required String dest}) {
  final from = Directory(source);
  Directory(dest).createSync(recursive: true);
  for (final entity in from.listSync(followLinks: false)) {
    final name = _basename(entity.path);
    if (name == skillMarkerFile) continue;
    final to = '$dest${Platform.pathSeparator}$name';
    if (entity is Link) continue;
    if (entity is Directory) {
      _copyTree(source: entity.path, dest: to);
    } else if (entity is File) {
      entity.copySync(to);
    }
  }
}

/// Takes our entry at [placement] away.
///
/// Returns true when something was removed. A [PlacementKind.foreign] entry is
/// left alone and reported false, so "delete this skill" can never eat a folder
/// TresorOne did not create.
bool liftPlacement(SkillPlacement placement) {
  if (!placement.isOurs) return false;
  if (!_existsAny(placement.path)) return false;
  _removeExisting(placement.path);
  return true;
}

/// A 64-bit FNV-1a digest of the skill folder, as 16 hex characters.
///
/// Hand-rolled because `crypto` is not a dependency and a hash only has to notice
/// that a copy is out of date, not resist an attacker. Fed the relative path and
/// the bytes of every file, in sorted order, so it is stable across runs and
/// sensitive to a rename.
String hashDir(String dir) {
  var hash = 0xcbf29ce484222325;
  const prime = 0x100000001b3;
  final root = Directory(dir);
  final entries = <(String, String)>[];
  _collectFiles(root, '', entries);
  entries.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (rel, path) in entries) {
    for (final unit in rel.codeUnits) {
      hash = (hash ^ unit) * prime;
      hash &= 0xFFFFFFFFFFFFFFFF;
    }
    List<int> bytes;
    try {
      bytes = File(path).readAsBytesSync();
    } on FileSystemException {
      continue;
    }
    for (final byte in bytes) {
      hash = (hash ^ byte) * prime;
      hash &= 0xFFFFFFFFFFFFFFFF;
    }
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

void _collectFiles(Directory dir, String prefix, List<(String, String)> out) {
  List<FileSystemEntity> entities;
  try {
    entities = dir.listSync(followLinks: false);
  } on FileSystemException {
    return;
  }
  for (final entity in entities) {
    final name = _basename(entity.path);
    if (name == skillMarkerFile) continue;
    final rel = prefix.isEmpty ? name : '$prefix/$name';
    if (entity is Directory) {
      _collectFiles(entity, rel, out);
    } else if (entity is File) {
      out.add((rel, entity.path));
    }
  }
}

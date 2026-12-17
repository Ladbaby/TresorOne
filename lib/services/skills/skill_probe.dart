/// Finding skills in a source the user typed, and installing the ones they pick.
///
/// A source is one of three things:
///
/// - **a folder on this machine** — scanned directly, installed by linking the
///   library entry at it so an edit in either place is live;
/// - **a GitHub repository** — fetched as a tarball over `package:http` and
///   unpacked with `package:archive`. One GET, no API token, no rate limit, no
///   shell-out;
/// - **any other git repository** — cloned with the machine's own `git`, which
///   is why the address has to be on PATH and why a missing git is a message and
///   not a crash.
///
/// The safety rules on the git address are magpie's: the address is *data*,
/// passed after `--` and never through a shell, and transports that run a command
/// are refused outright.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

import '../../models/client_profile.dart' show HostPaths;
import '../../models/skill.dart';
import 'skill_markdown.dart';
import 'skills_service.dart' show maxSkillFolderBytes;

/// The largest a source's download may be.
const int maxProbeDownloadBytes = 100 * 1024 * 1024;

/// The largest a skill folder inside a source may be.
const int maxProbeSkillBytes = maxSkillFolderBytes;

/// The most candidates one probe will report.
const int maxProbeCandidates = 200;

/// How deep into a source we look for a `SKILL.md`.
const int maxProbeDepth = 8;

/// The directories we never descend into.
const _skipped = {'.git', 'node_modules', '__pycache__', '.venv', 'venv'};

/// One skill found in a source.
class SkillCandidate {
  /// The folder's path relative to the source root, with `/` separators. Empty
  /// when the source *is* the skill folder.
  final String path;

  /// The name the candidate would get in the library.
  final String name;

  final String description;

  final bool manual;

  /// Total bytes of the candidate's folder.
  final int bytes;

  /// True when the library already has a skill of this name.
  final bool have;

  const SkillCandidate({
    required this.path,
    required this.name,
    required this.description,
    this.manual = false,
    this.bytes = 0,
    this.have = false,
  });
}

/// What a probe found, plus the temp folder the candidates were read from.
class SkillProbeResult {
  final String source;

  final List<SkillCandidate> candidates;

  /// Where the source was unpacked to. The caller deletes it when done.
  final String? tempDir;

  /// The folder candidate paths are relative to: the repository's own root
  /// inside [tempDir] for a GitHub tarball, [tempDir] itself for a clone, and
  /// the folder for a local source.
  final String? rootDir;

  const SkillProbeResult({
    required this.source,
    this.candidates = const [],
    this.tempDir,
    this.rootDir,
  });

  bool get isEmpty => candidates.isEmpty;
}

/// Why a probe failed. [kind] is a machine-readable tag; the caller localizes.
class SkillProbeException implements Exception {
  final String kind;
  final String? detail;

  const SkillProbeException(this.kind, {this.detail});

  @override
  String toString() =>
      'SkillProbeException($kind${detail == null ? '' : ': $detail'})';
}

/// Reads a source out of what the user typed, or null when it is not an address.
///
/// The order matters: a local directory that happens to look like `owner/repo`
/// is still a local directory.
SkillSource? parseSkillSource(String raw, {HostPaths? host}) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  // A folder on this machine wins over every URL shape: a Windows path with a
  // drive letter can contain a colon, and a relative folder can look like
  // anything.
  if (_looksLikeLocalPath(text)) {
    final dir = Directory(text);
    if (dir.existsSync()) {
      return SkillSource(kind: SkillSource.kindFolder, dir: dir.absolute.path);
    }
  }

  // GitHub: owner/repo, or a github.com URL.
  final slug = RegExp(r'^[\w.-]+/[\w.-]+$').firstMatch(text);
  if (slug != null && !text.endsWith('.git')) {
    return SkillSource(kind: SkillSource.kindGithub, repo: text);
  }

  final uri = Uri.tryParse(text);
  if (uri != null && uri.hasScheme) {
    final scheme = uri.scheme.toLowerCase();
    // Transports that run a command are refused (magpie's rule): `ext::` and a
    // leading `+` are how a git address becomes arbitrary code.
    if (text.startsWith('+') || text.contains('ext::')) return null;
    if (scheme == 'file') {
      final dir = Directory(uri.toFilePath());
      if (dir.existsSync()) {
        return SkillSource(
          kind: SkillSource.kindFolder,
          dir: dir.absolute.path,
        );
      }
      return null;
    }
    if (scheme != 'http' &&
        scheme != 'https' &&
        scheme != 'ssh' &&
        scheme != 'git') {
      return null;
    }
    final host = uri.host.toLowerCase();
    if (host == 'github.com' || host == 'www.github.com') {
      // Path shapes: /o/r, /o/r/tree/<ref>, /o/r/tree/<ref>/<path>,
      // /o/r/src/<ref>/<path>. The blob/raw shapes are single files and are not
      // a skill repository.
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.length < 2) return null;
      final repo = '${segments[0]}/${segments[1]}';
      var ref = '';
      var path = '';
      if (segments.length >= 4 &&
          (segments[2] == 'tree' || segments[2] == 'src')) {
        ref = segments[3];
        if (segments.length > 4) {
          path = segments.sublist(4).join('/');
        }
      } else if (segments.length > 2) {
        // /o/r/something-else — not a repo address we understand.
        return null;
      }
      return SkillSource(
        kind: SkillSource.kindGithub,
        repo: repo,
        ref: ref,
        path: path,
      );
    }
    return SkillSource(kind: SkillSource.kindGit, repo: text);
  }

  // `git@host:path` — an ssh address with no scheme.
  if (RegExp(r'^[\w.-]+@[\w.-]+:.+$').hasMatch(text)) {
    return SkillSource(kind: SkillSource.kindGit, repo: text);
  }
  return null;
}

bool _looksLikeLocalPath(String text) {
  if (RegExp(r'^[A-Za-z]:[\\/]').hasMatch(text)) return true;
  if (text.startsWith('/') || text.startsWith('./') || text.startsWith('../')) {
    return true;
  }
  if (text.startsWith(r'\\')) return true;
  return false;
}

/// Finds every skill in [source].
///
/// A `folder` source is scanned in place and [SkillProbeResult.tempDir] is null.
/// A remote source is fetched into a temp folder the caller deletes.
Future<SkillProbeResult> probeSkillSource({
  required SkillSource source,
  required HostPaths host,
  required List<String> existingNames,
  http.Client? client,
  String? gitPath,
  void Function(double)? onProgress,
  int maxDownloadBytes = maxProbeDownloadBytes,
}) async {
  switch (source.kind) {
    case SkillSource.kindFolder:
      return _probeFolder(source, existingNames);
    case SkillSource.kindGithub:
      return _probeGithub(
        source,
        existingNames: existingNames,
        client: client,
        onProgress: onProgress,
        maxDownloadBytes: maxDownloadBytes,
      );
    case SkillSource.kindGit:
      return _probeGit(
        source,
        host: host,
        existingNames: existingNames,
        gitPath: gitPath,
      );
    default:
      throw const SkillProbeException('probeBadAddress');
  }
}

SkillProbeResult _probeFolder(SkillSource source, List<String> existingNames) {
  final dir = Directory(source.dir);
  if (!dir.existsSync()) {
    throw const SkillProbeException('probeBadAddress');
  }
  final candidates = _scanForSkills(
    root: source.dir,
    existingNames: existingNames,
  );
  return SkillProbeResult(
    source: source.display,
    candidates: candidates,
    rootDir: source.dir,
  );
}

Future<SkillProbeResult> _probeGithub(
  SkillSource source, {
  required List<String> existingNames,
  http.Client? client,
  void Function(double)? onProgress,
  required int maxDownloadBytes,
}) async {
  final ref = source.ref.isEmpty ? 'HEAD' : source.ref;
  final url = Uri.parse(
    'https://codeload.github.com/${source.repo}/tar.gz/$ref',
  );
  final httpClient = client ?? http.Client();
  final ownClient = client == null;
  final temp = Directory.systemTemp.createTempSync('tresor_skill_probe_');
  try {
    final response = await httpClient.send(http.Request('GET', url));
    if (response.statusCode == 404) {
      throw const SkillProbeException('probeBadAddress');
    }
    // GitHub hides a private repo behind 404, and answers 401/403 when the
    // request itself is refused. TresorOne has no token, so both mean the same
    // thing to the user.
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SkillProbeException('privateRepo');
    }
    if (response.statusCode != 200) {
      throw SkillProbeException(
        'probeBadAddress',
        detail: 'GitHub answered ${response.statusCode}',
      );
    }
    final total = response.contentLength ?? 0;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (builder.length + chunk.length > maxDownloadBytes) {
        throw const SkillProbeException('tooLarge');
      }
      builder.add(chunk);
      if (total > 0 && onProgress != null) {
        onProgress(builder.length / total);
      }
    }
    final bytes = builder.takeBytes();
    _extractTarGz(bytes, temp.path);
    final root = _tarballRoot(temp.path);
    final candidates = _scanForSkills(
      root: root,
      existingNames: existingNames,
      prefixFilter: source.path,
    );
    return SkillProbeResult(
      source: source.display,
      candidates: candidates,
      tempDir: temp.path,
      rootDir: root,
    );
  } on SkillProbeException {
    _deleteQuietly(temp);
    rethrow;
  } on Exception catch (e) {
    _deleteQuietly(temp);
    throw SkillProbeException('probeBadAddress', detail: '$e');
  } finally {
    if (ownClient) httpClient.close();
  }
}

/// Unpacks a `.tar.gz` into [dest].
///
/// The tar entries carry the tarball's own root prefix (`<repo>-<ref>/…`), which
/// [_tarballRoot] finds afterwards so callers do not have to know it.
void _extractTarGz(Uint8List bytes, String dest) {
  final tarBytes = GZipDecoder().decodeBytes(bytes);
  final archive = TarDecoder().decodeBytes(tarBytes);
  for (final entry in archive) {
    if (!entry.isFile) continue;
    final name = entry.name.replaceAll('\\', '/');
    // Refuse an entry that tries to escape the destination: a tarball is an
    // untrusted input even from GitHub.
    if (name.contains('..')) continue;
    final out = File(
      '$dest${Platform.pathSeparator}'
      '${name.replaceAll('/', Platform.pathSeparator)}',
    );
    out.parent.createSync(recursive: true);
    final content = entry.content;
    if (content is List<int>) {
      out.writeAsBytesSync(content, flush: false);
    } else if (content is Uint8List) {
      out.writeAsBytesSync(content, flush: false);
    }
  }
}

/// The single top-level folder a GitHub tarball always has, or [root] itself
/// when there is not exactly one.
String _tarballRoot(String root) {
  final entries = Directory(
    root,
  ).listSync(followLinks: false).whereType<Directory>().toList();
  if (entries.length == 1) return entries.first.path;
  return root;
}

Future<SkillProbeResult> _probeGit(
  SkillSource source, {
  required HostPaths host,
  required List<String> existingNames,
  String? gitPath,
}) async {
  final git = gitPath ?? host.binPathOnPath('git');
  if (git == null || git.isEmpty) {
    throw const SkillProbeException('needsGit');
  }
  final temp = Directory.systemTemp.createTempSync('tresor_skill_git_');
  try {
    final args = <String>[
      'clone',
      '--depth',
      '1',
      '--no-tags',
      if (source.ref.isNotEmpty) ...['--branch', source.ref],
      '--',
      source.repo,
      temp.path,
    ];
    final result = await Process.run(
      git,
      args,
      // The user's own environment, so their credential helper and ssh key work.
      includeParentEnvironment: true,
    ).timeout(const Duration(minutes: 5));
    if (result.exitCode != 0) {
      _deleteQuietly(temp);
      // Never surface git's stderr as our UI text — it can be several lines of
      // host-specific advice. The kind is what the caller localizes.
      throw SkillProbeException(
        'probeBadAddress',
        detail: 'git exited ${result.exitCode}',
      );
    }
    final candidates = _scanForSkills(
      root: temp.path,
      existingNames: existingNames,
      prefixFilter: source.path,
    );
    return SkillProbeResult(
      source: source.display,
      candidates: candidates,
      tempDir: temp.path,
      rootDir: temp.path,
    );
  } on SkillProbeException {
    rethrow;
  } on TimeoutException {
    _deleteQuietly(temp);
    throw const SkillProbeException('probeBadAddress', detail: 'git timed out');
  } on ProcessException catch (e) {
    _deleteQuietly(temp);
    throw SkillProbeException('needsGit', detail: e.message);
  }
}

/// Every `SKILL.md` under [root], as candidates.
List<SkillCandidate> _scanForSkills({
  required String root,
  required List<String> existingNames,
  String prefixFilter = '',
}) {
  final out = <SkillCandidate>[];
  final lower = existingNames.map((n) => n.toLowerCase()).toSet();

  void walk(String dir, int depth, String prefix) {
    if (out.length >= maxProbeCandidates) return;
    if (depth > maxProbeDepth) return;
    List<FileSystemEntity> entities;
    try {
      entities = Directory(dir).listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final entity in entities) {
      if (out.length >= maxProbeCandidates) return;
      final base = entity.path
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty)
          .last;
      if (entity is Link) continue;
      if (entity is Directory) {
        if (_skipped.contains(base)) continue;
        walk(entity.path, depth + 1, prefix.isEmpty ? base : '$prefix/$base');
        continue;
      }
      if (entity is File && base.toLowerCase() == 'skill.md') {
        final folder = Directory(
          entity.path.substring(0, entity.path.length - '/SKILL.md'.length),
        );
        final folderBase = prefix.contains('/')
            ? prefix.split('/').last
            : prefix;
        if (prefixFilter.isNotEmpty &&
            !prefix.startsWith(prefixFilter) &&
            !prefixFilter.startsWith(prefix)) {
          continue;
        }
        out.add(_candidateFor(folder, prefix, folderBase, lower));
      }
    }
  }

  walk(root, 0, '');
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

SkillCandidate _candidateFor(
  Directory folder,
  String path,
  String folderName,
  Set<String> existingLower,
) {
  SkillMeta meta = const SkillMeta();
  final skillFile = File('${folder.path}${Platform.pathSeparator}SKILL.md');
  if (skillFile.existsSync()) {
    try {
      meta = parseSkillMeta(skillFile.readAsStringSync());
    } on FileSystemException {
      // A candidate with unreadable frontmatter still lists; the row shows the
      // description as empty rather than hiding it.
    }
  }
  final name = skillNameFor(
    folderName: folderName.isEmpty ? path : folderName,
    meta: meta,
  );
  return SkillCandidate(
    path: path,
    name: name,
    description: meta.description,
    manual: meta.manual,
    bytes: _folderBytes(folder.path),
    have: existingLower.contains(name.toLowerCase()),
  );
}

int _folderBytes(String root) {
  var total = 0;
  void walk(Directory dir) {
    List<FileSystemEntity> entities;
    try {
      entities = dir.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final entity in entities) {
      if (entity is Link) continue;
      if (entity is Directory) {
        walk(entity);
      } else if (entity is File) {
        try {
          total += entity.lengthSync();
        } on FileSystemException {
          // Skip a file we cannot stat.
        }
      }
    }
  }

  walk(Directory(root));
  return total;
}

/// Deletes a temp folder, best effort.
void _deleteQuietly(Directory dir) {
  try {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  } on FileSystemException {
    // Best effort.
  }
}

/// Deletes the temp folder a probe left behind.
void disposeProbeTemp(SkillProbeResult probe) {
  final dir = probe.tempDir;
  if (dir == null) return;
  _deleteQuietly(Directory(dir));
}

/// Copies a candidate's folder into the library.
///
/// A `folder` source is **linked** rather than copied: the user's folder stays
/// where it is, and an edit there is an edit to the library. Everything else is
/// copied, because a temp folder is about to be deleted.
Future<void> installCandidate({
  required SkillCandidate candidate,
  required String sourceRoot,
  required String libraryDir,
  required bool link,
}) async {
  final from = Directory(
    '${sourceRoot.replaceAll('/', Platform.pathSeparator)}'
    '${candidate.path.isEmpty ? '' : Platform.pathSeparator}'
    '${candidate.path.replaceAll('/', Platform.pathSeparator)}',
  );
  final to = Directory('$libraryDir${Platform.pathSeparator}${candidate.name}');
  if (to.existsSync()) {
    throw SkillProbeException('probeBadAddress', detail: '${to.path} exists');
  }
  to.createSync(recursive: true);
  if (link) {
    // An empty folder was made so the path exists; the link replaces it.
    to.deleteSync();
    try {
      await Link(to.path).create(from.path);
      return;
    } on FileSystemException {
      // Linking a folder onto a network share is the usual failure. Fall back
      // to a copy rather than losing the install.
      Directory(to.path).createSync(recursive: true);
    }
  }
  _copyTreeInto(from, to);
}

/// Copies the skill [skillId] out of the GitHub repository [repo] into
/// [libraryDir], and returns the candidate that was installed.
///
/// The catalog's one-skill install (`skills.sh` lists a skill by its repository
/// and folder): the repository is fetched and unpacked like any GitHub source,
/// then only the candidate for that folder is installed. Throws
/// [SkillProbeException] with `probeNone` when the repository has no skill at
/// [skillId].
Future<SkillCandidate> installGithubSkill({
  required String repo,
  required String skillId,
  required HostPaths host,
  required String libraryDir,
  required List<String> existingNames,
  http.Client? client,
  String? gitPath,
  int maxDownloadBytes = maxProbeDownloadBytes,
}) async {
  final probe = await _probeGithub(
    SkillSource(kind: SkillSource.kindGithub, repo: repo),
    existingNames: existingNames,
    client: client,
    maxDownloadBytes: maxDownloadBytes,
  );
  final temp = probe.tempDir;
  try {
    SkillCandidate? picked;
    for (final c in probe.candidates) {
      final last = c.path.split('/').last;
      if (c.name == skillId || last == skillId || c.path == skillId) {
        picked = c;
        break;
      }
    }
    if (picked == null) {
      throw SkillProbeException(
        'probeNone',
        detail: '$repo has no skill $skillId',
      );
    }
    await installCandidate(
      candidate: picked,
      sourceRoot: probe.rootDir ?? temp ?? '',
      libraryDir: libraryDir,
      link: false,
    );
    return picked;
  } finally {
    if (temp != null) _deleteQuietly(Directory(temp));
  }
}

void _copyTreeInto(Directory from, Directory to) {
  for (final entity in from.listSync(followLinks: false)) {
    if (entity is Link) continue;
    final name = entity.path
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .last;
    final dest = '${to.path}${Platform.pathSeparator}$name';
    if (entity is Directory) {
      final nested = Directory(dest);
      nested.createSync(recursive: true);
      _copyTreeInto(entity, nested);
    } else if (entity is File) {
      entity.copySync(dest);
    }
  }
}

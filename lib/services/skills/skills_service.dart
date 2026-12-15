/// The skill library: scanning it, creating a skill in it, editing one, and
/// handing a skill to the agents that should have it.
///
/// Stateless by design, like [ClientProfilesService]: the index is passed in and
/// handed back through a callback, so the Riverpod layer owns persistence and
/// this file owns only the filesystem.
library;

import 'dart:io';

import '../../models/client_profile.dart' show HostPaths;
import '../../models/skill.dart';
import '../config_edit/atomic_file.dart';
import 'skill_linker.dart';
import 'skill_markdown.dart';
import 'skill_targets.dart';

/// The names the library root cannot hold because they are ours.
const _reserved = {'library.json', 'backups', '.tresor-skills'};

/// The largest a single `SKILL.md` we will read into memory.
const int maxSkillFileReadBytes = 1024 * 1024;

/// The most files we will list for one skill.
const int maxSkillFilesListed = 200;

/// The largest a skill folder may be before we refuse to carry it.
const int maxSkillFolderBytes = 200 * 1024 * 1024;

/// The directories we never walk into.
const _skippedFolders = {'.git', 'node_modules', '__pycache__'};

/// The most backups we keep.
const int maxSkillBackups = 20;

/// One thing a sync would do.
enum SyncActionKind { createLink, createCopy, remove, keep }

class SyncAction {
  final SyncActionKind kind;
  final String skillName;

  /// '' when the action is about the library folder itself.
  final String targetId;

  final String path;

  /// The library folder the skill lives in.
  final String libraryDir;

  /// True when [path] does not exist yet.
  final bool creates;

  const SyncAction({
    required this.kind,
    required this.skillName,
    required this.targetId,
    required this.path,
    required this.libraryDir,
    this.creates = false,
  });
}

/// A sync's plan: what would be done, plus anything worth warning about.
class SyncPlan {
  final List<SyncAction> actions;
  final List<SkillProblem> problems;

  const SyncPlan({this.actions = const [], this.problems = const []});

  List<SyncAction> get writes => [
    for (final a in actions)
      if (a.kind != SyncActionKind.keep) a,
  ];

  bool get hasChanges => writes.isNotEmpty;
}

/// The result of an applied sync.
class SyncResult {
  final List<SkillProblem> problems;

  /// Target ids whose entry ends up a copy rather than a link.
  final List<String> copied;

  const SyncResult({this.problems = const [], this.copied = const []});
}

/// One file inside a skill, as the reader hands it over.
class SkillFileText {
  final String name;
  final String text;

  /// True when the file is over [maxSkillFileReadBytes] and [text] is empty.
  final bool tooLarge;

  const SkillFileText({
    required this.name,
    required this.text,
    this.tooLarge = false,
  });
}

/// The library on disk, plus the agents that can receive skills.
class SkillsService {
  final HostPaths host;

  /// The library root: one folder per skill.
  final String libraryDir;

  final List<SkillTarget> targets;

  const SkillsService({
    required this.host,
    required this.libraryDir,
    required this.targets,
  });

  String _skillDir(String name) => '$libraryDir${Platform.pathSeparator}$name';

  String _skillFilePath(String name) =>
      '${_skillDir(name)}${Platform.pathSeparator}SKILL.md';

  // ==========================================================================
  // Scanning
  // ==========================================================================

  /// Every skill in the library, joined with the index and with the agents'
  /// current entries detected.
  ///
  /// A missing library root yields an empty list and **creates nothing** — the
  /// first run must not leave a folder behind.
  Future<List<Skill>> scan(SkillsSnapshot index) async {
    final root = Directory(libraryDir);
    if (!root.existsSync()) {
      // Still resolve targets so the page can show which agents exist, and still
      // report index records whose folders are gone.
      return [
        for (final record in index.skills) await _missingSkill(record, index),
      ];
    }

    final folders = <String, Directory>{};
    for (final entity in root.listSync(followLinks: false)) {
      // A skill kept in the shared `~/.agents/skills` is a link in the library,
      // not a folder of its own (see [adoptFoundSkill]). `listSync` hands links
      // back as `Link`, so they have to be accepted here or the entry reads as
      // a missing folder.
      final isLinked = entity is Link;
      if (entity is! Directory && !isLinked) continue;
      final name = _basename(entity.path);
      if (name.startsWith('.')) continue;
      if (_reserved.contains(name.toLowerCase())) continue;
      // A link to nothing is a broken entry: keep it out, so a record for it
      // reads as gone rather than as a skill with no SKILL.md.
      if (isLinked && !Directory(entity.path).existsSync()) {
        folders.remove(name.toLowerCase());
        continue;
      }
      folders[name.toLowerCase()] = Directory(entity.path);
    }

    final out = <Skill>[];
    final seen = <String>{};

    // Everything the index knows about, in index order, keeping a record whose
    // folder is gone so the user can see and clear it.
    for (final record in index.skills) {
      final key = record.name.toLowerCase();
      seen.add(key);
      final folder = folders[key];
      if (folder == null) {
        out.add(await _missingSkill(record, index));
        continue;
      }
      out.add(await _compose(folder, record, index));
    }

    // Folders dropped into the library by hand: listed with no record and no
    // agents, never auto-distributed — we do not write links the user never
    // asked for.
    for (final entry in folders.entries) {
      if (seen.contains(entry.key)) continue;
      out.add(await _compose(entry.value, null, index));
    }

    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// An index record whose folder is gone.
  Future<Skill> _missingSkill(SkillRecord record, SkillsSnapshot index) async {
    return Skill(
      name: record.name,
      dir: _skillDir(record.name),
      source: record.source,
      agents: record.agents,
      dirExists: false,
      problems: const [SkillProblem(kind: SkillProblemKind.noSkillFile)],
      placements: await _placementsFor(
        name: record.name,
        agents: record.agents,
        libraryDir: _skillDir(record.name),
        hash: record.hash,
      ),
    );
  }

  Future<Skill> _compose(
    Directory folder,
    SkillRecord? record,
    SkillsSnapshot index,
  ) async {
    final name = _basename(folder.path);
    final problems = <SkillProblem>[];
    final skillFile = File('${folder.path}${Platform.pathSeparator}SKILL.md');

    SkillMeta meta = const SkillMeta();
    if (skillFile.existsSync()) {
      try {
        final doc = await readConfigDocument(skillFile.path);
        // Frontmatter always sits at the head of the file; the reader's display
        // cap does not apply to parsing the block.
        final text = doc.text.length > maxSkillFileReadBytes * 4
            ? doc.text.substring(0, maxSkillFileReadBytes * 4)
            : doc.text;
        meta = parseSkillMeta(text);
        if (meta.error != null) {
          problems.add(
            SkillProblem(
              kind: SkillProblemKind.frontmatterBad,
              detail: meta.error,
            ),
          );
        }
      } on FileSystemException catch (e) {
        problems.add(
          SkillProblem(kind: SkillProblemKind.dirUnwritable, detail: e.message),
        );
      }
    } else {
      problems.add(const SkillProblem(kind: SkillProblemKind.noSkillFile));
    }

    final declared = skillNameFor(folderName: name, meta: meta);
    final calledName = declared.toLowerCase() == name.toLowerCase()
        ? null
        : declared;
    if (calledName != null) {
      problems.add(
        SkillProblem(kind: SkillProblemKind.nameMismatch, detail: calledName),
      );
    }

    final listed = _listFiles(folder.path);
    if (listed.truncated) {
      problems.add(const SkillProblem(kind: SkillProblemKind.tooLarge));
    }

    final hash = hashDir(folder.path);
    final agents = record?.agents ?? const <String>[];
    final placements = await _placementsFor(
      name: name,
      agents: agents,
      libraryDir: folder.path,
      hash: hash,
    );
    for (final placement in placements) {
      if (placement.kind == PlacementKind.foreign) {
        problems.add(
          SkillProblem(
            kind: SkillProblemKind.foreignInWay,
            targetId: placement.targetId,
            detail: placement.path,
          ),
        );
      }
    }

    return Skill(
      name: name,
      dir: folder.path,
      description: meta.description,
      manual: meta.manual,
      hash: hash,
      source: record?.source,
      agents: agents,
      frontmatterError: meta.error,
      calledName: calledName,
      files: listed.files,
      filesTruncated: listed.truncated,
      totalBytes: listed.totalBytes,
      placements: placements,
      problems: problems,
    );
  }

  Future<List<SkillPlacement>> _placementsFor({
    required String name,
    required List<String> agents,
    required String libraryDir,
    required String hash,
  }) async {
    final out = <SkillPlacement>[];
    for (final target in targets) {
      final root = resolveSkillsRoot(target, host);
      if (root == null) continue;
      final path = '$root${Platform.pathSeparator}$name';
      // Only agents the index records for this skill are inspected; an agent
      // that has never been given the skill has no entry worth reporting.
      if (!agents.contains(target.id)) {
        out.add(
          SkillPlacement(
            targetId: target.id,
            path: path,
            kind: PlacementKind.absent,
          ),
        );
        continue;
      }
      out.add(
        await detectPlacement(
          targetId: target.id,
          path: path,
          libraryDir: libraryDir,
          skillName: name,
          libraryHash: hash,
        ),
      );
    }
    return out;
  }

  _FileListResult _listFiles(String root) {
    final out = <SkillFile>[];
    var total = 0;
    var truncated = false;

    void walk(Directory dir, String prefix) {
      List<FileSystemEntity> entities;
      try {
        entities = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }
      for (final entity in entities) {
        if (out.length >= maxSkillFilesListed) {
          truncated = true;
          return;
        }
        final base = _basename(entity.path);
        if (base == skillMarkerFile) continue;
        final rel = prefix.isEmpty ? base : '$prefix/$base';
        if (entity is Link) continue;
        if (entity is Directory) {
          if (_skippedFolders.contains(base)) continue;
          walk(entity, rel);
          continue;
        }
        if (entity is! File) continue;
        int size;
        try {
          size = entity.lengthSync();
        } on FileSystemException {
          continue;
        }
        total += size;
        out.add(SkillFile(name: rel, sizeBytes: size));
        if (total > maxSkillFolderBytes) truncated = true;
      }
    }

    walk(Directory(root), '');
    out.sort((a, b) => a.name.compareTo(b.name));
    return _FileListResult(out, total, truncated);
  }

  // ==========================================================================
  // Reading and editing a skill's files
  // ==========================================================================

  /// Reads one file of a skill, capped at [maxSkillFileReadBytes].
  Future<SkillFileText> readFile(String skillName, String relativeName) async {
    final path =
        '${_skillDir(skillName)}${Platform.pathSeparator}'
        '${relativeName.replaceAll('/', Platform.pathSeparator)}';
    final file = File(path);
    if (!file.existsSync()) {
      return SkillFileText(name: relativeName, text: '');
    }
    final length = file.lengthSync();
    if (length > maxSkillFileReadBytes) {
      return SkillFileText(name: relativeName, text: '', tooLarge: true);
    }
    return SkillFileText(name: relativeName, text: file.readAsStringSync());
  }

  /// The text a `SKILL.md` edit would write, for the confirmation dialog.
  Future<ConfigDocument> documentFor(String skillName) =>
      readConfigDocument(_skillFilePath(skillName));

  /// Writes one file of a skill, atomically, preserving its BOM and line
  /// endings.
  Future<void> writeFile(
    String skillName,
    String relativeName,
    String text,
  ) async {
    final path =
        '${_skillDir(skillName)}${Platform.pathSeparator}'
        '${relativeName.replaceAll('/', Platform.pathSeparator)}';
    final doc = await readConfigDocument(path);
    await writeConfigDocumentAtomic(doc, text);
  }

  // ==========================================================================
  // Create / delete
  // ==========================================================================

  /// Why [name] cannot be created, or null. Kinds are the ones
  /// [checkSkillName] returns plus `taken`.
  String? checkNewName(String name, SkillsSnapshot index) {
    final bad = checkSkillName(name);
    if (bad != null) return bad;
    if (index.recordFor(name) != null) return 'taken';
    // A folder already in the library, indexed or not.
    final dir = Directory(_skillDir(name.trim()));
    if (dir.existsSync()) return 'taken';
    return null;
  }

  /// Creates a skill in the library.
  ///
  /// Returns the updated index; the caller persists it and re-scans. Throws a
  /// [SkillCreateException] with the reason as a kind, never a sentence.
  Future<SkillsSnapshot> create({
    required SkillsSnapshot index,
    required String name,
    required String description,
    List<String> agents = const [],
  }) async {
    final trimmed = name.trim();
    final bad = checkNewName(trimmed, index);
    if (bad != null) {
      throw SkillCreateException(bad);
    }
    final collapsed = description.split(RegExp(r'\s+')).join(' ').trim();
    if (collapsed.isEmpty) {
      throw const SkillCreateException('descEmpty');
    }
    if (collapsed.runes.length > maxSkillDescriptionLength) {
      throw const SkillCreateException('descTooLong');
    }

    final dir = Directory(_skillDir(trimmed));
    try {
      dir.createSync(recursive: true);
      final body = emitSkillMarkdown(name: trimmed, description: collapsed);
      File(
        '${dir.path}${Platform.pathSeparator}SKILL.md',
      ).writeAsStringSync(body);
    } on FileSystemException catch (e) {
      try {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Best effort.
      }
      throw SkillCreateException('unwritable', detail: e.message);
    }

    final sortedAgents = [...agents]..sort();
    return index.withRecord(
      SkillRecord(
        name: trimmed,
        agents: sortedAgents,
        hash: hashDir(dir.path),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Deletes a skill: lifts every entry we wrote for it, backs the folder up
  /// when asked, then removes the folder and the index record.
  Future<SkillsSnapshot> delete({
    required SkillsSnapshot index,
    required String name,
    required List<SkillPlacement> placements,
    bool keepBackup = true,
  }) async {
    for (final placement in placements) {
      // Ours only. A foreign entry is the user's and is left in place.
      liftPlacement(placement);
    }
    final dir = Directory(_skillDir(name));
    if (keepBackup && dir.existsSync()) {
      _backup(name);
    }
    if (dir.existsSync()) {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Leave the folder; the record goes anyway so the row does not become
        // un-deletable.
      }
    }
    return index.without(name);
  }

  /// Copies the skill's folder into `backups/<timestamp>/<name>`.
  ///
  /// Best effort: a failed backup must not block a delete the user confirmed.
  void _backup(String name) {
    try {
      final stamp = _timestamp(DateTime.now());
      final dest = Directory(
        '$libraryDir${Platform.pathSeparator}backups'
        '${Platform.pathSeparator}$stamp${Platform.pathSeparator}$name',
      );
      dest.createSync(recursive: true);
      final from = Directory(_skillDir(name));
      for (final entity in from.listSync(followLinks: false)) {
        if (entity is Link) continue;
        if (entity is File) {
          entity.copySync(
            '${dest.path}${Platform.pathSeparator}${_basename(entity.path)}',
          );
        } else if (entity is Directory) {
          _copyInto(entity, dest);
        }
      }
      _pruneBackups();
    } on FileSystemException {
      // Best effort.
    }
  }

  void _copyInto(Directory from, Directory to) {
    final nested = Directory(
      '${to.path}${Platform.pathSeparator}${_basename(from.path)}',
    );
    nested.createSync(recursive: true);
    for (final entity in from.listSync(followLinks: false)) {
      if (entity is Link) continue;
      if (entity is File) {
        entity.copySync(
          '${nested.path}${Platform.pathSeparator}${_basename(entity.path)}',
        );
      } else if (entity is Directory) {
        _copyInto(entity, nested);
      }
    }
  }

  void _pruneBackups() {
    final dir = Directory('$libraryDir${Platform.pathSeparator}backups');
    if (!dir.existsSync()) return;
    final stamps =
        dir
            .listSync(followLinks: false)
            .whereType<Directory>()
            .map((d) => _basename(d.path))
            .toList()
          ..sort();
    while (stamps.length > maxSkillBackups) {
      final oldest = stamps.removeAt(0);
      try {
        Directory(
          '${dir.path}${Platform.pathSeparator}$oldest',
        ).deleteSync(recursive: true);
      } on FileSystemException {
        break;
      }
    }
  }

  // ==========================================================================
  // Skills the agents already have
  // ==========================================================================

  /// Skills sitting in the agents' own folders (or in the shared
  /// `~/.agents/skills`) that the library does not manage.
  ///
  /// The mirror of magpie's `foundSkills`: the first time the user opens the
  /// page, everything they installed before ever running TresorOne is here,
  /// ready to be brought in.
  ///
  /// Entries that resolve to the same folder are one candidate, with every
  /// agent holding it listed in [FoundSkill.agents]; a second folder with the
  /// same files is that agent's entry in [FoundSkill.copies]; a differently
  /// built skill by the same name is in [FoundSkill.others]. A folder inside
  /// the library is never reported — [scan] already lists those.
  List<FoundSkill> findInstalledSkills(SkillsSnapshot index) {
    final known = {
      for (final record in index.skills) record.name.toLowerCase(),
    };
    // Folders the library already has, so nothing under it is re-reported. A
    // linked entry counts as the library's too: it is how a shared skill is
    // kept, and re-offering it would be offering what is already brought in.
    final libraryReal = _realOf(libraryDir);
    final libraryNames = <String>{
      if (Directory(libraryDir).existsSync())
        for (final e in Directory(libraryDir).listSync(followLinks: false))
          if (e is Directory || e is Link) _basename(e.path).toLowerCase(),
    };

    // One row per real folder path, in a stable hash order.
    final byReal = <String, FoundSkill>{};
    // name -> the real paths seen under that name, for the Others list.
    final byName = <String, List<String>>{};

    for (final target in targets) {
      final root = resolveSkillsRoot(target, host);
      if (root == null) continue;
      final entries = _listSkillFolders(root);
      for (final entry in entries) {
        final name = fitSkillName(_basename(entry.path));
        if (name.isEmpty || _reserved.contains(name.toLowerCase())) continue;
        if (known.contains(name.toLowerCase())) continue;
        // A folder inside the library is scan()'s business, not this list's.
        // The link's own path is where the agent looks, so it is kept for
        // display; its real target is what makes two agents' entries the same
        // skill. A link to nothing is not a skill anyone has.
        if (entry is Link && !Directory(entry.path).existsSync()) continue;
        final real = _realOf(entry.path);
        if (libraryReal.isNotEmpty && _within(real, libraryReal)) continue;
        if (libraryNames.contains(name.toLowerCase())) continue;

        final meta = _readMeta(entry.path);
        // A folder we cannot read a skill from is not a skill an agent has.
        if (!meta.hasSkillFile) continue;

        final key = real.toLowerCase();
        final existing = byReal[key];
        if (existing == null) {
          byReal[key] = FoundSkill(
            name: name,
            calledName: meta.calledName,
            description: meta.description,
            frontmatterError: meta.error,
            manual: meta.manual,
            real: real,
            at: entry.path,
            agents: [if (!target.isShared) target.id],
            shared: target.isShared ? entry.path : '',
          );
          byName.putIfAbsent(name.toLowerCase(), () => []).add(key);
        } else {
          byReal[key] = _withHolder(existing, target);
        }
      }
    }

    // Agents holding a *different* folder by the same name.
    final out = <FoundSkill>[];
    for (final skill in byReal.values) {
      final siblings = byName[skill.name.toLowerCase()] ?? const <String>[];
      if (siblings.length <= 1) {
        out.add(skill);
        continue;
      }
      // A same-files folder under another real path is that agent's copy of
      // this very skill, not a rival: adopting replaces it with ours. Anything
      // else under the name is a skill of its own and is left alone.
      final mine = hashDir(skill.real);
      final copies = <String>[];
      final rivals = <String>[];
      for (final otherKey in siblings) {
        if (otherKey == skill.real.toLowerCase()) continue;
        final other = byReal[otherKey];
        if (other == null) continue;
        if (mine.isNotEmpty && mine == hashDir(other.real)) {
          copies.addAll([...other.agents, ...other.copies]);
        } else {
          rivals.addAll([...other.agents, ...other.copies]);
        }
      }
      out.add(
        FoundSkill(
          name: skill.name,
          calledName: skill.calledName,
          description: skill.description,
          frontmatterError: skill.frontmatterError,
          manual: skill.manual,
          real: skill.real,
          at: skill.at,
          agents: skill.agents,
          copies: copies.toSet().toList()..sort(),
          others: rivals.toSet().toList()..sort(),
          shared: skill.shared,
        ),
      );
    }

    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// Brings a found skill into the library.
  ///
  /// A skill kept in the shared `~/.agents/skills` stays where it is and the
  /// library links to it — that folder is the user's and several agents read it
  /// on their own, so moving it would break them. Any other is moved into the
  /// library (renamed when it can, copied and verified when it cannot), and the
  /// agents that already had it are ticked so they go on having it.
  ///
  /// Returns the updated index. Throws a [SkillCreateException] when the move
  /// cannot be made, so the caller can show why and leave the skill alone.
  Future<SkillsSnapshot> adoptFoundSkill({
    required SkillsSnapshot index,
    required FoundSkill found,
    List<String>? targetIds,
  }) async {
    final name = found.name;
    final bad = checkNewName(name, index);
    if (bad != null) throw SkillCreateException(bad);
    if (!Directory(found.real).existsSync()) {
      throw const SkillCreateException('unwritable', detail: 'gone');
    }

    final dest = Directory(_skillDir(name));
    Directory(libraryDir).createSync(recursive: true);

    if (found.isShared) {
      // Stays where it is: the library links to it, live. The same ladder the
      // agent links use, so a Windows user without Developer Mode still gets a
      // junction rather than nothing.
      final error = await linkFolderAt(path: dest.path, target: found.shared);
      if (error != null) {
        throw SkillCreateException('unwritable', detail: error);
      }
    } else {
      try {
        _moveInto(found.real, dest.path);
      } on FileSystemException catch (e) {
        throw SkillCreateException('unwritable', detail: e.message);
      }
    }

    final holders = <String>[
      for (final id in (targetIds ?? found.holders))
        if (!found.others.contains(id)) id,
    ]..sort();

    // Give it to the agents that already had it, so nothing is taken away by
    // adopting it. Their own links to the old path are replaced by ours; a copy
    // is set aside and the library's put in its place. Every holder's entry is
    // cleared first, because after a move it is either a dangling link (which
    // would read as foreign) or the emptied slot of the folder itself.
    final service = this;
    for (final id in holders) {
      final target = targets.where((t) => t.id == id).firstOrNull;
      if (target == null || target.isShared) continue;
      final root = resolveSkillsRoot(target, host);
      if (root == null) continue;
      _setAside('$root${Platform.pathSeparator}$name');
    }

    final placed = Skill(
      name: name,
      dir: dest.path,
      description: found.description,
      manual: found.manual,
      source: found.isShared
          ? SkillSource(kind: SkillSource.kindFound, dir: found.shared)
          : SkillSource(kind: SkillSource.kindFound, dir: found.real),
      agents: holders,
      hash: hashDir(dest.path),
    );
    final result = await service.applySync(
      skill: placed,
      wantedTargetIds: holders,
    );
    return index.withRecord(
      service.recordAfterSync(
        skill: placed,
        wantedTargetIds: holders,
        problems: result.problems,
      ),
    );
  }

  /// Moves an entry the agent owns out of the way, keeping it in the backups.
  ///
  /// Used for the copies some tools make into each agent's folder: they hold
  /// the very same files as what is being adopted, so replacing one with the
  /// library's link loses nothing — but it is still kept aside first, never
  /// deleted. A link (ours, or left dangling by the move) is simply removed.
  void _setAside(String path) {
    final entity = FileSystemEntity.isLinkSync(path)
        ? Link(path)
        : (Directory(path).existsSync()
              ? Directory(path)
              : (File(path).existsSync() ? File(path) : null));
    if (entity == null) return;
    if (entity is Link) {
      try {
        entity.deleteSync();
      } on FileSystemException {
        // Nothing to take away is the state we wanted.
      }
      return;
    }
    try {
      final stamp = _timestamp(DateTime.now());
      final dest = Directory(
        '$libraryDir${Platform.pathSeparator}backups'
        '${Platform.pathSeparator}$stamp${Platform.pathSeparator}'
        '${_basename(path)}',
      );
      dest.createSync(recursive: true);
      if (entity is Directory) {
        _copyInto(entity, dest);
        entity.deleteSync(recursive: true);
      } else if (entity is File) {
        entity.copySync(
          '${dest.path}${Platform.pathSeparator}'
          '${_basename(path)}',
        );
        entity.deleteSync();
      }
      _pruneBackups();
    } on FileSystemException {
      // Best effort: a failed backup must not block the adoption.
    }
  }

  /// Every direct child of [root] that could be a skill folder.
  ///
  /// A child is a candidate when it is a directory, or a link to one: some
  /// tools link a skill in rather than copying it.
  List<FileSystemEntity> _listSkillFolders(String root) {
    final dir = Directory(root);
    if (!dir.existsSync()) return const [];
    final out = <FileSystemEntity>[];
    for (final entity in dir.listSync(followLinks: false)) {
      final base = _basename(entity.path);
      if (base.startsWith('.')) continue;
      if (_skippedFolders.contains(base)) continue;
      if (entity is Link || entity is Directory) out.add(entity);
    }
    return out;
  }

  /// Adds [target] as a holder of [existing], or as the shared entry.
  FoundSkill _withHolder(FoundSkill existing, SkillTarget target) {
    if (target.isShared) {
      return FoundSkill(
        name: existing.name,
        calledName: existing.calledName,
        description: existing.description,
        frontmatterError: existing.frontmatterError,
        manual: existing.manual,
        real: existing.real,
        at: existing.at,
        agents: existing.agents,
        copies: existing.copies,
        others: existing.others,
        shared: existing.shared,
      );
    }
    if (existing.agents.contains(target.id)) return existing;
    final agents = [...existing.agents, target.id]..sort();
    return FoundSkill(
      name: existing.name,
      calledName: existing.calledName,
      description: existing.description,
      frontmatterError: existing.frontmatterError,
      manual: existing.manual,
      real: existing.real,
      at: existing.at,
      agents: agents,
      copies: existing.copies,
      others: existing.others,
      shared: existing.shared,
    );
  }

  /// The front matter of a folder, plus whether it holds a `SKILL.md` at all.
  _FoundMeta _readMeta(String dir) {
    final file = File('$dir${Platform.pathSeparator}SKILL.md');
    if (!file.existsSync()) return const _FoundMeta();
    String text;
    try {
      text = file.readAsStringSync();
    } on FileSystemException {
      return const _FoundMeta(hasSkillFile: true);
    }
    final meta = parseSkillMeta(text);
    final folder = fitSkillName(_basename(dir));
    final called = meta.name;
    return _FoundMeta(
      hasSkillFile: true,
      description: meta.description,
      error: meta.error,
      manual: meta.manual,
      calledName: called.isNotEmpty && called != folder ? called : null,
    );
  }

  /// Moves a folder into the library, falling back to a verified copy.
  ///
  /// A rename is atomic and keeps the folder where it was on failure. A copy is
  /// made only when the rename cannot cross (another drive, a mount), and only
  /// once every file read back the same — the original stays put otherwise.
  void _moveInto(String from, String to) {
    final src = Directory(from);
    try {
      src.renameSync(to);
      return;
    } on FileSystemException {
      // Fall through to the copy.
    }
    _copyTree(src, Directory(to));
    // A copy that does not read back the same is no copy: the original stays.
    final a = hashDir(from);
    final b = hashDir(to);
    if (a.isEmpty || a != b) {
      try {
        Directory(to).deleteSync(recursive: true);
      } on FileSystemException {
        // Best effort.
      }
      throw const FileSystemException('the copy did not read back the same');
    }
    // Take the original away only now.
    for (final entity in src.listSync(followLinks: false)) {
      entity.deleteSync(recursive: entity is Directory);
    }
    src.deleteSync();
  }

  void _copyTree(Directory from, Directory to) {
    to.createSync(recursive: true);
    for (final entity in from.listSync(followLinks: false)) {
      final base = _basename(entity.path);
      final dest = '${to.path}${Platform.pathSeparator}$base';
      if (entity is Directory) {
        _copyTree(entity, Directory(dest));
      } else if (entity is File) {
        entity.copySync(dest);
      }
    }
  }

  String _realOf(String path) {
    try {
      if (!Directory(path).existsSync()) return path;
      return Directory(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return path;
    }
  }

  bool _within(String path, String root) {
    if (root.isEmpty) return false;
    final a = path.replaceAll('\\', '/').toLowerCase();
    final b = root.replaceAll('\\', '/').toLowerCase();
    return a == b || a.startsWith('$b/');
  }

  // ==========================================================================
  // Distribution
  // ==========================================================================

  /// What giving [skill] to [wantedTargetIds] would do, without doing it.
  SyncPlan planSync({
    required Skill skill,
    required List<String> wantedTargetIds,
  }) {
    final actions = <SyncAction>[];
    final problems = <SkillProblem>[];
    final wanted = wantedTargetIds.toSet();

    for (final target in targets) {
      final root = resolveSkillsRoot(target, host);
      if (root == null) {
        if (wanted.contains(target.id)) {
          problems.add(
            SkillProblem(
              kind: SkillProblemKind.dirUnwritable,
              targetId: target.id,
              detail: target.displayName,
            ),
          );
        }
        continue;
      }
      final path = '$root${Platform.pathSeparator}${skill.name}';
      final placement =
          skill.placementFor(target.id) ??
          SkillPlacement(
            targetId: target.id,
            path: path,
            kind: PlacementKind.absent,
          );
      final isWanted = wanted.contains(target.id);
      final isOurs = placement.isOurs;

      if (isWanted && placement.kind == PlacementKind.foreign) {
        problems.add(
          SkillProblem(
            kind: SkillProblemKind.foreignInWay,
            targetId: target.id,
            detail: path,
          ),
        );
        actions.add(
          SyncAction(
            kind: SyncActionKind.keep,
            skillName: skill.name,
            targetId: target.id,
            path: path,
            libraryDir: skill.dir,
          ),
        );
        continue;
      }
      if (isWanted) {
        // Already in place as a link is a no-op; a stale copy is rewritten.
        if (placement.kind == PlacementKind.oursLink) {
          actions.add(
            SyncAction(
              kind: SyncActionKind.keep,
              skillName: skill.name,
              targetId: target.id,
              path: path,
              libraryDir: skill.dir,
            ),
          );
          continue;
        }
        if (placement.kind == PlacementKind.oursCopy && !placement.stale) {
          actions.add(
            SyncAction(
              kind: SyncActionKind.keep,
              skillName: skill.name,
              targetId: target.id,
              path: path,
              libraryDir: skill.dir,
            ),
          );
          continue;
        }
        actions.add(
          SyncAction(
            kind: target.preferCopy
                ? SyncActionKind.createCopy
                : SyncActionKind.createLink,
            skillName: skill.name,
            targetId: target.id,
            path: path,
            libraryDir: skill.dir,
            creates: placement.kind == PlacementKind.absent,
          ),
        );
        continue;
      }
      if (isOurs) {
        actions.add(
          SyncAction(
            kind: SyncActionKind.remove,
            skillName: skill.name,
            targetId: target.id,
            path: path,
            libraryDir: skill.dir,
          ),
        );
      }
    }
    return SyncPlan(actions: actions, problems: problems);
  }

  /// Performs the plan, wiring each skill into the agents that want it and
  /// taking our entries away from the ones that no longer do.
  Future<SyncResult> applySync({
    required Skill skill,
    required List<String> wantedTargetIds,
  }) async {
    final plan = planSync(skill: skill, wantedTargetIds: wantedTargetIds);
    final problems = <SkillProblem>[...plan.problems];
    final copied = <String>[];

    for (final action in plan.actions) {
      switch (action.kind) {
        case SyncActionKind.keep:
          break;
        case SyncActionKind.remove:
          final placement = skill.placementFor(action.targetId);
          if (placement != null) liftPlacement(placement);
        case SyncActionKind.createLink:
        case SyncActionKind.createCopy:
          final target = targets.firstWhere((t) => t.id == action.targetId);
          final result = await ensureSkillAt(
            path: action.path,
            libraryDir: action.libraryDir,
            hash: skill.hash,
            forceCopy: action.kind == SyncActionKind.createCopy,
          );
          switch (result.outcome) {
            case LinkOutcome.linked:
              break;
            case LinkOutcome.copied:
              copied.add(action.targetId);
              if (!target.preferCopy) {
                problems.add(
                  SkillProblem(
                    kind: SkillProblemKind.copyFallback,
                    targetId: action.targetId,
                    detail: action.path,
                  ),
                );
              }
            case LinkOutcome.foreign:
              problems.add(
                SkillProblem(
                  kind: SkillProblemKind.foreignInWay,
                  targetId: action.targetId,
                  detail: action.path,
                ),
              );
            case LinkOutcome.failed:
              problems.add(
                SkillProblem(
                  kind: SkillProblemKind.dirUnwritable,
                  targetId: action.targetId,
                  detail: result.detail ?? action.path,
                ),
              );
          }
      }
    }
    return SyncResult(problems: problems, copied: copied);
  }

  /// The index record after a sync: the agents that ended up with the skill and
  /// the folder hash we wrote against.
  SkillRecord recordAfterSync({
    required Skill skill,
    required List<String> wantedTargetIds,
    required List<SkillProblem> problems,
  }) {
    final failed = <String>{
      for (final p in problems)
        if ((p.kind == SkillProblemKind.dirUnwritable ||
                p.kind == SkillProblemKind.foreignInWay) &&
            p.targetId != null)
          p.targetId!,
    };
    final agents = [
      for (final id in wantedTargetIds)
        if (!failed.contains(id)) id,
    ]..sort();
    return SkillRecord(
      name: skill.name,
      source: skill.source,
      agents: agents,
      hash: skill.hash,
      updatedAt: DateTime.now().toUtc(),
    );
  }
}

/// What a folder in an agent's skills directory turned out to hold.
class _FoundMeta {
  final bool hasSkillFile;
  final String description;
  final String? error;
  final bool manual;

  /// The frontmatter `name` when it differs from the folder's.
  final String? calledName;

  const _FoundMeta({
    this.hasSkillFile = false,
    this.description = '',
    this.error,
    this.manual = false,
    this.calledName,
  });
}

class _FileListResult {
  final List<SkillFile> files;
  final int totalBytes;
  final bool truncated;

  const _FileListResult(this.files, this.totalBytes, this.truncated);
}

/// A skill could not be created. [kind] is one of `checkSkillName`'s kinds,
/// `taken`, `descEmpty`, `descTooLong` or `unwritable`.
class SkillCreateException implements Exception {
  final String kind;
  final String? detail;

  const SkillCreateException(this.kind, {this.detail});

  @override
  String toString() =>
      'SkillCreateException($kind${detail == null ? '' : ': $detail'})';
}

String _basename(String path) {
  final fwd = path.lastIndexOf('/');
  final back = path.lastIndexOf('\\');
  final cut = fwd > back ? fwd : back;
  return cut >= 0 ? path.substring(cut + 1) : path;
}

String _timestamp(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}-'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
}

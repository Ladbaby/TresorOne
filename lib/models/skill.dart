/// The skill library's data types.
///
/// A skill is a folder with a `SKILL.md` in it. TresorOne keeps one canonical
/// folder per skill in a library (`<exe dir>/skills/<name>/`) and hands it to
/// each agent by linking (or, when a link is not possible, copying) that folder
/// into the agent's own `skills` directory.
///
/// [Skill] is the composition of two halves: [SkillRecord], what `library.json`
/// remembers, and the folder on disk (frontmatter, files, placements). A skill
/// the user dropped into the library by hand has no record and is still listed;
/// a record whose folder is gone is still listed, so the index never silently
/// loses something.
library;

/// Where a skill came from.
///
/// [kind] values are wire strings written to `library.json` — do not rename
/// them casually.
class SkillSource {
  /// A GitHub repository, installed by ID (`owner/repo`) or by its URL.
  static const kindGithub = 'github';

  /// Any other git repository (GitLab, a self-hosted host, `file://`, ssh).
  static const kindGit = 'git';

  /// A folder on this machine. Installed by linking, so an edit there is live.
  static const kindFolder = 'folder';

  /// Brought in from an agent's own skills folder, or from the shared
  /// `~/.agents/skills` — a skill the user installed before TresorOne ever ran.
  static const kindFound = 'found';

  final String kind;

  /// `owner/repo` for GitHub, the clone address for git, empty for a folder.
  final String repo;

  /// Branch, tag or sha. Empty means the repository's default branch.
  final String ref;

  /// The skill's path *inside* the repository, e.g. `skills/my-skill`.
  final String path;

  /// The absolute folder on this machine, for [kindFolder].
  final String dir;

  const SkillSource({
    required this.kind,
    this.repo = '',
    this.ref = '',
    this.path = '',
    this.dir = '',
  });

  bool get isRemote => kind == kindGithub || kind == kindGit;

  /// One line for a row's source sub-line.
  String get display {
    if (kind == kindFolder || kind == kindFound) return dir;
    final at = ref.isEmpty ? '' : '@$ref';
    final inside = path.isEmpty ? '' : ' · $path';
    return '$repo$at$inside';
  }

  Map<String, Object?> toJson() => {
    'kind': kind,
    if (repo.isNotEmpty) 'repo': repo,
    if (ref.isNotEmpty) 'ref': ref,
    if (path.isNotEmpty) 'path': path,
    if (dir.isNotEmpty) 'dir': dir,
  };

  static SkillSource? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = '${raw['kind'] ?? ''}';
    if (kind.isEmpty) return null;
    return SkillSource(
      kind: kind,
      repo: '${raw['repo'] ?? ''}',
      ref: '${raw['ref'] ?? ''}',
      path: '${raw['path'] ?? ''}',
      dir: '${raw['dir'] ?? ''}',
    );
  }
}

/// One file inside a skill folder, as the reader lists it.
class SkillFile {
  /// Path relative to the skill's folder, with `/` separators.
  final String name;

  final int sizeBytes;

  const SkillFile({required this.name, required this.sizeBytes});

  Map<String, Object?> toJson() => {'name': name, 'size': sizeBytes};

  static SkillFile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = '${raw['name'] ?? ''}';
    if (name.isEmpty) return null;
    return SkillFile(
      name: name,
      sizeBytes: switch (raw['size']) {
        final int n => n,
        final String s => int.tryParse(s) ?? 0,
        _ => 0,
      },
    );
  }
}

/// What an agent's entry for a skill currently is.
enum PlacementKind {
  /// Nothing at that path.
  absent,

  /// A symlink (or Windows junction) pointing at the library's folder.
  oursLink,

  /// A folder carrying our marker file.
  oursCopy,

  /// The user's own (or another tool's) entry. Never touched, never deleted.
  foreign,
}

/// What one agent's folder currently holds for one skill.
class SkillPlacement {
  final String targetId;

  /// The agent-side entry path: `<agent skills root>/<skill name>`.
  final String path;

  final PlacementKind kind;

  /// Our copy whose recorded hash no longer matches the library's.
  final bool stale;

  const SkillPlacement({
    required this.targetId,
    required this.path,
    required this.kind,
    this.stale = false,
  });

  /// True when TresorOne put this entry there.
  bool get isOurs =>
      kind == PlacementKind.oursLink || kind == PlacementKind.oursCopy;

  bool get present => kind != PlacementKind.absent;
}

/// Something the page shows as a warning or an error on a skill's row.
///
/// Never blocks the rest of the row — mirroring magpie, where an unreadable
/// front matter is a tag and the skill still lists.
enum SkillProblemKind {
  /// `SKILL.md` says something we could not read.
  frontmatterBad,

  /// The folder has no `SKILL.md`, or the folder is gone entirely.
  noSkillFile,

  /// A frontmatter `name` that differs from the folder name.
  nameMismatch,

  /// The agent already has its own folder there, so we wrote nothing.
  foreignInWay,

  /// Linking failed on every tier and a copy was made instead.
  copyFallback,

  /// The skill's own folder could not be reached or written.
  dirUnwritable,

  /// The folder or a file in it is over the size we are willing to carry.
  tooLarge,
}

class SkillProblem {
  final SkillProblemKind kind;
  final String? detail;

  /// Which agent this is about, when it is about one.
  final String? targetId;

  const SkillProblem({required this.kind, this.detail, this.targetId});
}

/// The persisted half of a skill: everything `library.json` remembers.
///
/// Nothing here is read from disk on every scan — the folder, its frontmatter
/// and the placements are. This is only what only *we* can know: where the
/// skill came from, and which agents it was given to.
class SkillRecord {
  /// The folder name in the library. Its primary key, case-insensitive.
  final String name;

  final SkillSource? source;

  /// Target ids the skill is given to, sorted and de-duplicated.
  final List<String> agents;

  /// The folder hash we last wrote a copy against.
  final String hash;

  final DateTime? updatedAt;

  const SkillRecord({
    required this.name,
    this.source,
    this.agents = const [],
    this.hash = '',
    this.updatedAt,
  });

  SkillRecord copyWith({
    List<String>? agents,
    String? hash,
    DateTime? updatedAt,
  }) => SkillRecord(
    name: name,
    source: source,
    agents: agents ?? this.agents,
    hash: hash ?? this.hash,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    if (source != null) 'source': source!.toJson(),
    if (agents.isNotEmpty) 'agents': agents,
    if (hash.isNotEmpty) 'hash': hash,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  static SkillRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = '${raw['name'] ?? ''}';
    if (name.isEmpty) return null;
    final rawAgents = raw['agents'];
    return SkillRecord(
      name: name,
      source: SkillSource.fromJson(raw['source']),
      agents: rawAgents is List
          ? rawAgents.map((e) => '$e').toList()
          : const [],
      hash: '${raw['hash'] ?? ''}',
      updatedAt: DateTime.tryParse('${raw['updatedAt']}'),
    );
  }
}

/// One library skill, as the page renders it.
class Skill {
  /// The folder name in the library.
  final String name;

  /// Absolute path of the skill's folder.
  final String dir;

  /// From the frontmatter, whitespace-collapsed. Empty when unreadable.
  final String description;

  /// `disable-model-invocation: true` — the agent only loads it when typed.
  final bool manual;

  /// 64-symbol hex digest of the folder, for copy staleness.
  final String hash;

  /// Null when the user authored it here.
  final SkillSource? source;

  /// Target ids recorded for it.
  final List<String> agents;

  /// Non-null when the frontmatter could not be read.
  final String? frontmatterError;

  /// A warning when the frontmatter `name` disagrees with the folder name.
  final String? calledName;

  final List<SkillFile> files;

  /// True when [files] was cut short by the file-count or size cap.
  final bool filesTruncated;

  final int totalBytes;

  final List<SkillPlacement> placements;

  final List<SkillProblem> problems;

  /// False when the library's folder for this record is gone.
  final bool dirExists;

  const Skill({
    required this.name,
    required this.dir,
    this.description = '',
    this.manual = false,
    this.hash = '',
    this.source,
    this.agents = const [],
    this.frontmatterError,
    this.calledName,
    this.files = const [],
    this.filesTruncated = false,
    this.totalBytes = 0,
    this.placements = const [],
    this.problems = const [],
    this.dirExists = true,
  });

  /// The placement for one target, or null when it has no entry there.
  SkillPlacement? placementFor(String targetId) {
    for (final p in placements) {
      if (p.targetId == targetId) return p;
    }
    return null;
  }

  /// The agent ids whose entry is a marked copy, not a link.
  List<String> get copiedTargets => [
    for (final p in placements)
      if (p.kind == PlacementKind.oursCopy) p.targetId,
  ];

  /// The agent ids whose entry is ours (link or copy) and right now.
  List<String> get placedTargets => [
    for (final p in placements)
      if (p.isOurs && !p.stale) p.targetId,
  ];
}

/// `library.json` — the whole index.
///
/// Lives inside the library folder rather than beside `tresor_local.yaml`, so a
/// folder a user backs up or copies to another machine carries its own index.
class SkillsSnapshot {
  static const int currentVersion = 1;

  final List<SkillRecord> skills;

  const SkillsSnapshot({this.skills = const []});

  static const empty = SkillsSnapshot();

  /// The record for [name], matched case-insensitively.
  SkillRecord? recordFor(String name) {
    final key = name.toLowerCase();
    for (final r in skills) {
      if (r.name.toLowerCase() == key) return r;
    }
    return null;
  }

  SkillsSnapshot withRecord(SkillRecord record) {
    final key = record.name.toLowerCase();
    return SkillsSnapshot(
      skills: [
        for (final r in skills)
          if (r.name.toLowerCase() != key) r,
        record,
      ],
    );
  }

  SkillsSnapshot without(String name) {
    final key = name.toLowerCase();
    return SkillsSnapshot(
      skills: [
        for (final r in skills)
          if (r.name.toLowerCase() != key) r,
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'version': currentVersion,
    'skills': [for (final s in skills) s.toJson()],
  };

  static SkillsSnapshot fromJson(Map<String, Object?> json) {
    final raw = json['skills'];
    if (raw is! List) return empty;
    final out = <SkillRecord>[];
    for (final entry in raw) {
      final parsed = SkillRecord.fromJson(entry);
      if (parsed != null) out.add(parsed);
    }
    return SkillsSnapshot(skills: out);
  }
}

/// One line of an operation preview: something we would do to a path.
///
/// A directory link has no [ClientFile] format, so it cannot ride the diff
/// dialog's [FilePreview]; this is the shape the operation preview takes.
class SkillOperationLine {
  /// The path the operation touches.
  final String path;

  /// What happens to it — a localization key already rendered by the caller.
  final String description;

  /// True when the path does not exist yet, so the dialog can say so.
  final bool creates;

  const SkillOperationLine({
    required this.path,
    required this.description,
    this.creates = false,
  });
}

/// A skill an agent already has, which the library does not.
///
/// The mirror of magpie's `FoundSkill`: everything the agents' own folders hold
/// that the library cannot manage yet. Discovery walks every agent's skills
/// folder plus the shared `~/.agents/skills`, and folds entries pointing at the
/// same folder into one candidate.
///
/// [agents] is the agents whose own entry **is this very folder** (a link, a
/// junction, or the folder itself). [copies] is the agents holding a *different*
/// folder with the same files — some tools clone a skill into each agent's
/// folder, and those are the agents that get the library's in its place.
/// [others] is agents with a different skill of the same name, which is why a
/// name can be found without being adoptable.
class FoundSkill {
  /// The name the library would file it under: the folder name, sanitised.
  final String name;

  /// The name `SKILL.md` calls itself, when it differs. Agents use this one.
  final String? calledName;

  /// From the frontmatter, whitespace-collapsed. Empty when unreadable.
  final String description;

  /// Non-null when the frontmatter could not be read.
  final String? frontmatterError;

  /// True when `SKILL.md` sets `disable-model-invocation` — the agent only runs
  /// it when the user asks for it by name.
  final bool manual;

  /// The absolute folder this candidate really is, with links resolved.
  final String real;

  /// The folder as the first agent names it, for display. Equal to [real] when
  /// the entry is the folder itself rather than a link.
  final String at;

  /// Target ids whose own entry is this very folder.
  final List<String> agents;

  /// Target ids holding a copy of the same files in a folder of their own.
  final List<String> copies;

  /// Target ids holding a differently-built skill of the same name.
  final List<String> others;

  /// The shared `~/.agents/skills` entry, when the skill is kept there. A skill
  /// there is read by several agents on their own, so it stays where it is and
  /// the library links to it rather than moving it.
  final String shared;

  const FoundSkill({
    required this.name,
    required this.real,
    required this.at,
    this.calledName,
    this.description = '',
    this.frontmatterError,
    this.manual = false,
    this.agents = const [],
    this.copies = const [],
    this.others = const [],
    this.shared = '',
  });

  /// True when the skill is kept in `~/.agents/skills` rather than an agent's
  /// own folder, so adopting it links to it there instead of moving it.
  bool get isShared => shared.isNotEmpty;

  /// Every target that already has it, as one sorted list. These are the ones
  /// ticked when it is adopted.
  List<String> get holders => [...agents, ...copies]..sort();

  /// True when an agent holds a *different* skill by this name, so bringing it
  /// in would leave that one standing.
  bool get hasOthers => others.isNotEmpty;
}

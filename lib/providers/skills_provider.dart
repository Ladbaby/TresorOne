/// The skill library's providers.
///
/// All manual providers rather than `@riverpod` codegen: the whole feature is
/// desktop-local filesystem work with no daemon round-trip, and keeping it out of
/// the generated files means `build_runner` never has to run for a change here.
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_data_dir.dart';
import '../core/detached_work.dart';
import '../core/platform.dart';
import '../models/catalog.dart';
import '../models/client_profile.dart' show HostPaths;
import '../models/skill.dart';
import '../services/skills/skill_probe.dart';
import '../services/skills/skill_targets.dart';
import '../services/skills/skills_service.dart';
import '../services/skills/skills_state_store.dart';

/// Handing a skill to an agent writes into another program's folder on this
/// machine, which only makes sense on desktop. Same shape as
/// `clientProfilesSupportedProvider` so tests can flip it without a real OS.
final skillsSupportedProvider = Provider<bool>((ref) => isDesktopOS);

final skillTargetsProvider = Provider<List<SkillTarget>>(
  (ref) => defaultSkillTargets(),
);

/// Where the library lives: `<exe dir>/skills`. Overridden in `main.dart` with
/// [tresorSkillsDir] and in tests with a temp directory — never read from
/// `Platform.resolvedExecutable` at use time.
final skillsLibraryDirProvider = Provider<Directory>(
  (ref) => tresorSkillsDir(),
);

final skillsStateStoreProvider = Provider<SkillsStateStore>(
  (ref) =>
      SkillsStateStore(directory: ref.watch(skillsLibraryDirProvider).path),
);

final skillsServiceProvider = Provider<SkillsService>(
  (ref) => SkillsService(
    host: HostPaths.fromEnvironment(),
    libraryDir: ref.watch(skillsLibraryDirProvider).path,
    targets: ref.watch(skillTargetsProvider),
  ),
);

/// The HTTP client GitHub tarball fetches use, injectable so a test never
/// opens a socket; null means the package's own client.
final skillsGithubClientProvider = Provider<http.Client?>((ref) => null);

/// The folder picker, injectable so a widget test never opens a real dialog.
/// Mirrors `pluginBundlePickerProvider`.
final skillsDirectoryPickerProvider = Provider<Future<String?> Function()>(
  (ref) =>
      () => getDirectoryPath(),
);

/// Everything the page renders.
class SkillsOverview {
  /// Library path, so the page can show where skills live.
  final String libraryDir;

  final List<Skill> skills;

  /// Every target, with whether it is usable on this machine.
  final List<SkillTarget> targets;

  /// Target ids that resolve to a real folder here.
  final Set<String> availableTargetIds;

  /// Skills already in the agents' own folders that the library does not have.
  final List<FoundSkill> found;

  /// The install card's candidate list, when a probe has run.
  final List<SkillCandidate> candidates;

  /// The source the candidates came from, for the install call.
  final String? probeSource;

  /// The temp folder the candidates were read from, to delete after installing.
  final String? probeTempDir;

  /// A machine tag (`needsGit`, `probeBadAddress`, …) when the last probe
  /// failed.
  final String? probeError;

  /// True while a write or a probe is in flight.
  final bool busy;

  /// A tag for the last operation's outcome, localized by the caller.
  final String? message;

  const SkillsOverview({
    required this.libraryDir,
    this.skills = const [],
    this.found = const [],
    this.targets = const [],
    this.availableTargetIds = const {},
    this.candidates = const [],
    this.probeSource,
    this.probeTempDir,
    this.probeError,
    this.busy = false,
    this.message,
  });

  static const empty = SkillsOverview(libraryDir: '');

  SkillsOverview copyWith({
    List<Skill>? skills,
    List<FoundSkill>? found,
    Set<String>? availableTargetIds,
    List<SkillCandidate>? candidates,
    String? probeSource,
    String? probeTempDir,
    String? probeError,
    bool? busy,
    String? message,
    bool clearProbe = false,
    bool clearMessage = false,
  }) => SkillsOverview(
    libraryDir: libraryDir,
    skills: skills ?? this.skills,
    found: found ?? this.found,
    targets: targets,
    availableTargetIds: availableTargetIds ?? this.availableTargetIds,
    candidates: clearProbe ? const [] : (candidates ?? this.candidates),
    probeSource: clearProbe ? null : (probeSource ?? this.probeSource),
    probeTempDir: clearProbe ? null : (probeTempDir ?? this.probeTempDir),
    probeError: clearProbe ? null : (probeError ?? this.probeError),
    busy: busy ?? this.busy,
    message: clearMessage ? null : (message ?? this.message),
  );

  /// Targets that exist on this machine, in table order.
  List<SkillTarget> get availableTargets => [
    for (final t in targets)
      if (availableTargetIds.contains(t.id)) t,
  ];

  /// Targets that do not resolve here, so the page can fold them away.
  List<SkillTarget> get unavailableTargets => [
    for (final t in targets)
      if (!availableTargetIds.contains(t.id)) t,
  ];

  /// Skills with something at an agent's path.
  int get placedCount =>
      skills.where((s) => s.placements.any((p) => p.isOurs)).length;
}

final skillsViewProvider = AsyncNotifierProvider<SkillsView, SkillsOverview>(
  SkillsView.new,
);

/// The page's state, and every mutation channel.
class SkillsView extends AsyncNotifier<SkillsOverview> {
  int _generation = 0;
  bool _disposed = false;

  /// The outcome of the last mutation. Set by every write, read by the page, and
  /// cleared when the next write starts.
  String? _message;

  @override
  Future<SkillsOverview> build() async {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    if (!ref.watch(skillsSupportedProvider)) {
      return SkillsOverview.empty;
    }
    // Watched so a different library still rebuilds; the read itself lives in
    // [_read], which [rescan] and every write also call.
    ref.watch(skillsServiceProvider);
    ref.watch(skillsStateStoreProvider);
    return _read();
  }

  /// Reads the whole library off disk: skills, agent-side skills, and which
  /// agents exist on this machine right now.
  Future<SkillsOverview> _read() async {
    final message = _message;
    final service = ref.read(skillsServiceProvider);
    final index = await ref.read(skillsStateStoreProvider).load();
    // Reading the library and probing every agent's folder are blocking disk
    // calls; run them off the UI isolate so the page paints while they work.
    final (skills, found, available) =
        await ref.read(
          detachedRunnerProvider,
        )<(List<Skill>, List<FoundSkill>, Set<String>)>(() async {
          final skills = await service.scan(index);
          final found = service.findInstalledSkills(index);
          final available = <String>{};
          for (final target in service.targets) {
            if (resolveSkillsRoot(target, service.host) != null) {
              available.add(target.id);
            }
          }
          return (skills, found, available);
        });
    return SkillsOverview(
      libraryDir: service.libraryDir,
      skills: skills,
      found: found,
      targets: service.targets,
      availableTargetIds: available,
      message: message,
    );
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  /// Re-reads the library from disk, picking up edits made in another program.
  Future<void> rescan() async {
    if (_disposed) return;
    // Say something is happening: a library of a few hundred folders takes long
    // enough for a silent press to read as a dead button.
    state = AsyncData(_overview.copyWith(busy: true));
    await _refresh(_message);
  }

  /// Sets the outcome tag and re-reads the library into the state.
  ///
  /// Every write and every rescan ends here instead of in
  /// `ref.invalidateSelf()`: an invalidate is deferred to the next frame, is
  /// skipped outright while nothing is watching, and its read can land *after*
  /// a newer one and put stale folders back on screen.
  Future<void> _refresh(String? tag) async {
    if (_disposed) return;
    final generation = _generation;
    _message = tag;
    final next = await _read();
    if (!_current(generation)) return;
    state = AsyncData(next);
  }

  SkillsOverview get _overview => state.valueOrNull ?? SkillsOverview.empty;

  /// Gives a skill to exactly the agents in [targetIds], or takes it away from
  /// the ones not listed.
  Future<bool> setAgents(String name, List<String> targetIds) => _run(() async {
    final service = ref.read(skillsServiceProvider);
    final store = ref.read(skillsStateStoreProvider);
    final skill = _skillNamed(name);
    if (skill == null) return 'opFailed';
    final result = await service.applySync(
      skill: skill,
      wantedTargetIds: targetIds,
    );
    final index = await store.load();
    await store.save(
      index.withRecord(
        service.recordAfterSync(
          skill: skill,
          wantedTargetIds: targetIds,
          problems: result.problems,
        ),
      ),
    );
    return 'opOk:${targetIds.length}';
  });

  /// Creates a skill and gives it to [targetIds].
  ///
  /// Returns a machine tag: `ok`, or one of the create-failure kinds.
  Future<String> create({
    required String name,
    required String description,
    List<String> targetIds = const [],
  }) async {
    final service = ref.read(skillsServiceProvider);
    final store = ref.read(skillsStateStoreProvider);
    final index = await store.load();
    SkillsSnapshot next;
    try {
      next = await service.create(
        index: index,
        name: name,
        description: description,
        agents: const [],
      );
    } on SkillCreateException catch (e) {
      return e.kind;
    }
    await store.save(next);
    if (targetIds.isNotEmpty) {
      final created = Skill(
        name: name.trim(),
        dir: '${service.libraryDir}${Platform.pathSeparator}${name.trim()}',
      );
      await service.applySync(skill: created, wantedTargetIds: targetIds);
      final after = await store.load();
      await store.save(
        after.withRecord(
          service.recordAfterSync(
            skill: created,
            wantedTargetIds: targetIds,
            problems: const [],
          ),
        ),
      );
    }
    await _refresh('ok');
    return 'ok';
  }

  /// Writes a `SKILL.md`, after the caller confirmed the diff.
  Future<bool> writeSkillFile(String name, String text) => _run(() async {
    await ref.read(skillsServiceProvider).writeFile(name, 'SKILL.md', text);
    return 'saved';
  });

  /// Brings skills already in the agents' folders into the library.
  ///
  /// One that cannot be moved is left where it is and said in the message; the
  /// others are brought in all the same.
  Future<bool> adoptFound(List<FoundSkill> picked) async {
    if (_disposed || _overview.busy || picked.isEmpty) return false;
    final generation = _generation;
    _message = null;
    state = AsyncData(_overview.copyWith(busy: true, clearMessage: true));
    final service = ref.read(skillsServiceProvider);
    final store = ref.read(skillsStateStoreProvider);
    var brought = 0;
    String? failure;
    try {
      var index = await store.load();
      for (final skill in picked) {
        try {
          index = await service.adoptFoundSkill(index: index, found: skill);
          brought++;
        } on SkillCreateException catch (e) {
          failure = e.detail ?? e.kind;
        }
      }
      if (brought > 0) await store.save(index);
    } catch (error) {
      failure = '$error';
    }
    if (!_current(generation)) return brought > 0;
    await _refresh(failure != null ? 'opFailed:$failure' : 'adopted:$brought');
    return brought > 0;
  }

  /// Deletes a skill: lifts our links and copies, optionally keeps a backup.
  Future<bool> deleteSkill(String name, {bool keepBackup = true}) =>
      _run(() async {
        final service = ref.read(skillsServiceProvider);
        final store = ref.read(skillsStateStoreProvider);
        final skill = _skillNamed(name);
        final index = await store.load();
        await store.save(
          await service.delete(
            index: index,
            name: name,
            placements: skill?.placements ?? const [],
            keepBackup: keepBackup,
          ),
        );
        return 'skillDeleted:$name';
      });

  /// Finds the skills in whatever [raw] is, and puts them in the overview for
  /// the user to tick.
  Future<void> probeSource(String raw) async {
    if (_disposed) return;
    final generation = _generation;
    final parsed = parseSkillSource(raw);
    if (parsed == null) {
      state = AsyncData(_overview.copyWith(probeError: 'probeBadAddress'));
      return;
    }
    state = AsyncData(_overview.copyWith(busy: true, clearProbe: true));
    try {
      final probe = await probeSkillSource(
        source: parsed,
        host: ref.read(skillsServiceProvider).host,
        existingNames: [for (final skill in _overview.skills) skill.name],
        client: ref.read(skillsGithubClientProvider),
      );
      if (!_current(generation)) {
        disposeProbeTemp(probe);
        return;
      }
      state = AsyncData(
        _overview.copyWith(
          busy: false,
          candidates: probe.candidates,
          // The folder candidate paths are relative to — the tarball's own
          // root for GitHub, the temp folder for a clone — so installing a
          // candidate finds its files.
          probeSource:
              probe.rootDir ??
              (parsed.kind == SkillSource.kindFolder
                  ? parsed.dir
                  : (probe.tempDir ?? '')),
          probeTempDir: probe.tempDir,
        ),
      );
    } on SkillProbeException catch (e) {
      if (!_current(generation)) return;
      state = AsyncData(_overview.copyWith(busy: false, probeError: e.kind));
    }
  }

  /// Installs the ticked candidates into the library and gives them to
  /// [targetIds].
  Future<void> installPicked({
    required List<SkillCandidate> picked,
    required List<String> targetIds,
  }) async {
    if (_disposed || picked.isEmpty) return;
    final generation = _generation;
    final overview = _overview;
    final sourceRoot = overview.probeSource;
    if (sourceRoot == null || sourceRoot.isEmpty) return;
    _message = null;
    state = AsyncData(overview.copyWith(busy: true, clearMessage: true));
    final service = ref.read(skillsServiceProvider);
    final store = ref.read(skillsStateStoreProvider);
    var installed = 0;
    try {
      for (final candidate in picked) {
        await installCandidate(
          candidate: candidate,
          sourceRoot: sourceRoot,
          libraryDir: service.libraryDir,
          link: overview.probeTempDir == null,
        );
        installed++;
      }
      if (installed > 0) {
        // Point each freshly installed skill at the targets the user ticked.
        final index = await store.load();
        var next = index;
        for (final candidate in picked) {
          final skill = Skill(
            name: candidate.name,
            dir:
                '${service.libraryDir}${Platform.pathSeparator}${candidate.name}',
          );
          await service.applySync(skill: skill, wantedTargetIds: targetIds);
          next = next.withRecord(
            service.recordAfterSync(
              skill: skill,
              wantedTargetIds: targetIds,
              problems: const [],
            ),
          );
        }
        await store.save(next);
      }
      final tempDir = overview.probeTempDir;
      if (tempDir != null && tempDir.isNotEmpty) {
        try {
          Directory(tempDir).deleteSync(recursive: true);
        } on FileSystemException {
          // Best effort; a stale temp folder is harmless.
        }
      }
      if (!_current(generation)) return;
      await _refresh('installed:$installed');
    } catch (error) {
      if (!_current(generation)) return;
      await _refresh('opFailed:$error');
    }
  }

  /// Installs one skill from the skills.sh catalog and gives it to
  /// [targetIds].
  ///
  /// Same path as [installPicked], for a skill that has to be fetched by its
  /// repository and folder rather than by a source the user typed: the probe
  /// downloads the repository, the one skill folder is copied in, then the
  /// record remembers where it came from and which agents have it.
  Future<bool> installCatalogSkill({
    required SkillsCatalogEntry entry,
    required List<String> targetIds,
  }) async {
    if (_disposed) return false;
    if (_overview.busy) return false;
    final generation = _generation;
    final overview = _overview;
    _message = null;
    state = AsyncData(overview.copyWith(busy: true, clearMessage: true));
    final service = ref.read(skillsServiceProvider);
    final store = ref.read(skillsStateStoreProvider);
    try {
      final candidate = await installGithubSkill(
        repo: entry.source,
        skillId: entry.skillId,
        host: service.host,
        libraryDir: service.libraryDir,
        existingNames: [for (final skill in overview.skills) skill.name],
        client: ref.read(skillsGithubClientProvider),
      );
      final skill = Skill(
        name: candidate.name,
        dir: '${service.libraryDir}${Platform.pathSeparator}${candidate.name}',
        description: candidate.description,
        source: SkillSource(
          kind: SkillSource.kindGithub,
          repo: entry.source,
          path: candidate.path,
        ),
      );
      final result = await service.applySync(
        skill: skill,
        wantedTargetIds: targetIds,
      );
      final index = await store.load();
      await store.save(
        index.withRecord(
          service.recordAfterSync(
            skill: skill,
            wantedTargetIds: targetIds,
            problems: result.problems,
          ),
        ),
      );
      if (!_current(generation)) return true;
      await _refresh('installed:1');
      return true;
    } catch (error) {
      if (!_current(generation)) return false;
      await _refresh('opFailed:$error');
      return false;
    }
  }

  Skill? _skillNamed(String name) {
    for (final skill in _overview.skills) {
      if (skill.name.toLowerCase() == name.toLowerCase()) return skill;
    }
    return null;
  }

  /// Runs one mutation: guards against re-entry, sets busy, and always leaves a
  /// message behind. Returns false when the operation threw.
  Future<bool> _run(Future<String> Function() operation) async {
    if (_disposed || _overview.busy) return false;
    final generation = _generation;
    _message = null;
    state = AsyncData(_overview.copyWith(busy: true, clearMessage: true));
    try {
      final tag = await operation();
      if (!_current(generation)) return true;
      // Read straight into the state, not through `invalidateSelf()`: the
      // rebuild it schedules is deferred, so a caller reading the state right
      // after the await would get the pre-write library, and a later read would
      // land on top of whatever the user did in between.
      await _refresh(tag);
      return tag != 'opFailed';
    } catch (error) {
      if (!_current(generation)) return false;
      await _refresh('opFailed:$error');
      return false;
    }
  }
}

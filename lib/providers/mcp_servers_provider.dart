/// The MCP server library's providers.
///
/// All manual providers rather than `@riverpod` codegen: the whole feature is
/// desktop-local filesystem work with no daemon round-trip, and keeping it out of
/// the generated files means `build_runner` never has to run for a change here.
/// Same reasoning as `skills_provider.dart`.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_data_dir.dart';
import '../core/detached_work.dart';
import '../core/platform.dart';
import '../models/catalog.dart';
import '../models/client_profile.dart' show HostPaths;
import '../models/mcp_server.dart';
import '../services/mcp/mcp_check.dart';
import '../services/mcp/mcp_service.dart';
import '../services/mcp/mcp_state_store.dart';
import '../services/mcp/mcp_targets.dart';

/// Writing a server into another program's config file only makes sense on
/// desktop. Same shape as `skillsSupportedProvider` so tests can flip it.
final mcpSupportedProvider = Provider<bool>((ref) => isDesktopOS);

final mcpTargetsProvider = Provider<List<McpTarget>>(
  (ref) => defaultMcpTargets(),
);

/// Where the library lives: `<exe dir>/mcp`. Overridden in `main.dart` with
/// [tresorMcpDir] and in tests with a temp directory.
final mcpLibraryDirProvider = Provider<Directory>((ref) => tresorMcpDir());

final mcpStateStoreProvider = Provider<McpStateStore>(
  (ref) => McpStateStore(directory: ref.watch(mcpLibraryDirProvider).path),
);

final mcpServiceProvider = Provider<McpService>(
  (ref) => McpService(
    host: HostPaths.fromEnvironment(),
    libraryDir: ref.watch(mcpLibraryDirProvider).path,
    targets: ref.watch(mcpTargetsProvider),
  ),
);

/// Everything the page renders.
class McpOverview {
  /// Library path, so the page can show where the index lives.
  final String libraryDir;

  /// Every library server, joined with the agents' current entries.
  final List<McpServerView> servers;

  /// Servers the agents already have, which the library does not.
  final List<FoundMcpServer> found;

  /// Every target, with whether it is usable on this machine.
  final List<McpTarget> targets;

  /// Target ids whose config directory exists here.
  final Set<String> availableTargetIds;

  /// The last check's result per server name.
  final Map<String, McpCheckResult> checks;

  /// Names whose check is in flight right now.
  final Set<String> checking;

  /// True while a write or a check is in flight.
  final bool busy;

  /// A tag for the last operation's outcome, localized by the caller.
  final String? message;

  const McpOverview({
    required this.libraryDir,
    this.servers = const [],
    this.found = const [],
    this.targets = const [],
    this.availableTargetIds = const {},
    this.checks = const {},
    this.checking = const {},
    this.busy = false,
    this.message,
  });

  static const empty = McpOverview(libraryDir: '');

  McpOverview copyWith({
    List<McpServerView>? servers,
    List<FoundMcpServer>? found,
    Set<String>? availableTargetIds,
    Map<String, McpCheckResult>? checks,
    Set<String>? checking,
    bool? busy,
    String? message,
    bool clearMessage = false,
  }) => McpOverview(
    libraryDir: libraryDir,
    servers: servers ?? this.servers,
    found: found ?? this.found,
    targets: targets,
    availableTargetIds: availableTargetIds ?? this.availableTargetIds,
    checks: checks ?? this.checks,
    checking: checking ?? this.checking,
    busy: busy ?? this.busy,
    message: clearMessage ? null : (message ?? this.message),
  );

  /// Targets that exist on this machine, in table order.
  List<McpTarget> get availableTargets => [
    for (final t in targets)
      if (availableTargetIds.contains(t.id)) t,
  ];

  /// Targets that do not resolve here, so the page can fold them away.
  List<McpTarget> get unavailableTargets => [
    for (final t in targets)
      if (!availableTargetIds.contains(t.id)) t,
  ];

  /// How many agents are ticked on at least one server.
  int get agentCount => {
    for (final v in servers)
      for (final id in v.server.agents) id,
  }.length;
}

final mcpServersViewProvider =
    AsyncNotifierProvider<McpServersView, McpOverview>(McpServersView.new);

/// The page's state, and every mutation channel.
class McpServersView extends AsyncNotifier<McpOverview> {
  int _generation = 0;
  bool _disposed = false;

  /// The outcome of the last mutation. Set by every write, read by the page, and
  /// cleared when the next write starts.
  String? _message;

  /// Check results survive a rescan so a re-read of the library does not throw
  /// away a probe that already ran this session.
  Map<String, McpCheckResult> _checks = const {};

  @override
  Future<McpOverview> build() async {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    if (!ref.watch(mcpSupportedProvider)) return McpOverview.empty;
    ref.watch(mcpServiceProvider);
    ref.watch(mcpStateStoreProvider);
    return _read();
  }

  /// Reads the whole library off disk: servers, agent-side servers, and which
  /// agents exist on this machine right now.
  Future<McpOverview> _read() async {
    final message = _message;
    final service = ref.read(mcpServiceProvider);
    final index = await ref.read(mcpStateStoreProvider).load();
    // Scanning the library and reading every agent's MCP file are blocking
    // disk calls; run them off the UI isolate so the page paints while they
    // work (same reason as `SkillsView._read`).
    final (servers, found, available) =
        await ref.read(
          detachedRunnerProvider,
        )<(List<McpServerView>, List<FoundMcpServer>, Set<String>)>(() async {
          final servers = await service.scan(index);
          final found = await service.foundServers(index);
          final available = <String>{};
          for (final target in service.targets) {
            if (resolveMcpFile(target, service.host) != null) {
              available.add(target.id);
            }
          }
          return (servers, found, available);
        });
    return McpOverview(
      libraryDir: service.libraryDir,
      servers: servers,
      found: found,
      targets: service.targets,
      availableTargetIds: available,
      checks: _checks,
      message: message,
    );
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  McpOverview get _overview => state.valueOrNull ?? McpOverview.empty;

  /// Re-reads the library from disk, picking up edits made in another program.
  Future<void> rescan() async {
    if (_disposed) return;
    state = AsyncData(_overview.copyWith(busy: true));
    _checks = const {};
    await _refresh(_message);
  }

  /// Sets the outcome tag and re-reads the library into the state.
  ///
  /// Every write and every rescan ends here instead of in
  /// `ref.invalidateSelf()`, for the reasons spelled out on
  /// `SkillsView._refresh`: a deferred invalidate lands stale reads on screen.
  Future<void> _refresh(String? tag) async {
    if (_disposed) return;
    final generation = _generation;
    _message = tag;
    final next = await _read();
    if (!_current(generation)) return;
    state = AsyncData(next);
  }

  McpServer? _serverNamed(String name) {
    for (final v in _overview.servers) {
      if (v.server.name.toLowerCase() == name.toLowerCase()) return v.server;
    }
    return null;
  }

  /// What saving the editor's fields would touch, without writing anything.
  ///
  /// Backs the editor's confirmation preview, so the dialog lists the same
  /// paths `createServer`/`updateServer` will use. An invalid draft plans
  /// nothing — the save path reports the reason instead.
  Future<List<McpWrite>> planForEdit({
    String? oldName,
    required String name,
    required McpTransport transport,
    required String command,
    required List<String> args,
    required Map<String, String> env,
    required String url,
    required Map<String, String> headers,
    required String note,
    required List<String> targetIds,
  }) async {
    final previous = oldName == null ? null : _serverNamed(oldName);
    final server = _buildServer(
      name: name,
      transport: transport,
      command: command,
      args: args,
      env: env,
      url: url,
      headers: headers,
      note: note,
      targetIds: targetIds,
      hidden: previous?.hidden ?? false,
      paused: previous?.paused ?? const [],
    );
    if (server == null) return const [];
    final service = ref.read(mcpServiceProvider);
    if (previous == null || oldName == null) {
      return service.planApply(server, wantedTargetIds: targetIds);
    }
    final renamed = name.trim().toLowerCase() != oldName.toLowerCase();
    final removals = renamed
        ? await service.planRemoveEverywhere(oldName)
        : await service.planSync(
            previous,
            wantedTargetIds: targetIds,
            currentTargetIds: previous.agents,
          );
    final writes = await service.planApply(server, wantedTargetIds: targetIds);
    return [...removals, ...writes];
  }

  /// What turning [name] on or off would touch, for the confirmation preview.
  Future<List<McpWrite>> planHidden(String name, bool hidden) async {
    final server = _serverNamed(name);
    if (server == null) return const [];
    final service = ref.read(mcpServiceProvider);
    if (hidden) return service.planRemoveEverywhere(name);
    final wanted = server.paused.isEmpty ? server.agents : server.paused;
    return service.planApply(
      server.copyWith(hidden: false, agents: wanted, paused: const []),
      wantedTargetIds: wanted,
    );
  }

  /// Every file deleting [name] would touch, for the confirmation dialog.
  Future<List<McpWrite>> planDelete(String name) =>
      ref.read(mcpServiceProvider).planRemoveEverywhere(name);

  /// Creates a server and writes it into [targetIds]' config files.
  ///
  /// Returns a machine tag: `ok`, or one of [McpServerException]'s kinds.
  Future<String> createServer({
    required String name,
    required McpTransport transport,
    required String command,
    required List<String> args,
    required Map<String, String> env,
    required String url,
    required Map<String, String> headers,
    required String note,
    required List<String> targetIds,
  }) async {
    if (_overview.servers.any(
      (v) => v.server.name.toLowerCase() == name.trim().toLowerCase(),
    )) {
      return 'nameTaken';
    }
    final server = _buildServer(
      name: name,
      transport: transport,
      command: command,
      args: args,
      env: env,
      url: url,
      headers: headers,
      note: note,
      targetIds: targetIds,
    );
    if (server == null) return 'opFailed';
    final tag = await _run(() async {
      final store = ref.read(mcpStateStoreProvider);
      final service = ref.read(mcpServiceProvider);
      final index = await store.load();
      await store.save(index.withServer(server));
      final writes = await service.planApply(
        server,
        wantedTargetIds: targetIds,
      );
      await service.apply(writes);
      return 'ok';
    });
    return tag ? 'ok' : 'opFailed';
  }

  /// Updates a server, renaming it when [oldName] differs from the new name and
  /// retargeting the agents that changed.
  Future<String> updateServer({
    required String oldName,
    required String name,
    required McpTransport transport,
    required String command,
    required List<String> args,
    required Map<String, String> env,
    required String url,
    required Map<String, String> headers,
    required String note,
    required List<String> targetIds,
  }) async {
    final renamed = name.trim().toLowerCase() != oldName.toLowerCase();
    if (renamed &&
        _overview.servers.any(
          (v) => v.server.name.toLowerCase() == name.trim().toLowerCase(),
        )) {
      return 'nameTaken';
    }
    final previous = _serverNamed(oldName);
    if (previous == null) return 'opFailed';
    final server = _buildServer(
      name: name,
      transport: transport,
      command: command,
      args: args,
      env: env,
      url: url,
      headers: headers,
      note: note,
      targetIds: targetIds,
      hidden: previous.hidden,
      paused: previous.paused,
    );
    if (server == null) return 'opFailed';
    final ok = await _run(() async {
      final store = ref.read(mcpStateStoreProvider);
      final service = ref.read(mcpServiceProvider);
      var index = await store.load();
      if (renamed) {
        // Take the old entry out before the new one in, so a rename never
        // leaves both names on an agent.
        final removals = await service.planRemoveEverywhere(oldName);
        await service.apply(removals);
        index = index.without(oldName);
      } else {
        final removals = await service.planSync(
          previous,
          wantedTargetIds: targetIds,
          currentTargetIds: previous.agents,
        );
        await service.apply(removals);
      }
      await store.save(index.withServer(server));
      final writes = await service.planApply(
        server,
        wantedTargetIds: targetIds,
      );
      await service.apply(writes);
      return 'opOk';
    });
    return ok ? 'ok' : 'opFailed';
  }

  /// Turns a library server on or off. Off writes it out of every agent's file
  /// and remembers which agents it had; on puts it back where it was.
  Future<bool> setHidden(String name, bool hidden) => _run(() async {
    final store = ref.read(mcpStateStoreProvider);
    final service = ref.read(mcpServiceProvider);
    final server = _serverNamed(name);
    if (server == null) return 'opFailed';
    final index = await store.load();
    if (hidden) {
      final removals = await service.planRemoveEverywhere(name);
      await service.apply(removals);
      await store.save(
        index.withServer(
          server.copyWith(
            hidden: true,
            paused: server.agents,
            agents: const [],
          ),
        ),
      );
      return 'opOk';
    }
    final wanted = server.paused.isEmpty ? server.agents : server.paused;
    final next = server.copyWith(
      hidden: false,
      agents: wanted,
      paused: const [],
    );
    await store.save(index.withServer(next));
    await service.apply(await service.planApply(next, wantedTargetIds: wanted));
    return 'opOk';
  });

  /// Gives a server to exactly the agents in [targetIds], or takes it away from
  /// the ones not listed.
  Future<bool> setAgents(String name, List<String> targetIds) => _run(() async {
    final store = ref.read(mcpStateStoreProvider);
    final service = ref.read(mcpServiceProvider);
    final server = _serverNamed(name);
    if (server == null) return 'opFailed';
    final next = server.copyWith(agents: [...targetIds]..sort());
    await service.apply(
      await service.planSync(
        next,
        wantedTargetIds: targetIds,
        currentTargetIds: server.agents,
      ),
    );
    await store.save((await store.load()).withServer(next));
    await service.apply(
      await service.planApply(next, wantedTargetIds: targetIds),
    );
    return 'opOk:${targetIds.length}';
  });

  /// Brings servers the agents already have into the library, ticking the
  /// agents that already had them.
  Future<bool> adoptFound(List<FoundMcpServer> picked) async {
    if (_disposed || _overview.busy || picked.isEmpty) return false;
    final generation = _generation;
    _message = null;
    state = AsyncData(_overview.copyWith(busy: true, clearMessage: true));
    final store = ref.read(mcpStateStoreProvider);
    var brought = 0;
    String? failure;
    try {
      var index = await store.load();
      for (final f in picked) {
        index = index.withServer(
          f.server.copyWith(name: f.server.name, agents: f.agents),
        );
        brought++;
      }
      if (brought > 0) await store.save(index);
    } catch (error) {
      failure = '$error';
    }
    if (!_current(generation)) return brought > 0;
    await _refresh(failure != null ? 'opFailed:$failure' : 'adopted:$brought');
    return brought > 0;
  }

  /// Deletes a library server: takes its entry out of every agent's file, then
  /// drops it from the index.
  Future<bool> deleteServer(String name) => _run(() async {
    final store = ref.read(mcpStateStoreProvider);
    final service = ref.read(mcpServiceProvider);
    await service.apply(await service.planRemoveEverywhere(name));
    await store.save((await store.load()).without(name));
    return 'serverDeleted:$name';
  });

  /// Probes [name] once and keeps the result for the session.
  Future<void> check(String name) async {
    if (_disposed) return;
    final server = _serverNamed(name);
    if (server == null) return;
    if (_overview.checking.contains(name)) return;
    state = AsyncData(
      _overview.copyWith(checking: {..._overview.checking, name}),
    );
    final result = await checkMcpServer(server, hostEnv: Platform.environment);
    if (_disposed) return;
    _checks = {..._checks, name: result};
    state = AsyncData(
      _overview.copyWith(
        checks: _checks,
        checking: {..._overview.checking}..remove(name),
      ),
    );
  }

  /// Probes every library server, a few at a time.
  Future<void> checkAll() async {
    if (_disposed) return;
    final names = [for (final v in _overview.servers) v.server.name];
    for (var i = 0; i < names.length; i += 3) {
      final batch = names.skip(i).take(3).toList();
      await Future.wait(batch.map(check));
    }
  }

  /// What installing the catalog's [entry] into [targetIds] would touch.
  ///
  /// The name is picked from the library ([catalogNameFor]), so the preview
  /// lists the same paths [installCatalogServer] writes.
  Future<List<McpWrite>> planCatalogInstall(
    McpCatalogServer entry,
    List<String> targetIds,
  ) {
    final server = _catalogServer(entry, targetIds);
    if (server == null) return Future.value(const []);
    return ref
        .read(mcpServiceProvider)
        .planApply(server, wantedTargetIds: targetIds);
  }

  /// Adds the catalog's [entry] to the library and writes it into [targetIds]
  /// agents' config files.
  Future<String> installCatalogServer(
    McpCatalogServer entry,
    List<String> targetIds,
  ) async {
    final server = _catalogServer(entry, targetIds);
    if (server == null) return 'opFailed';
    if (_overview.busy) return 'opFailed';
    final tag = await _run(() async {
      final store = ref.read(mcpStateStoreProvider);
      final service = ref.read(mcpServiceProvider);
      final index = await store.load();
      await store.save(index.withServer(server));
      final writes = await service.planApply(
        server,
        wantedTargetIds: targetIds,
      );
      await service.apply(writes);
      return 'ok';
    });
    return tag ? 'ok' : 'opFailed';
  }

  /// The library name a catalog entry would get: what the registry calls it,
  /// with `-2`, `-3`, … when the library already has that name.
  String catalogNameFor(McpCatalogServer entry) {
    final taken = {
      for (final v in _overview.servers) v.server.name.toLowerCase(),
    };
    var candidate = entry.name;
    if (!taken.contains(candidate.toLowerCase())) return candidate;
    for (var i = 2; i < 1000; i++) {
      final suffix = '-$i';
      final trimmed = candidate.length + suffix.length > maxMcpNameLength
          ? candidate.substring(0, maxMcpNameLength - suffix.length)
          : candidate;
      final next = '$trimmed$suffix';
      if (!taken.contains(next.toLowerCase())) return next;
    }
    return candidate;
  }

  McpServer? _catalogServer(McpCatalogServer entry, List<String> targetIds) =>
      _buildServer(
        name: catalogNameFor(entry),
        transport: McpTransport.parse(entry.transport),
        command: entry.command,
        args: entry.args,
        env: entry.env,
        url: entry.url,
        headers: entry.headers,
        note: '',
        targetIds: targetIds,
      );

  /// Validates and builds the server, or returns null when the input is bad.
  ///
  /// The exception's kind is what the editor's own validation reports first, so
  /// reaching here with something wrong means the dialog was bypassed.
  McpServer? _buildServer({
    required String name,
    required McpTransport transport,
    required String command,
    required List<String> args,
    required Map<String, String> env,
    required String url,
    required Map<String, String> headers,
    required String note,
    required List<String> targetIds,
    bool hidden = false,
    List<String> paused = const [],
  }) {
    try {
      return validateMcpServer(
        McpServer(
          name: name,
          transport: transport,
          command: command,
          args: args,
          env: env,
          url: url,
          headers: headers,
          note: note,
          agents: targetIds,
          hidden: hidden,
          paused: paused,
        ),
      );
    } on McpServerException {
      return null;
    }
  }

  /// Runs one mutation: guards against re-entry, sets busy, and always leaves a
  /// message behind. Returns false when the operation threw or the tag says so.
  Future<bool> _run(Future<String> Function() operation) async {
    if (_disposed || _overview.busy) return false;
    final generation = _generation;
    _message = null;
    state = AsyncData(_overview.copyWith(busy: true, clearMessage: true));
    try {
      final tag = await operation();
      if (!_current(generation)) return true;
      await _refresh(tag);
      return !tag.startsWith('opFailed') && tag != 'opFailed';
    } catch (error) {
      if (!_current(generation)) return false;
      await _refresh('opFailed:$error');
      return false;
    }
  }
}

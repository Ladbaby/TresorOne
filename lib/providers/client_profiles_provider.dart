import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/app_data_dir.dart';
import '../core/detached_work.dart';
import '../core/platform.dart';
import '../models/client_profile.dart';
import '../providers/alias_provider.dart';
import '../providers/config_provider.dart';
import '../providers/connection_provider.dart';
import '../services/client_profiles/client_adapter.dart';
import '../services/client_profiles/client_profiles_service.dart';
import '../utils/model_candidates.dart';
import '../services/client_profiles/client_profiles_state_store.dart';

part 'client_profiles_provider.g.dart';

/// Profile auditing reads and rewrites files on this machine, which only makes
/// sense on desktop. Same shape as [localModeSupportedProvider] so tests can
/// override it without a real OS.
final clientProfilesSupportedProvider = Provider<bool>((ref) => isDesktopOS);

/// The adapters shipped in v1, in display order.
///
/// Adding a client later is one subclass plus one line here — nothing in the
/// service, the page or the writer changes.
@Riverpod(keepAlive: true)
List<ClientProfileAdapter> clientAdapters(Ref ref) => defaultClientAdapters();

/// Where the selection + stash + applied records live.
@Riverpod(keepAlive: true)
ClientProfilesStateStore clientProfilesStateStore(Ref ref) =>
    ClientProfilesStateStore(directory: tresorAppDataDir().path);

/// The audited state of every client, together with the gateway target the
/// audit was computed against.
class ClientProfilesOverview {
  /// Gateway URL a profile would be pointed at, when connected.
  final String? baseUrl;

  /// One entry per adapter, in registry order.
  final List<ClientAudit> audits;

  /// Keys the daemon currently accepts. Empty means "block applying".
  final List<String> apiKeys;

  /// Everything the picker offers, aliases first then upstream model ids.
  final List<ModelCandidate> modelCandidates;

  /// The key an apply would write, when one is picked and still valid.
  final String? selectedKey;

  /// The model an apply would write.
  final String? selectedModel;

  /// The persisted snapshot, so the UI can show apply timestamps.
  final ClientProfilesSnapshot snapshot;

  const ClientProfilesOverview({
    required this.audits,
    required this.apiKeys,
    required this.snapshot,
    this.baseUrl,
    this.modelCandidates = const [],
    this.selectedKey,
    this.selectedModel,
  });

  /// The candidate values, for lookups and tests.
  List<String> get modelOptions => modelCandidates.map((c) => c.value).toList();

  /// True when the daemon has at least one key to write into a profile.
  bool get hasApiKey => apiKeys.isNotEmpty;

  /// The target an apply would use, or null when something is missing.
  ClientTarget? get target {
    final url = baseUrl;
    final key = selectedKey;
    final model = selectedModel;
    if (url == null || url.isEmpty) return null;
    if (key == null || key.isEmpty) return null;
    if (model == null || model.isEmpty) return null;
    // The catalog lets a tier pick the Haiku that lives beside the chosen
    // model rather than the chosen model itself.
    return ClientTarget(
      baseUrl: url,
      apiKey: key,
      model: model,
      catalog: [
        for (final c in modelCandidates)
          if (c.modelId != null && c.modelId!.isNotEmpty) c.modelId!,
      ],
    );
  }

  /// Clients that are installed and have something to change.
  List<ClientAudit> get applicable =>
      audits.where((a) => a.installed && a.canApply).toList();

  /// Clients with a stash entry that a revert would restore.
  List<ClientAudit> get revertable =>
      audits.where((a) => a.canRevert && a.installed).toList();
}

/// Loads the persisted snapshot. Keep-alive: the page is the only consumer, but
/// the selection should survive navigating away and back.
@Riverpod(keepAlive: true)
class ClientProfilesState extends _$ClientProfilesState {
  @override
  Future<ClientProfilesSnapshot> build() async {
    return ref.read(clientProfilesStateStoreProvider).load();
  }

  Future<void> _persist(ClientProfilesSnapshot snapshot) async {
    await ref.read(clientProfilesStateStoreProvider).save(snapshot);
    state = AsyncValue.data(snapshot);
  }

  Future<void> selectKey(String? key) async {
    final current = state.valueOrNull ?? ClientProfilesSnapshot.empty;
    await _persist(
      key == null
          ? current.copyWith(clearKey: true)
          : current.copyWith(selectedKey: key),
    );
  }

  Future<void> selectModel(String? model) async {
    final current = state.valueOrNull ?? ClientProfilesSnapshot.empty;
    await _persist(
      model == null
          ? current.copyWith(clearModel: true)
          : current.copyWith(selectedModel: model),
    );
  }

  /// Applies the pending patches for [clientIds] (all applicable when null).
  Future<ClientOpResult> apply({
    required ClientTarget target,
    Iterable<String>? clientIds,
  }) async {
    final service = ref.read(clientProfilesServiceProvider);
    final current = state.valueOrNull ?? ClientProfilesSnapshot.empty;
    final result = await service.apply(
      snapshot: current,
      target: target,
      onSnapshot: _persist,
      clientIds: clientIds,
    );
    ref.invalidate(clientProfilesViewProvider);
    return result;
  }

  /// Reverts [clientIds] (all when null).
  Future<ClientOpResult> revert({Iterable<String>? clientIds}) async {
    final service = ref.read(clientProfilesServiceProvider);
    final current = state.valueOrNull ?? ClientProfilesSnapshot.empty;
    final result = await service.revert(
      snapshot: current,
      target: ref.read(clientProfilesViewProvider).valueOrNull?.target,
      onSnapshot: _persist,
      clientIds: clientIds,
    );
    ref.invalidate(clientProfilesViewProvider);
    return result;
  }
}

/// The service, bound to this machine.
@Riverpod(keepAlive: true)
ClientProfilesService clientProfilesService(Ref ref) => ClientProfilesService(
  host: HostPaths.fromEnvironment(),
  adapters: ref.watch(clientAdaptersProvider),
);

/// The audit the page renders.
///
/// Watches the connection (for the gateway URL), the runtime config (for
/// `proxy_api_keys`), the alias list (for model names) and the persisted
/// snapshot — so a daemon restart, a deleted key or a connection switch re-audits
/// without the user pressing anything.
@Riverpod(keepAlive: true)
class ClientProfilesView extends _$ClientProfilesView {
  @override
  Future<ClientProfilesOverview> build() async {
    final connection = ref.watch(connectionNotifierProvider);
    final runtimeConfig = ref.watch(runtimeConfigNotifierProvider);
    final aliases = ref.watch(aliasesProvider);
    final snapshotAsync = ref.watch(clientProfilesStateProvider);
    final snapshot = snapshotAsync.valueOrNull ?? ClientProfilesSnapshot.empty;
    final service = ref.watch(clientProfilesServiceProvider);

    if (!connection.isConnected) {
      // Still audit so the page can show what is installed while disconnected;
      // every row will report "not connected" rather than "no changes".
      return ClientProfilesOverview(
        audits: _sorted(await _auditOffThread(ref, service, snapshot, null)),
        apiKeys: const [],
        snapshot: snapshot,
      );
    }

    final baseUrl = connection.config.baseUrl;
    final apiKeys = runtimeConfig.valueOrNull?.proxyApiKeys ?? const <String>[];

    // A stored key that the daemon no longer accepts is treated as unpicked, so
    // the picker reappears instead of silently writing a dead key.
    // Default to the first key instead of leaving the picker blank: the daemon
    // almost always has exactly one, and an empty selection reads as "broken".
    // Only a *stored* key that the daemon no longer accepts is dropped, and that
    // deliberately stays unpicked so a dead key is never written silently.
    final storedKey = snapshot.selectedKey;
    final selectedKey = storedKey == null
        ? (apiKeys.isEmpty ? null : apiKeys.first)
        : (apiKeys.contains(storedKey) ? storedKey : null);

    final candidates = buildModelCandidates(aliases.valueOrNull ?? const []);
    final storedModel = snapshot.selectedModel;
    // A stored model that no longer exists is kept: the user may be pointing at
    // an alias that was just deleted, and silently rewriting the field would
    // hide that. The picker shows it as a missing value instead.
    final selectedModel = (storedModel != null && storedModel.isNotEmpty)
        ? storedModel
        : (candidates.isNotEmpty ? candidates.first.value : null);

    final target = (selectedKey == null || selectedModel == null)
        ? null
        : ClientTarget(
            baseUrl: baseUrl,
            apiKey: selectedKey,
            model: selectedModel,
            catalog: [
              for (final c in candidates)
                if (c.modelId != null && c.modelId!.isNotEmpty) c.modelId!,
            ],
          );

    return ClientProfilesOverview(
      audits: _sorted(await _auditOffThread(ref, service, snapshot, target)),
      apiKeys: apiKeys,
      snapshot: snapshot,
      baseUrl: baseUrl,
      modelCandidates: candidates,
      selectedKey: selectedKey,
      selectedModel: selectedModel,
    );
  }

  /// Audits every client on a background isolate.
  ///
  /// `auditAll` reads each installed tool's config file synchronously, which
  /// measured ~800 ms on a Windows home directory — enough to stall the route
  /// transition before the page could even paint. The service is plain data
  /// (adapter specs plus the host probe) so it travels with the closure; only
  /// the read-only audit runs there, never a write.
  Future<List<ClientAudit>> _auditOffThread(
    Ref ref,
    ClientProfilesService service,
    ClientProfilesSnapshot snapshot,
    ClientTarget? target,
  ) => ref.read(detachedRunnerProvider)<List<ClientAudit>>(
    () async => service.auditAll(snapshot, target),
  );

  /// Re-audits from disk, picking up files changed by other programs.
  void rescan() => ref.invalidateSelf();

  /// Installed apps first, then alphabetical within each group.
  ///
  /// Installed is what the user came for; the uninstalled tail is reference. Both
  /// groups are sorted so a given tool does not move between visits.
  List<ClientAudit> _sorted(List<ClientAudit> audits) {
    final sorted = [...audits]
      ..sort((a, b) {
        if (a.installed != b.installed) return a.installed ? -1 : 1;
        return a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      });
    return sorted;
  }
}

/// True when the local daemon binary is at least present, used to explain an
/// empty audit list on a fresh machine.
Future<bool> hasAnyClientConfig() async {
  const names = ['.claude', '.codex', '.gemini', '.config', '.cursor'];
  if (!isDesktopOS) return false;
  final host = HostPaths.fromEnvironment();
  for (final name in names) {
    if (Directory('${host.home}${Platform.pathSeparator}$name').existsSync()) {
      return true;
    }
  }
  return false;
}

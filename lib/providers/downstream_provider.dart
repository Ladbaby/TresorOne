import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/alias_group_ensure.dart';
import '../models/downstream.dart';
import '../models/downstream_oauth.dart';
import '../services/downstream_service.dart';
import 'connection_provider.dart';
import 'alias_provider.dart';
import 'rule_provider.dart';
import 'icon_provider.dart';
import 'api_client_provider.dart';
import 'plugin_package_provider.dart';
import 'plugin_provider.dart';

part 'downstream_provider.g.dart';

@Riverpod(keepAlive: true)
class Downstreams extends _$Downstreams {
  bool _modelAddDisposed = false;
  bool _modelAddDisposalTracked = false;
  int _modelAddSessionGeneration = 0;
  bool _modelRemoveDisposed = false;
  bool _modelRemoveTracking = false;
  int _modelRemoveSessionGeneration = 0;

  @override
  AsyncValue<List<Downstream>> build() {
    // Auto-refresh on first build so data loads even if the provider was
    // disposed and recreated. keepAlive: true prevents auto-dispose, but
    // build runs on first access. The catchError handles test environments
    // where the ProviderContainer may be disposed before the microtask fires.
    Future.microtask(() => refresh().catchError((_) {}));
    return const AsyncValue.loading();
  }

  Future<T> _oauthAction<T>(
    Future<T> Function(DownstreamService service) action, {
    bool reload = false,
  }) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) {
      throw StateError('Connect to a daemon before managing provider OAuth.');
    }
    final client = ref.read(apiClientProvider);
    void checkSession() {
      final current = ref.read(connectionNotifierProvider);
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token ||
          !identical(ref.read(apiClientProvider), client)) {
        throw StateError(
          'Connection changed during provider OAuth; check the original daemon before retrying.',
        );
      }
    }

    final result = await action(DownstreamService(client));
    checkSession();
    if (reload) await _refresh(validateSession: checkSession);
    return result;
  }

  Future<DownstreamOAuth> startOAuth(String id) =>
      _oauthAction((service) => service.startOAuth(id));

  Future<DownstreamOAuth> oauthStatus(String id) =>
      _oauthAction((service) => service.oauthStatus(id));

  /// Save a complete OAuth draft; secret intent is separate from read-back masks.
  Future<void> saveOAuthRecipe(
    String id,
    DownstreamAuth recipe, {
    required SecretIntent clientSecret,
  }) {
    final original = ref.read(connectionNotifierProvider);
    return _oauthAction(
      (service) => service.saveOAuthRecipe(
        id,
        recipe,
        clientSecret: clientSecret,
        validateSession: () {
          final current = ref.read(connectionNotifierProvider);
          if (!current.isConnected ||
              !identical(current.config, original.config) ||
              current.token != original.token) {
            throw StateError(
              'Connection changed; OAuth recipe save cancelled.',
            );
          }
        },
      ),
      reload: true,
    );
  }

  Future<void> disconnectOAuth(String id) =>
      _oauthAction((service) => service.disconnectOAuth(id), reload: true);

  Future<void> refresh() => _refresh();

  Future<void> _refresh({void Function()? validateSession}) async {
    validateSession?.call();
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) return;

    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    // Only show a loading spinner on the initial load (when no data
    // exists yet). Subsequent refreshes keep the cached data visible
    // so the UI never blanks out on high-latency connections.
    if (state is! AsyncData) {
      state = const AsyncValue.loading();
    }

    try {
      final list = await service.list();
      validateSession?.call();
      state = AsyncValue.data(list);
    } catch (e, st) {
      validateSession?.call();
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> create(Downstream downstream) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    try {
      final connection = ref.read(connectionNotifierProvider);
      if (!connection.isConnected) throw StateError('No daemon connected.');
      await service.create(downstream);
      final current = ref.read(connectionNotifierProvider);
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        throw StateError(
          'Connection changed during creation; check the original daemon before retrying.',
        );
      }
      _kickIconRefresh();
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);

    try {
      await service.delete(id);
      await refresh();
      // Deleting the last provider that owned a plugin package removes that
      // package server-side, so the inventory is stale until re-read. Refresh
      // here rather than in the caller: every delete path goes through this.
      try {
        await ref.read(pluginPackagesProvider.notifier).refresh();
        // The package refresh refreshes discovery too, but only when package
        // listing succeeds; refresh it here so a removed plugin id cannot linger
        // in the rule step picker until the next reconnect.
        await ref.read(pluginsProvider.notifier).refresh();
      } catch (_) {
        // A stale plugin list must not fail a delete that already succeeded.
      }
    } catch (e) {
      // Don't poison the cached list with this error; just rethrow so
      // the caller can show a snackbar. The list re-fetch on retry will
      // surface a real connection error if the daemon is unreachable.
      rethrow;
    }
  }

  /// Fetch models from the upstream provider for a saved downstream.
  /// Mirrors [DownstreamService.fetchModels] — the server probes the
  /// provider's /models endpoint and returns the discovered IDs as
  /// `{"model_ids": [...]}`. The IDs are NOT auto-persisted; the caller
  /// (the detail pane's fetch-models dialog) decides which to add via
  /// `addModelId`. We deliberately don't refresh the cache here because
  /// the server didn't mutate anything — the only state change happens
  /// later, when [addModelId] POSTs per row.
  Future<List<String>> fetchModels(String id) async {
    if (!ref.read(connectionNotifierProvider).isConnected) {
      throw StateError('Connect to a daemon before discovering models.');
    }
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      return await service.fetchModels(id);
    } catch (e) {
      // Don't poison the cached list with this error; just rethrow so
      // the caller can show a snackbar. The list re-fetch on retry will
      // surface a real connection error if the daemon is unreachable.
      rethrow;
    }
  }

  /// Remove a single model id from a saved downstream without opening
  /// the form. Used by the detail pane's chip swipe-to-delete.
  Future<void> removeModelId(String id, String modelId) async {
    if (_modelRemoveDisposed) {
      throw StateError(
        'Model-remove provider is disposed; reconnect before removing models.',
      );
    }
    if (!_modelRemoveTracking) {
      _modelRemoveTracking = true;
      ref.onDispose(() => _modelRemoveDisposed = true);
      ref.listen(connectionNotifierProvider, (previous, next) {
        if (previous != null &&
            (previous.isConnected != next.isConnected ||
                !identical(previous.config, next.config) ||
                previous.token != next.token)) {
          _modelRemoveSessionGeneration++;
        }
      });
    }
    final sessionGeneration = _modelRemoveSessionGeneration;
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) {
      throw StateError('Connect to a daemon before removing models.');
    }
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    void checkSession() {
      if (_modelRemoveDisposed) {
        throw StateError(
          'Model-remove provider was disposed during model removal; check the original daemon before retrying.',
        );
      }
      final current = ref.read(connectionNotifierProvider);
      if (_modelRemoveSessionGeneration != sessionGeneration ||
          !current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        throw StateError(
          'Connection changed during model removal; check the original daemon before retrying.',
        );
      }
    }

    try {
      await service.removeModelId(id, modelId);
    } catch (_) {
      checkSession();
      rethrow;
    }
    checkSession();
    _kickIconRefresh();
    await _refresh(validateSession: checkSession);
  }

  /// Patch a subset of fields on a saved downstream (e.g. toggle a
  /// format, change base_url, replace api_key). Mirrors
  /// [DownstreamService.patchFields]. The detail pane uses this for
  /// inline edits so we don't have to round-trip the whole row.
  Future<void> patch(String id, Map<String, dynamic> patch) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    try {
      await service.patchFields(id, patch);
      _kickIconRefresh();
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// Toggle provider availability.
  Future<void> setEnabled(String id, bool enabled) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) throw StateError('No daemon connected.');
    await DownstreamService(
      ref.read(apiClientProvider),
    ).setEnabled(id, enabled);
    void checkSession() {
      final current = ref.read(connectionNotifierProvider);
      if (!current.isConnected ||
          !identical(current.config, connection.config) ||
          current.token != connection.token) {
        throw StateError(
          'Connection changed during toggle; check the original daemon before retrying.',
        );
      }
    }

    checkSession();
    // Publish confirmed availability before dependent editors rebuild their
    // model choices. Never publish the old daemon's catalog after reconnect.
    await _refresh(validateSession: checkSession);
    checkSession();
    await Future.wait([
      ref.read(aliasesProvider.notifier).refresh(),
      ref.read(rulesProvider.notifier).refresh(),
    ]);
    checkSession();
  }

  /// Replace request paths for selected API formats.
  Future<void> saveFormatPaths(String id, Map<String, String> paths) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) throw StateError('No daemon connected.');
    await DownstreamService(
      ref.read(apiClientProvider),
    ).saveFormatPaths(id, paths);
    final current = ref.read(connectionNotifierProvider);
    if (!current.isConnected ||
        !identical(current.config, connection.config) ||
        current.token != connection.token) {
      throw StateError(
        'Connection changed during path save; check the original daemon before retrying.',
      );
    }
    await refresh();
  }

  /// Replace the custom request headers on a downstream, for either auth type.
  /// `null` clears the block; the service reads the current auth first so the
  /// stored credential is preserved rather than rewritten.
  Future<void> saveHeaders(String id, Map<String, Object?>? headers) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) throw StateError('No daemon connected.');
    await DownstreamService(
      ref.read(apiClientProvider),
    ).saveHeaders(id, headers);
    final current = ref.read(connectionNotifierProvider);
    if (!current.isConnected ||
        !identical(current.config, connection.config) ||
        current.token != connection.token) {
      throw StateError(
        'Connection changed during header save; check the original daemon before retrying.',
      );
    }
    await refresh();
  }

  /// Intentional credential replacement using nested authentication.
  ///
  /// [preserveFrom] is the row's current auth block; the daemon replaces a
  /// non-nil `auth` wholesale, so passing it keeps declared `extra_headers` from
  /// being cleared by a key edit.
  Future<void> saveApiKey(
    String id,
    String key, {
    DownstreamAuth? preserveFrom,
  }) async {
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) throw StateError('No daemon connected.');
    final client = ref.read(apiClientProvider);
    await DownstreamService(client).saveApiKeyIntent(
      id,
      key.isEmpty ? const SecretIntent.clear() : SecretIntent.change(key),
      preserveFrom: preserveFrom,
    );
    final current = ref.read(connectionNotifierProvider);
    if (!current.isConnected ||
        !identical(current.config, connection.config) ||
        current.token != connection.token) {
      throw StateError(
        'Connection changed during key save; the original daemon '
        'may have saved it. Refresh that daemon to confirm.',
      );
    }
    await refresh();
  }

  /// Fetch the unmasked API key for a saved downstream via
  /// `GET /api/downstreams/{id}?reveal=1`. Returns `null` when the
  /// downstream has no key saved or the server response can't be parsed.
  Future<String?> revealApiKey(String id) async {
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    return service.revealApiKey(id);
  }

  /// Append a model ID to a saved downstream without opening the form.
  /// Mirrors [DownstreamService.addModelId].
  Future<void> addModelId(String id, String modelId) async {
    final sessionGeneration = _trackModelAddSession();
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) {
      throw StateError('Connect to a daemon before adding models.');
    }
    final client = ref.read(apiClientProvider);
    final service = DownstreamService(client);
    void checkSession() {
      _checkModelAddSession(
        connection: connection,
        sessionGeneration: sessionGeneration,
        action: 'model addition',
      );
    }

    try {
      await service.addModelId(id, modelId);
    } catch (_) {
      checkSession();
      rethrow;
    }
    checkSession();
    _kickIconRefresh();
    await _refresh(validateSession: checkSession);
  }

  /// Make routing explicit for a model ID that several providers list.
  /// Mirrors [DownstreamService.ensureModelAliasGroup].
  ///
  /// Kept separate from [addModelId] on purpose: the caller decides *whether*
  /// to ask the user first, so the transport path stays free of UI policy.
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async {
    final sessionGeneration = _trackModelAddSession();
    final connection = ref.read(connectionNotifierProvider);
    if (!connection.isConnected) {
      throw StateError('Connect to a daemon before updating alias groups.');
    }
    void checkSession() {
      _checkModelAddSession(
        connection: connection,
        sessionGeneration: sessionGeneration,
        action: 'alias group update',
      );
    }

    final EnsureAliasGroupResult result;
    try {
      result = await DownstreamService(
        ref.read(apiClientProvider),
      ).ensureModelAliasGroup(id, modelId);
    } catch (_) {
      checkSession();
      rethrow;
    }
    checkSession();

    if (result.didCreate || result.didExtend) {
      // The Aliases tab renders the group we just changed, so refresh it
      // without letting a background failure poison that tab's state.
      try {
        await ref.read(aliasesProvider.notifier).refreshSilently();
      } catch (_) {
        // Best effort: the group is already correct on the daemon.
      }
      checkSession();
      // A new alias group introduces the model's group-level icon, so the
      // slug catalog needs a nudge just like a plain model add.
      _kickIconRefresh();
    }
    return result;
  }

  /// Lazily installs the disposal + connection-change listeners that guard
  /// model mutations, returning the generation this call belongs to.
  int _trackModelAddSession() {
    if (_modelAddDisposed) {
      throw StateError(
        'Model-add provider is disposed; reconnect before adding models.',
      );
    }
    if (!_modelAddDisposalTracked) {
      _modelAddDisposalTracked = true;
      ref.onDispose(() => _modelAddDisposed = true);
      ref.listen(connectionNotifierProvider, (previous, next) {
        if (previous != null &&
            (previous.isConnected != next.isConnected ||
                !identical(previous.config, next.config) ||
                previous.token != next.token)) {
          _modelAddSessionGeneration++;
        }
      });
    }
    return _modelAddSessionGeneration;
  }

  /// Aborts a model mutation that outlived the daemon session it started on,
  /// so a late response is never published under a replacement session.
  void _checkModelAddSession({
    required ConnectionState connection,
    required int sessionGeneration,
    required String action,
  }) {
    if (_modelAddDisposed) {
      throw StateError(
        'Model-add provider was disposed during $action; check the original daemon before retrying.',
      );
    }
    final current = ref.read(connectionNotifierProvider);
    if (_modelAddSessionGeneration != sessionGeneration ||
        !current.isConnected ||
        !identical(current.config, connection.config) ||
        current.token != connection.token) {
      throw StateError(
        'Connection changed during $action; check the original daemon before retrying.',
      );
    }
  }

  /// Best-effort icon index refresh when downstreams change. Just like
  /// aliases, fresh output_model_ids deserve a fresh server-side slug
  /// catalog so the first chip render doesn't 404 against a stale index.
  void _kickIconRefresh() {
    try {
      ref.read(iconIndexInfoProvider.notifier).refresh().catchError((_) {
        if (kDebugMode) {
          debugPrint('downstream_provider: icon index refresh failed');
        }
      });
    } catch (_) {
      // iconIndexInfoProvider may not be initialized in test contexts.
    }
  }
}

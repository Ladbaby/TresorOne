import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/plugin_package.dart';
import '../services/plugin_package_service.dart';
import 'api_client_provider.dart';
import 'connection_provider.dart';
import 'plugin_provider.dart';

enum PackageCapability { unknown, supported, unsupported, unavailable, error }

class PluginPackageState {
  final PackageCapability capability;
  final List<PluginPackage> packages;
  final bool loading;
  final bool busy;
  final String? message;

  const PluginPackageState({
    this.capability = PackageCapability.unknown,
    this.packages = const [],
    this.loading = false,
    this.busy = false,
    this.message,
  });
}

final pluginPackageServiceProvider = Provider<PluginPackageService>(
  (ref) => PluginPackageService(ref.read(apiClientProvider)),
);
final pluginPackagesProvider =
    NotifierProvider<PluginPackages, PluginPackageState>(PluginPackages.new);

/// Inventory and capability are scoped to a verified connection, not a version.
class PluginPackages extends Notifier<PluginPackageState> {
  int _generation = 0;
  int _refresh = 0;
  bool _disposed = false;

  @override
  PluginPackageState build() {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    ref.listen(connectionNotifierProvider.select(pluginConnectionIdentity), (
      old,
      next,
    ) {
      _generation++;
      _refresh++;
      state = const PluginPackageState();
      if (next.$3) Future.microtask(refresh);
    });
    if (ref.read(connectionNotifierProvider).isConnected) {
      Future.microtask(refresh);
    }
    return const PluginPackageState();
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  Future<void> refresh() async {
    if (_disposed || !ref.read(connectionNotifierProvider).isConnected) return;
    final generation = _generation;
    final request = ++_refresh;
    state = PluginPackageState(
      capability: state.capability,
      packages: state.packages,
      loading: true,
      busy: state.busy,
      message: state.message,
    );
    try {
      final packages = await ref.read(pluginPackageServiceProvider).list();
      if (!_current(generation) || request != _refresh) return;
      packages.sort((a, b) {
        final id = a.id.compareTo(b.id);
        return id != 0 ? id : a.version.compareTo(b.version);
      });
      state = PluginPackageState(
        capability: PackageCapability.supported,
        packages: List.unmodifiable(packages),
        busy: state.busy,
        message: state.message,
      );
    } catch (error) {
      if (!_current(generation) || request != _refresh) return;
      final code = error is PluginPackageException ? error.statusCode : null;
      state = PluginPackageState(
        capability: code == 404
            ? PackageCapability.unsupported
            : code == 503
            ? PackageCapability.unavailable
            : PackageCapability.error,
        busy: state.busy,
        message: code == 401
            ? 'Authentication failed. Reconnect to manage plugins.'
            : code == 404
            ? 'This daemon does not support plugin packages.'
            : code == 503
            ? 'Plugin management is unavailable on this daemon.'
            : 'Could not refresh plugin packages. Retry when the daemon is reachable.',
      );
    }
  }

  Future<void> install(String bundle) => _mutate(
    (service) async {
      await service.install(bundle);
    },
    'Plugin installed and enabled.',
    install: true,
  );

  Future<void> installRemote({
    required String url,
    String? sha256,
    String? signature,
    String? publicKey,
  }) => _mutate(
    (service) async {
      await service.installRemote(
        url: url,
        sha256: sha256,
        signature: signature,
        publicKey: publicKey,
      );
    },
    'Plugin installed and enabled.',
    install: true,
  );

  Future<void> setEnabled(PluginPackage package, bool enabled) => _mutate(
    (service) => service.setEnabled(package.id, package.version, enabled),
    enabled
        ? 'Plugin enabled. Other versions of this ID are disabled.'
        : 'Plugin disabled. Rule references remain.',
  );

  Future<void> delete(PluginPackage package) => _mutate(
    (service) => service.delete(package.id, package.version),
    'Plugin deleted. Rule references remain.',
  );

  Future<void> _mutate(
    Future<void> Function(PluginPackageService) operation,
    String success, {
    bool install = false,
  }) async {
    if (state.busy ||
        state.capability != PackageCapability.supported ||
        !ref.read(connectionNotifierProvider).isConnected) {
      return;
    }
    final generation = _generation;
    state = PluginPackageState(
      capability: state.capability,
      packages: state.packages,
      busy: true,
    );
    String message = success;
    try {
      await operation(ref.read(pluginPackageServiceProvider));
    } on TimeoutException {
      message = install
          ? 'Installation response timed out. The daemon may still complete it. Package state was refreshed; check it before retrying.'
          : 'No response received. Check refreshed package state before retrying.';
    } on PluginPackageException catch (error) {
      message = install && error.statusCode == null
          ? 'Installation outcome is unknown after a connection error. Check refreshed package state before retrying.'
          : error.toString();
    } catch (_) {
      message = install
          ? 'Installation outcome is unknown after a connection error. Check refreshed package state before retrying.'
          : 'Could not complete the operation. Check refreshed state before retrying.';
    }
    if (!_current(generation)) return;
    // Refresh even after uncertain outcomes. Never automatically repeat writes.
    await refresh();
    if (!_current(generation)) return;
    await ref.read(pluginsProvider.notifier).refresh();
    if (!_current(generation)) return;
    if (state.capability != PackageCapability.supported ||
        ref.read(pluginsProvider).hasError) {
      message +=
          ' Refresh did not complete; reconnect or refresh before retrying.';
    }
    state = PluginPackageState(
      capability: state.capability,
      packages: state.packages,
      message: message,
    );
  }
}

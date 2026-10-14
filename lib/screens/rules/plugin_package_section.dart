import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/plugin_package.dart';
import '../../widgets/status_badge.dart';
import '../../providers/connection_provider.dart';
import '../../providers/plugin_package_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../services/plugin_package_service.dart';
import '../../widgets/confirm_dialog.dart';

/// Injectable picker boundary; no filesystem path is sent to the daemon.
final pluginBundlePickerProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Plugin JSON bundle',
          extensions: ['json'],
          mimeTypes: ['application/json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null) return null;
    if (!file.name.toLowerCase().endsWith('.json')) {
      throw const FormatException(
        'Choose a .json bundle, not a ZIP or JavaScript file.',
      );
    }
    const limit = 8 * 1024 * 1024;
    final length = await file.length();
    if (length == 0 || length > limit) {
      throw const FormatException(
        'Bundle must be nonempty and no larger than 8 MiB.',
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (bytes.length + chunk.length > limit) {
        throw const FormatException('Bundle exceeds 8 MiB.');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  },
);

class PluginPackageSection extends ConsumerStatefulWidget {
  const PluginPackageSection({super.key});
  @override
  ConsumerState<PluginPackageSection> createState() =>
      _PluginPackageSectionState();
}

class _PluginPackageSectionState extends ConsumerState<PluginPackageSection> {
  final _url = TextEditingController();
  String _source = 'file';
  String? _error;
  bool _pending = false;
  bool _expanded = false;
  int _generation = 0;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _install() async {
    if (_pending) return;
    final generation = _generation;
    setState(() {
      _pending = true;
      _error = null;
    });
    try {
      String? bundle;
      if (_source == 'file') {
        bundle = await ref.read(pluginBundlePickerProvider)();
        if (bundle == null || !mounted || generation != _generation) return;
        PluginPackageService.validateBundle(bundle);
      } else {
        PluginPackageService.validateRemote(url: _url.text.trim());
      }
      if (!mounted || generation != _generation) return;
      final confirmed = await showConfirmDialog(
        context: context,
        title: 'Install trusted plugin?',
        message:
            'Install code only from a source you trust. Installation immediately enables this version, including reinstalling an identical disabled version. Other versions of the same ID are disabled. A digest alone does not prove publisher trust.',
        confirmText: 'Install and enable',
        destructive: false,
      );
      if (!confirmed || !mounted || generation != _generation) return;
      final notifier = ref.read(pluginPackagesProvider.notifier);
      if (bundle != null) {
        await notifier.install(bundle);
      } else {
        await notifier.installRemote(url: _url.text.trim());
      }
    } on FormatException catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error =
              'Could not read or install the bundle. Check input and refresh package state before retrying.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _pending = false);
      }
    }
  }

  Future<void> _change(PluginPackage package, {bool? enabled}) async {
    final generation = _generation;
    final deleting = enabled == null;
    if (deleting || enabled == false) {
      final confirmed = await showConfirmDialog(
        context: context,
        title:
            '${deleting ? 'Delete' : 'Disable'} ${package.id}@${package.version}?',
        message:
            'Rule references are not deleted. Pipelines using this plugin may fail on future requests. In-flight requests keep their pinned package snapshot.',
        confirmText: deleting ? 'Delete' : 'Disable',
      );
      if (!confirmed || !mounted || generation != _generation) return;
    }
    final notifier = ref.read(pluginPackagesProvider.notifier);
    if (deleting) {
      await notifier.delete(package);
    } else {
      await notifier.setEnabled(package, enabled);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionNotifierProvider.select(pluginConnectionIdentity), (
      old,
      next,
    ) {
      _generation++;
      _url.clear();
      setState(() {
        _error = null;
        _pending = false;
        _expanded = false;
      });
    });
    final state = ref.watch(pluginPackagesProvider);
    final blocked = state.busy || _pending || state.loading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Plugins', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          'Install only from sources you trust.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        if (state.loading) const LinearProgressIndicator(),
        if (state.capability == PackageCapability.supported) ...[
          _installerCard(
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'file',
                    label: Text('From file'),
                    icon: Icon(Icons.upload_file),
                  ),
                  ButtonSegment(
                    value: 'url',
                    label: Text('From URL'),
                    icon: Icon(Icons.link),
                  ),
                ],
                selected: {_source},
                onSelectionChanged: blocked
                    ? null
                    : (value) => setState(() {
                        _source = value.single;
                        _error = null;
                      }),
              ),
              const SizedBox(height: 12),
              if (_source == 'file') ...[
                const Text(
                  'Choose a JSON bundle produced by tresor plugin pack. Maximum 8 MiB; not a ZIP or server directory.',
                ),
                OutlinedButton.icon(
                  onPressed: blocked ? null : _install,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Choose file'),
                ),
              ] else ...[
                _urlField(blocked),
                FilledButton(
                  onPressed: blocked ? null : () => _install(),
                  child: const Text('Install plugin'),
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (!state.loading && state.packages.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No plugin installed'),
            ),
          if (state.packages.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 720) {
                  return Column(
                    children: state.packages
                        .map(
                          (p) => Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${p.id}@${p.version}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                      _toggle(p, blocked),
                                      const SizedBox(width: 8),
                                      StatusBadge(enabled: p.active),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  _description(p),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Tooltip(
                                        message: 'Delete ${p.id}@${p.version}',
                                        child: TextButton.icon(
                                          onPressed: blocked
                                              ? null
                                              : () => _change(p),
                                          icon: const Icon(
                                            Icons.delete_outlined,
                                            size: 18,
                                          ),
                                          label: Text(
                                            'Delete',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: blocked
                                                      ? null
                                                      : Theme.of(
                                                          context,
                                                        ).colorScheme.error,
                                                ),
                                          ),
                                          style: TextButton.styleFrom(
                                            foregroundColor: Theme.of(
                                              context,
                                            ).colorScheme.error,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                }
                return DataTable(
                  headingRowColor: WidgetStatePropertyAll(
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  headingRowHeight: 48,
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('Plugin')),
                    DataColumn(label: Text('Description')),
                    DataColumn(label: Text('Enabled')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: state.packages
                      .map(
                        (p) => DataRow(
                          cells: [
                            DataCell(
                              SizedBox(
                                width: constraints.maxWidth * .22,
                                child: Text(
                                  '${p.id}@${p.version}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w500),
                                ),
                              ),
                            ),
                            DataCell(
                              SizedBox(
                                width: constraints.maxWidth * .35,
                                child: _description(p),
                              ),
                            ),
                            DataCell(_toggle(p, blocked)),
                            DataCell(_delete(p, blocked)),
                          ],
                        ),
                      )
                      .toList(),
                  dataRowMinHeight: 64,
                  dataRowMaxHeight: 80,
                );
              },
            ),
        ],
        if (state.busy) const LinearProgressIndicator(),
        if (state.message != null) Text(state.message!),
        if (!state.loading &&
            (state.capability == PackageCapability.error ||
                state.capability == PackageCapability.unavailable))
          OutlinedButton(
            onPressed: blocked
                ? null
                : () => ref.read(pluginPackagesProvider.notifier).refresh(),
            child: const Text('Retry loading plugins'),
          ),
      ],
    );
  }

  Widget _urlField(bool blocked) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('HTTPS bundle URL', style: theme.textTheme.labelMedium),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.link, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _url,
                  enabled: !blocked,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                    hintText: 'https://example.com/plugin.bundle.json',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'Consolas',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _installerCard({required List<Widget> children}) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: _expanded,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      _expanded ? Icons.arrow_drop_down : Icons.arrow_right,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Install a plugin',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final child in children)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child:
                              child is ButtonStyleButton ||
                                  child is SegmentedButton<String>
                              ? Align(
                                  alignment: Alignment.centerLeft,
                                  child: child,
                                )
                              : child,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _description(PluginPackage p) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        p.description.isEmpty ? 'No description' : p.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      if (!p.compatible || !p.executable)
        Text(
          p.diagnostic ?? 'Unavailable: this cached version cannot execute.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
    ],
  );
  Widget _toggle(PluginPackage p, bool blocked) => Semantics(
    label: 'Enable ${p.id}@${p.version}',
    child: Switch(
      value: p.active,
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (!states.contains(WidgetState.disabled) &&
            states.contains(WidgetState.selected)) {
          return context.accent;
        }
        return null;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (!states.contains(WidgetState.disabled) &&
            states.contains(WidgetState.selected)) {
          return context.accent.withValues(alpha: 0.5);
        }
        return null;
      }),
      onChanged: blocked || (!p.active && (!p.compatible || !p.executable))
          ? null
          : (value) => _change(p, enabled: value),
    ),
  );
  Widget _delete(PluginPackage p, bool blocked) => IconButton(
    tooltip: 'Delete ${p.id}@${p.version}',
    onPressed: blocked ? null : () => _change(p),
    color: Theme.of(context).colorScheme.error,
    icon: const Icon(Icons.delete_outline),
  );
}

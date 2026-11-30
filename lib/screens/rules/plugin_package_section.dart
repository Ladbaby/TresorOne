import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../l10n/l10n.dart';
import '../../models/plugin_package.dart';
import '../../widgets/collapsible_section.dart';
import '../../widgets/status_badge.dart';
import '../../providers/connection_provider.dart';
import '../../providers/plugin_package_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../services/plugin_package_service.dart';
import '../../widgets/confirm_dialog.dart';
import '../../core/fonts.dart';

/// Injectable picker boundary; no filesystem path is sent to the daemon.
final pluginBundlePickerProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          // OS file-picker filter name; the platform dialog has no
          // MaterialApp context to localize from.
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

  /// The managed-plugins block starts collapsed: it is a reference, not the
  /// primary content. Mirrors the daemon's `hidden`-until-toggled `<details>`.
  bool _managedOpen = false;
  int _generation = 0;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _install() async {
    if (_pending) return;
    final l10n = context.l10n;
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
        title: l10n.pluginInstallConfirmTitle,
        message: l10n.pluginInstallConfirmMessage,
        confirmText: l10n.pluginInstallAndEnable,
        cancelText: l10n.actionCancel,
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
        setState(() => _error = l10n.pluginInstallFailed);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _pending = false);
      }
    }
  }

  Future<void> _change(PluginPackage package, {bool? enabled}) async {
    // A provider-managed package is not the user's to modify. The buttons are
    // already disabled, so this is the guard that keeps a future caller honest:
    // the daemon happily deletes the package and the provider profile breaks.
    if (package.isManaged) return;
    final l10n = context.l10n;
    final generation = _generation;
    final deleting = enabled == null;
    if (deleting || enabled == false) {
      final confirmed = await showConfirmDialog(
        context: context,
        title: deleting
            ? l10n.pluginDeleteConfirmTitle('${package.id}@${package.version}')
            : l10n.pluginDisableConfirmTitle(
                '${package.id}@${package.version}',
              ),
        message: l10n.pluginDisableConfirmMessage,
        confirmText: deleting ? l10n.actionDelete : l10n.pluginDisable,
        cancelText: l10n.actionCancel,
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
        _managedOpen = false;
      });
    });
    final state = ref.watch(pluginPackagesProvider);
    final blocked = state.busy || _pending || state.loading;
    // Provider-owned packages are not user plugins: their lifecycle belongs to
    // the provider profile that installed them. They appear as rows of the same
    // table, with the switch and delete controls disabled.
    final managed = state.packages.where((p) => p.isManaged).toList();
    final unmanaged = state.packages.where((p) => !p.isManaged).toList();
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.pluginSectionTitle,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          l10n.pluginInstallWarning,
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
                segments: [
                  ButtonSegment(
                    value: 'file',
                    label: Text(l10n.pluginFromFile),
                    icon: const Icon(Icons.upload_file),
                  ),
                  ButtonSegment(
                    value: 'url',
                    label: Text(l10n.pluginFromUrl),
                    icon: const Icon(Icons.link),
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
                Text(l10n.pluginBundleHint),
                OutlinedButton.icon(
                  onPressed: blocked ? null : _install,
                  icon: const Icon(Icons.folder_open),
                  label: Text(l10n.pluginChooseFile),
                ),
              ] else ...[
                _urlField(blocked),
                FilledButton(
                  onPressed: blocked ? null : () => _install(),
                  child: Text(l10n.pluginInstall),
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
          if (unmanaged.isEmpty && !state.loading)
            Padding(
              padding: const EdgeInsets.all(16),
              // Mirrors the daemon web UI: naming the managed plugins explains
              // why this table is empty without a second contradicting message.
              child: Text(
                managed.isEmpty
                    ? l10n.pluginNoneInstalled
                    : l10n.pluginOnlyManagedInstalled,
              ),
            ),
          if (unmanaged.isNotEmpty) _packageTable(unmanaged, blocked),
        ],
        if (managed.isNotEmpty) ...[
          const SizedBox(height: 24),
          _managedPluginsBlock(managed, blocked),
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
            child: Text(l10n.pluginRetryLoading),
          ),
      ],
    );
  }

  /// The plugin table. One renderer for both the user's plugins and the
  /// provider-managed ones, exactly like the daemon's `packageRow`: same
  /// columns, same behaviour, only the source of the rows differs.
  Widget _packageTable(List<PluginPackage> packages, bool blocked) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            children: packages.map((p) => _packageCard(p, blocked)).toList(),
          );
        }
        return DataTable(
          headingRowColor: WidgetStatePropertyAll(
            Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          headingRowHeight: 48,
          columnSpacing: 16,
          columns: [
            DataColumn(label: Text(context.l10n.pluginColumnPlugin)),
            DataColumn(label: Text(context.l10n.pluginColumnDescription)),
            DataColumn(label: Text(context.l10n.pluginColumnEnabled)),
            DataColumn(label: Text(context.l10n.ruleColumnActions)),
          ],
          rows: packages
              .map(
                (p) => DataRow(
                  cells: [
                    DataCell(
                      SizedBox(
                        width: constraints.maxWidth * .22,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.id}@${p.version}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w500),
                            ),
                            if (p.isManaged) _managedBy(p),
                          ],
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
    );
  }

  /// Phone-width rendering of one package row; same content as a table row.
  Widget _packageCard(PluginPackage p, bool blocked) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.id}@${p.version}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (p.isManaged) _managedBy(p),
                    ],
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
                  message: p.isManaged
                      ? context.l10n.pluginManagedTooltip
                      : context.l10n.pluginDeleteTooltip(
                          '${p.id}@${p.version}',
                        ),
                  child: TextButton.icon(
                    onPressed: _inert(p, blocked) ? null : () => _change(p),
                    icon: const Icon(Icons.delete_outlined, size: 18),
                    label: Text(
                      context.l10n.actionDelete,
                      // An inert row must not paint its label like a live
                      // destructive action; the inner Text style would otherwise
                      // win over the disabled button colour.
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _inert(p, blocked)
                            ? null
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "via (owner)" under the plugin name, the way the daemon labels a managed
  /// row. `/api/plugins` does not filter these out, so the client has to say why
  /// a package the user never installed has no working controls.
  Widget _managedBy(PluginPackage p) => Text(
    context.l10n.pluginManagedVia(p.managedBy.join(', ')),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  /// The daemon's collapsible "Tresor managed plugins", rendered with the very
  /// same table as the user's plugins — inside an ADVANCED block so they read as
  /// "not yours to add to a rule". Mirrors `renderManagedPackages`.
  Widget _managedPluginsBlock(List<PluginPackage> managed, bool blocked) {
    return CollapsibleSection(
      label: context.l10n.pluginManagedSectionTitle(managed.length),
      open: _managedOpen,
      onToggle: () => setState(() => _managedOpen = !_managedOpen),
      children: [
        Text(
          context.l10n.pluginManagedSectionWarning,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        _packageTable(managed, blocked),
      ],
    );
  }

  Widget _urlField(bool blocked) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.pluginBundleUrlLabel,
          style: theme.textTheme.labelMedium,
        ),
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
                    fontFamily: monoFontFamily,
                    fontFamilyFallback: kMonoFontFamilyFallback,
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
                      context.l10n.pluginInstallSectionTitle,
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
        p.description.isEmpty
            ? context.l10n.pluginNoDescription
            : p.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      if (!p.compatible || !p.executable)
        Text(
          p.diagnostic ?? context.l10n.pluginCachedUnusable,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      // The owning provider is shown once, next to the package name, the way the
      // daemon renders it (`via <owner>` in the identity cell), not repeated here.
    ],
  );

  /// A provider owns a managed package's lifecycle, so neither its switch nor its
  /// delete button may do anything. Decided in one place because the phone layout
  /// once shipped without the guard and the daemon honoured the delete.
  bool _inert(PluginPackage p, bool blocked) => blocked || p.isManaged;

  Widget _toggle(PluginPackage p, bool blocked) {
    // The daemon explains an inert switch; without the hint a managed row reads
    // as a broken control rather than a deliberate one.
    final switch_ = Semantics(
      label: context.l10n.pluginEnableSemantics('${p.id}@${p.version}'),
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
        onChanged:
            _inert(p, blocked) ||
                (!p.active && (!p.compatible || !p.executable))
            ? null
            : (value) => _change(p, enabled: value),
      ),
    );
    if (!p.isManaged) return switch_;
    return Tooltip(
      message: context.l10n.pluginManagedSwitchTooltip,
      child: switch_,
    );
  }

  Widget _delete(PluginPackage p, bool blocked) => IconButton(
    // A greyed-out button with no reason reads as a bug, so a managed row
    // explains itself instead of offering a tooltip the daemon would honour.
    tooltip: p.isManaged
        ? context.l10n.pluginManagedTooltip
        : context.l10n.pluginDeleteTooltip('${p.id}@${p.version}'),
    onPressed: _inert(p, blocked) ? null : () => _change(p),
    color: Theme.of(context).colorScheme.error,
    icon: const Icon(Icons.delete_outline),
  );
}

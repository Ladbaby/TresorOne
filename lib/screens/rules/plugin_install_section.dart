import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fonts.dart';
import '../../l10n/l10n.dart';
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

/// "Install a plugin": the manual file/URL installer, collapsed until opened.
///
/// It sits at the bottom of the Rules tab, below the Discover section: adding
/// an official plugin is the common path, and this card is for a bundle you
/// already have (or an HTTPS URL from somewhere else).
class PluginInstallSection extends ConsumerStatefulWidget {
  const PluginInstallSection({super.key});

  @override
  ConsumerState<PluginInstallSection> createState() =>
      _PluginInstallSectionState();
}

class _PluginInstallSectionState extends ConsumerState<PluginInstallSection> {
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
    if (state.capability != PackageCapability.supported) {
      return const SizedBox.shrink();
    }
    final blocked = state.busy || _pending || state.loading;
    final l10n = context.l10n;
    return _installerCard(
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
}

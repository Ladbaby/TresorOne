import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/external_link.dart';
import '../../core/fonts.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/catalog.dart';
import '../../providers/mcp_servers_provider.dart';
import '../../services/mcp/mcp_targets.dart';
import '../../widgets/agent_toggle_chip.dart';

/// What the user gave a catalog server's dialog: its values and the agents to
/// write it into. Null from [showMcpCatalogInstallDialog] means cancelled.
class McpCatalogInstallRequest {
  final Map<String, String> values;
  final List<String> targetIds;

  const McpCatalogInstallRequest({
    required this.values,
    required this.targetIds,
  });
}

/// Asks for the values a catalog server needs before it can be added.
///
/// The port of magpie's `serverSheet`: one field per input, masked when it is
/// secret, and the agent chips pre-ticked for every agent here that can be
/// given the server. Adding it to the library and confirming the write is the
/// caller's job, so the preview the user sees lists the paths this dialog's
/// answer will touch.
Future<McpCatalogInstallRequest?> showMcpCatalogInstallDialog(
  BuildContext context,
  WidgetRef ref,
  McpCatalogServer server,
) {
  return showDialog<McpCatalogInstallRequest>(
    context: context,
    builder: (context) => _McpCatalogInstallDialog(server: server),
  );
}

class _McpCatalogInstallDialog extends ConsumerStatefulWidget {
  final McpCatalogServer server;

  const _McpCatalogInstallDialog({required this.server});

  @override
  ConsumerState<_McpCatalogInstallDialog> createState() =>
      _McpCatalogInstallDialogState();
}

class _McpCatalogInstallDialogState
    extends ConsumerState<_McpCatalogInstallDialog> {
  late final Map<String, TextEditingController> _fields;
  late final Set<String> _agents;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fields = {
      for (final input in widget.server.inputs)
        input.key: TextEditingController(),
    };
    final overview = ref.read(mcpServersViewProvider).valueOrNull;
    final server = widget.server;
    _agents = {
      for (final target in overview?.availableTargets ?? const <McpTarget>[])
        if (_reaches(target, server)) target.id,
    };
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _reaches(McpTarget target, McpCatalogServer server) {
    final remote = server.isRemote;
    if (remote && target.noRemote) return false;
    return true;
  }

  void _submit() {
    final l10n = context.l10n;
    final server = widget.server;
    final values = <String, String>{};
    for (final input in server.inputs) {
      final value = (_fields[input.key]?.text ?? '').trim();
      if (value.isEmpty && input.required) {
        setState(
          () => _error = l10n.settingsMcpServersDiscoverNeeded(input.label),
        );
        return;
      }
      if (value.isNotEmpty) values[input.key] = value;
    }
    Navigator.of(context).pop(
      McpCatalogInstallRequest(values: values, targetIds: _agents.toList()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final server = widget.server;
    final title = server.title.isEmpty ? server.name : server.title;
    final mono = monoFontFamilyFor(theme.platform);
    final overview = ref.watch(mcpServersViewProvider).valueOrNull;
    final targets = [
      for (final t in overview?.availableTargets ?? const <McpTarget>[])
        if (_reaches(t, server)) t,
    ];

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                server.display,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: mono,
                ),
              ),
              if (server.publisher.isNotEmpty ||
                  server.homepage.isNotEmpty) ...[
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    if (server.publisher.isNotEmpty)
                      Text(
                        server.publisher,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (server.homepage.isNotEmpty)
                      InkWell(
                        onTap: () => openExternalLink(ref, server.homepage),
                        borderRadius: BorderRadius.circular(4),
                        child: Text(
                          l10n.settingsMcpServersDiscoverHomepage,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              for (final input in server.inputs) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _fields[input.key],
                  obscureText: input.secret,
                  decoration: InputDecoration(
                    labelText: input.required
                        ? input.label
                        : l10n.settingsMcpServersDiscoverOptional(input.label),
                    helperText: _helper(l10n, input),
                    helperMaxLines: 3,
                    hintText: input.placeholder.isEmpty
                        ? null
                        : input.placeholder,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (targets.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.settingsMcpServersAgentsSection,
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final target in targets)
                      AgentToggleChip(
                        label: target.displayName,
                        iconSlug: target.iconSlug,
                        selected: _agents.contains(target.id),
                        onTap: () => setState(() {
                          if (!_agents.remove(target.id)) {
                            _agents.add(target.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(l10n.settingsMcpServersDiscoverAddToLibrary),
        ),
      ],
    );
  }

  /// Where the value goes, in words, under the field.
  String _helper(AppLocalizations l10n, McpCatalogInput input) {
    final where = switch (input.where) {
      'header' => l10n.settingsMcpServersDiscoverSentAsHeader(input.key),
      'env' => l10n.settingsMcpServersDiscoverSetAsEnv(input.key),
      _ => l10n.settingsMcpServersDiscoverAsArgument(input.label),
    };
    if (input.description.isEmpty) return where;
    return '$where · ${input.description}';
  }
}

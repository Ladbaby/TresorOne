import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform.dart';
import '../../l10n/l10n.dart';
import '../../models/mcp_server.dart';
import '../../models/skill.dart' show SkillOperationLine;
import '../../providers/mcp_servers_provider.dart';
import '../../services/mcp/mcp_config_writer.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/diff_preview_dialog.dart';

/// Opens the dialog for a new MCP server.
///
/// Returns the outcome tag (`ok`, `nameTaken`, …) or null when cancelled.
Future<String?> showCreateMcpServerDialog(
  BuildContext context,
  WidgetRef ref,
  List<String> targetIds,
) {
  return showDialog<String>(
    context: context,
    builder: (context) => _McpServerDialog(targetIds: targetIds),
  );
}

/// Opens the dialog for editing [server].
Future<String?> showEditMcpServerDialog(
  BuildContext context,
  WidgetRef ref,
  McpServer server,
) {
  return showDialog<String>(
    context: context,
    builder: (context) =>
        _McpServerDialog(existing: server, targetIds: server.agents),
  );
}

class _McpServerDialog extends ConsumerStatefulWidget {
  final McpServer? existing;

  /// Agents ticked when the dialog opens.
  final List<String> targetIds;

  const _McpServerDialog({this.existing, this.targetIds = const []});

  @override
  ConsumerState<_McpServerDialog> createState() => _McpServerDialogState();
}

class _McpServerDialogState extends ConsumerState<_McpServerDialog> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late final TextEditingController _command;
  late final TextEditingController _args;
  late final TextEditingController _url;
  late McpTransport _transport;
  late Set<String> _agents;

  /// Key/value rows for env (stdio) or headers (remote).
  late List<(TextEditingController, TextEditingController)> _pairs;

  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _name = TextEditingController(text: s?.name ?? '');
    _note = TextEditingController(text: s?.note ?? '');
    _command = TextEditingController(text: s?.command ?? '');
    _args = TextEditingController(text: (s?.args ?? const []).join('\n'));
    _url = TextEditingController(text: s?.url ?? '');
    _transport = s?.transport ?? McpTransport.stdio;
    _agents = {...widget.targetIds};
    final map = _transport == McpTransport.stdio
        ? (s?.env ?? const {})
        : (s?.headers ?? const {});
    _pairs = [
      for (final e in map.entries)
        (
          TextEditingController(text: e.key),
          TextEditingController(text: e.value),
        ),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _command.dispose();
    _args.dispose();
    _url.dispose();
    for (final (k, v) in _pairs) {
      k.dispose();
      v.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _pairsMap {
    final out = <String, String>{};
    for (final (k, v) in _pairs) {
      final key = k.text.trim();
      if (key.isEmpty) continue;
      out[key] = v.text;
    }
    return out;
  }

  Future<void> _save() async {
    if (_busy) return;
    final l10n = context.l10n;
    final notifier = ref.read(mcpServersViewProvider.notifier);
    final existing = widget.existing;
    final args = [
      for (final line in _args.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final pairMap = _pairsMap;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (!await _confirmPreview(args, pairMap)) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final tag = existing == null
        ? await notifier.createServer(
            name: _name.text,
            transport: _transport,
            command: _command.text,
            args: args,
            env: _transport == McpTransport.stdio
                ? _pairsMap
                : const <String, String>{},
            url: _url.text,
            headers: _transport == McpTransport.stdio
                ? const <String, String>{}
                : _pairsMap,
            note: _note.text,
            targetIds: _agents.toList(),
          )
        : await notifier.updateServer(
            oldName: existing.name,
            name: _name.text,
            transport: _transport,
            command: _command.text,
            args: args,
            env: _transport == McpTransport.stdio
                ? _pairsMap
                : const <String, String>{},
            url: _url.text,
            headers: _transport == McpTransport.stdio
                ? const <String, String>{}
                : _pairsMap,
            note: _note.text,
            targetIds: _agents.toList(),
          );
    if (!mounted) return;
    if (tag == 'ok') {
      Navigator.of(context).pop(tag);
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (tag) {
        'nameTaken' => l10n.settingsMcpServersNameTaken,
        'nameEmpty' || 'nameBad' => l10n.settingsMcpServersNameBad,
        'commandEmpty' => l10n.settingsMcpServersCommandEmpty,
        'urlBad' => l10n.settingsMcpServersUrlBad,
        'noteLong' => l10n.settingsMcpServersNoteTooLong,
        _ => l10n.settingsMcpServersOpFailed(tag),
      };
    });
  }

  /// Confirms and deletes an existing server, from the dialog the user is
  /// already in: every write to an agent's config goes through a dialog.
  Future<void> _remove() async {
    final existing = widget.existing;
    if (existing == null || _busy) return;
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context: context,
      title: l10n.settingsMcpServersDeleteTitle(existing.name),
      message: l10n.settingsMcpServersDeleteBody(existing.agents.length),
      confirmText: l10n.actionDelete,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await ref.read(mcpServersViewProvider.notifier).deleteServer(existing.name);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  /// Shows the files this save would touch and asks before touching them.
  ///
  /// The preview is built from the service's own plan, so it lists exactly the
  /// paths the write will use — and skips nothing: a save with no agent ticked
  /// changes only the library, which needs no confirmation.
  Future<bool> _confirmPreview(
    List<String> args,
    Map<String, String> pairMap,
  ) async {
    final notifier = ref.read(mcpServersViewProvider.notifier);
    final existing = widget.existing;
    final stdio = _transport == McpTransport.stdio;
    final planned = await notifier.planForEdit(
      oldName: existing?.name,
      name: _name.text,
      transport: _transport,
      command: _command.text,
      args: args,
      env: stdio ? pairMap : const {},
      url: _url.text,
      headers: stdio ? const {} : pairMap,
      note: _note.text,
      targetIds: _agents.toList(),
    );
    if (planned.isEmpty) return true;
    if (!mounted) return false;
    final l10n = context.l10n;
    return showOperationPreviewDialog(
      context,
      title: l10n.settingsMcpServersConfirmWrite,
      lines: [
        for (final w in planned)
          SkillOperationLine(
            path: toNativePath(w.path),
            description: w.removes
                ? l10n.settingsMcpServersWillRemove(w.serverName)
                : l10n.settingsMcpServersWillWrite(w.serverName),
            creates: w.creates,
          ),
      ],
    );
  }

  Future<void> _copyConfig() async {
    final server = widget.existing;
    if (server == null) return;
    await Clipboard.setData(ClipboardData(text: mcpEntryJson(server)));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(context.l10n.settingsMcpServersCopied)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final existing = widget.existing;
    final view = ref.watch(mcpServersViewProvider).valueOrNull;
    final targets = view?.availableTargets ?? const [];
    final stdio = _transport == McpTransport.stdio;

    return AlertDialog(
      title: Text(
        existing == null
            ? l10n.settingsMcpServersNewTitle
            : l10n.settingsMcpServersEditTitle(existing.name),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                enabled: alreadySaved(existing),
                decoration: InputDecoration(
                  labelText: l10n.settingsMcpServersNameLabel,
                  hintText: l10n.settingsMcpServersNameHint,
                  helperText: l10n.settingsMcpServersNameHelper,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: maxMcpNoteLength,
                decoration: InputDecoration(
                  labelText: l10n.settingsMcpServersNoteLabel,
                  helperText: l10n.settingsMcpServersNoteHelper,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.settingsMcpServersRunsAs,
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              SegmentedButton<McpTransport>(
                segments: [
                  ButtonSegment(
                    value: McpTransport.stdio,
                    label: Text(l10n.settingsMcpServersTransportStdio),
                  ),
                  ButtonSegment(
                    value: McpTransport.http,
                    label: Text(l10n.settingsMcpServersTransportHttp),
                  ),
                  ButtonSegment(
                    value: McpTransport.sse,
                    label: Text(l10n.settingsMcpServersTransportSse),
                  ),
                ],
                selected: {_transport},
                onSelectionChanged: (set) => setState(() {
                  _transport = set.first;
                  // Switching transports swaps which pairs the rows hold.
                  for (final (k, v) in _pairs) {
                    k.dispose();
                    v.dispose();
                  }
                  _pairs = const [];
                }),
              ),
              const SizedBox(height: 12),
              if (stdio) ...[
                TextField(
                  controller: _command,
                  decoration: InputDecoration(
                    labelText: l10n.settingsMcpServersCommandLabel,
                    hintText: l10n.settingsMcpServersCommandHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _args,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: l10n.settingsMcpServersArgsLabel,
                    helperText: l10n.settingsMcpServersArgsHelper,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _PairsEditor(
                  label: l10n.settingsMcpServersEnvLabel,
                  pairs: _pairs,
                  onChanged: () => setState(() {}),
                ),
              ] else ...[
                TextField(
                  controller: _url,
                  decoration: InputDecoration(
                    labelText: l10n.settingsMcpServersUrlLabel,
                    hintText: l10n.settingsMcpServersUrlHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _PairsEditor(
                  label: l10n.settingsMcpServersHeadersLabel,
                  pairs: _pairs,
                  onChanged: () => setState(() {}),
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
                      FilterChip(
                        label: Text(target.displayName),
                        selected: _agents.contains(target.id),
                        onSelected: (on) => setState(() {
                          if (on) {
                            _agents.add(target.id);
                          } else {
                            _agents.remove(target.id);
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
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (existing != null)
          TextButton(
            onPressed: _busy ? null : _copyConfig,
            child: Text(l10n.settingsMcpServersCopyConfig),
          ),
        if (existing != null)
          TextButton(
            onPressed: _busy ? null : _remove,
            child: Text(l10n.settingsMcpServersRemove),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
            _busy ? l10n.settingsMcpServersSaving : l10n.settingsMcpServersSave,
          ),
        ),
      ],
    );
  }

  /// Whether the name is already fixed (an existing server keeps its name).
  bool alreadySaved(McpServer? existing) => true;
}

/// Key/value row editor for env vars and headers.
class _PairsEditor extends StatefulWidget {
  final String label;
  final List<(TextEditingController, TextEditingController)> pairs;
  final VoidCallback onChanged;

  const _PairsEditor({
    required this.label,
    required this.pairs,
    required this.onChanged,
  });

  @override
  State<_PairsEditor> createState() => _PairsEditorState();
}

class _PairsEditorState extends State<_PairsEditor> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () {
                widget.pairs.add((
                  TextEditingController(),
                  TextEditingController(),
                ));
                setState(() {});
                widget.onChanged();
              },
              icon: const Icon(Icons.add, size: 16),
              label: Text(l10n.settingsMcpServersPairsAdd),
            ),
          ],
        ),
        for (var i = 0; i < widget.pairs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: widget.pairs[i].$1,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.settingsMcpServersPairsKey,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: widget.pairs[i].$2,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.settingsMcpServersPairsValue,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    final pair = widget.pairs.removeAt(i);
                    pair.$1.dispose();
                    pair.$2.dispose();
                    setState(() {});
                    widget.onChanged();
                  },
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

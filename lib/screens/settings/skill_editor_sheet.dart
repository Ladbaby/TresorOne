import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fonts.dart';
import '../../core/platform.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/client_profile.dart';
import '../../models/skill.dart';
import '../../providers/skills_provider.dart';
import '../../services/client_profiles/client_adapter.dart' show FilePreview;
import '../../services/skills/skill_markdown.dart';
import '../../services/skills/skills_service.dart' show SkillFileText;
import '../../services/skills/skill_targets.dart';
import '../../widgets/agent_toggle_chip.dart';
import '../../widgets/diff_preview_dialog.dart';
import '../../widgets/inspect_markdown.dart';

/// The create dialog: a name, a description, and the agents to hand it to.
///
/// Mirrors magpie's "New skill" dialog, which is deliberately three fields —
/// everything else about a skill is its SKILL.md, which opens right after.
Future<void> showCreateSkillDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    builder: (context) => _CreateSkillDialog(),
  );
}

class _CreateSkillDialog extends ConsumerStatefulWidget {
  @override
  ConsumerState<_CreateSkillDialog> createState() => _CreateSkillDialogState();
}

class _CreateSkillDialogState extends ConsumerState<_CreateSkillDialog> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _ticked = <String>{};
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final description = _desc.text.trim();
    final view = ref.read(skillsViewProvider).valueOrNull;
    final existing = [for (final s in view?.skills ?? const <Skill>[]) s.name];

    final bad = checkSkillName(name);
    if (bad != null) {
      setState(() => _error = _nameError(l10n, name, bad));
      return;
    }
    if (checkSkillNameCollision(name, existing) != null) {
      setState(() => _error = l10n.settingsSkillsNameTaken(name));
      return;
    }
    if (description.isEmpty) {
      setState(() => _error = l10n.settingsSkillsDescRequired);
      return;
    }
    if (description.runes.length > maxSkillDescriptionLength) {
      setState(() => _error = l10n.settingsSkillsDescTooLong);
      return;
    }

    setState(() => _error = null);
    final tag = await ref
        .read(skillsViewProvider.notifier)
        .create(
          name: name,
          description: description,
          targetIds: _ticked.toList(),
        );
    if (!mounted) return;
    if (tag != 'ok') {
      setState(() => _error = _nameError(l10n, name, tag));
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final view = ref.watch(skillsViewProvider).valueOrNull;
    final targets = view?.availableTargets ?? const <SkillTarget>[];

    return AlertDialog(
      title: Text(l10n.settingsSkillsNewTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: maxSkillNameLength,
                decoration: InputDecoration(
                  labelText: l10n.settingsSkillsNameLabel,
                  hintText: l10n.settingsSkillsNameHint,
                  helperText: l10n.settingsSkillsNameHelper,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _desc,
                maxLines: 4,
                maxLength: maxSkillDescriptionLength,
                decoration: InputDecoration(
                  labelText: l10n.settingsSkillsDescLabel,
                  hintText: l10n.settingsSkillsDescHint,
                  helperText: l10n.settingsSkillsDescHelper,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (targets.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.settingsSkillsAgentsSection,
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final target in targets)
                      AgentToggleChip(
                        label: target.isShared
                            ? l10n.settingsSkillsSharedTarget
                            : target.displayName,
                        iconSlug: target.iconSlug,
                        selected: _ticked.contains(target.id),
                        onTap: () => setState(() {
                          if (!_ticked.add(target.id)) {
                            _ticked.remove(target.id);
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
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _create,
          child: Text(l10n.settingsSkillsCreate),
        ),
      ],
    );
  }
}

String _nameError(AppLocalizations l10n, String name, String kind) =>
    switch (kind) {
      'taken' => l10n.settingsSkillsNameTaken(name),
      'reserved' => l10n.settingsSkillsNameReserved(name),
      'descEmpty' => l10n.settingsSkillsDescRequired,
      'descTooLong' => l10n.settingsSkillsDescTooLong,
      _ => l10n.settingsSkillsNameBad,
    };

/// The skill reader: its `SKILL.md` rendered, and an editor one tap away.
///
/// The front matter is stripped for the renderer and shown separately — a raw
/// `---` renders as a horizontal rule and the YAML as prose — but the editor
/// always works on the whole file, front matter included.
Future<void> showSkillReaderSheet(
  BuildContext context,
  WidgetRef ref,
  Skill skill,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _SkillReaderSheet(skill: skill),
  );
}

class _SkillReaderSheet extends ConsumerStatefulWidget {
  final Skill skill;

  const _SkillReaderSheet({required this.skill});

  @override
  ConsumerState<_SkillReaderSheet> createState() => _SkillReaderSheetState();
}

class _SkillReaderSheetState extends ConsumerState<_SkillReaderSheet> {
  late Future<SkillFileText> _file;
  bool _editing = false;
  final _controller = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _file = ref
        .read(skillsServiceProvider)
        .readFile(widget.skill.name, 'SKILL.md');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(String original) async {
    final l10n = context.l10n;
    final text = _controller.text;
    if (text == original) return;
    final preview = FilePreview(
      file: ClientFile(
        // `yamlTop` is the one format the preview path treats as a plain
        // line editor with no whole-document parse check, which is exactly
        // right for markdown — do not "fix" this to json.
        path: toNativePath('${widget.skill.dir}/SKILL.md'),
        format: ConfigFileFormat.yamlTop,
        role: 'skill',
      ),
      before: original,
      after: text,
    );
    final confirmed = await showDiffPreviewDialog(
      context,
      title: l10n.settingsSkillsEdit,
      previews: [preview],
    );
    if (!confirmed || !mounted) return;
    await ref
        .read(skillsViewProvider.notifier)
        .writeSkillFile(widget.skill.name, text);
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (context, scrollController) => FutureBuilder<SkillFileText>(
        future: _file,
        builder: (context, snapshot) {
          final file = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              file == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (file.tooLarge) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.settingsSkillsFileTooLarge),
            );
          }
          if (!_loaded) {
            _controller.text = file.text;
            _loaded = true;
          }
          final body = skillBody(file.text);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.skill.name,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            toNativePath('${widget.skill.dir}/SKILL.md'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFamily: monoFontFamilyFor(theme.platform),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _editing = !_editing),
                      child: Text(
                        _editing
                            ? l10n.settingsSkillsRead
                            : l10n.settingsSkillsEdit,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _editing ? () => _save(file.text) : null,
                      child: Text(l10n.settingsSkillsConfirmWrite),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _editing
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: TextField(
                          controller: _controller,
                          maxLines: null,
                          expands: true,
                          style: TextStyle(
                            fontFamily: monoFontFamilyFor(theme.platform),
                            fontSize: 13,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(20),
                        child: InspectMarkdown(data: body),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

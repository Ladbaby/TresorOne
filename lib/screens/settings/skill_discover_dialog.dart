import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/external_link.dart';
import '../../core/fonts.dart';
import '../../l10n/l10n.dart';
import '../../models/catalog.dart';
import '../../providers/skills_provider.dart';
import '../../services/catalog/skills_sh.dart';
import '../../services/skills/skill_targets.dart';
import '../../widgets/agent_toggle_chip.dart';

/// Opens the sheet for a catalog skill.
///
/// Returns the agent ids the user picked, or null when cancelled. The install
/// itself is the caller's job, so the preview of what it writes comes after
/// this sheet closes.
Future<List<String>?> showSkillDiscoverDialog(
  BuildContext context,
  SkillsCatalogEntry entry,
) {
  return showDialog<List<String>>(
    context: context,
    builder: (context) => _SkillDiscoverDialog(entry: entry),
  );
}

class _SkillDiscoverDialog extends ConsumerStatefulWidget {
  final SkillsCatalogEntry entry;

  const _SkillDiscoverDialog({required this.entry});

  @override
  ConsumerState<_SkillDiscoverDialog> createState() =>
      _SkillDiscoverDialogState();
}

class _SkillDiscoverDialogState extends ConsumerState<_SkillDiscoverDialog> {
  /// Agents ticked when the sheet opens: every one here that can be given a
  /// skill, as magpie's sheet starts.
  late Set<String> _agents;

  @override
  void initState() {
    super.initState();
    final view = ref.read(skillsViewProvider).valueOrNull;
    _agents = {
      for (final t in view?.availableTargets ?? const <SkillTarget>[]) t.id,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entry = widget.entry;
    final view = ref.watch(skillsViewProvider).valueOrNull;
    final targets = view?.availableTargets ?? const <SkillTarget>[];
    final mono = monoFontFamilyFor(theme.platform);
    final page = '$skillsShUrl/${entry.source}/${entry.skillId}';
    final repo = 'https://github.com/${entry.source}';

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  entry.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (entry.official) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: l10n.settingsSkillsDiscoverOfficialTooltip,
                  child: Icon(
                    Icons.verified_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(
                entry.source,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: mono,
                ),
              ),
              if (entry.installs > 0)
                Text(
                  l10n.settingsSkillsDiscoverInstalls(_grouped(entry.installs)),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (entry.description.isNotEmpty)
                Text(
                  entry.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _LinkButton(
                    label: 'skills.sh',
                    url: page,
                    icon: Icons.open_in_new,
                  ),
                  const SizedBox(width: 8),
                  _LinkButton(
                    label: 'github.com/${entry.source}',
                    url: repo,
                    icon: Icons.code,
                  ),
                ],
              ),
              if (targets.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.settingsSkillsDiscoverSheetAgents,
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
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
                        selected: _agents.contains(target.id),
                        onTap: () => setState(() {
                          if (!_agents.remove(target.id)) {
                            _agents.add(target.id);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.settingsSkillsDiscoverSheetAgentsHint,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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
          onPressed: () => Navigator.of(context).pop(_agents.toList()),
          child: Text(l10n.settingsSkillsDiscoverAddToLibrary),
        ),
      ],
    );
  }
}

/// An underlined link that opens [url] in the browser.
class _LinkButton extends ConsumerWidget {
  final String label;
  final String url;
  final IconData icon;

  const _LinkButton({
    required this.label,
    required this.url,
    required this.icon,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.primary;
    return InkWell(
      onTap: () => openExternalLink(ref, url),
      borderRadius: BorderRadius.circular(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: ink,
              decoration: TextDecoration.underline,
            ),
          ),
          const SizedBox(width: 3),
          Icon(icon, size: 13, color: ink),
        ],
      ),
    );
  }
}

String _grouped(int n) {
  final s = '$n';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

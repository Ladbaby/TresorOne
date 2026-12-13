import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/client_profiles/client_adapter.dart';
import '../utils/text_diff.dart';

/// Shows the exact before/after text for every file an apply would touch, and
/// returns true only when the user confirms.
///
/// Nothing is ever written without passing through here: a config edit is
/// invisible in the app, so the diff *is* the confirmation UI.
Future<bool> showDiffPreviewDialog(
  BuildContext context, {
  required String title,
  required List<FilePreview> previews,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _DiffPreviewDialog(title: title, previews: previews),
  );
  return confirmed ?? false;
}

class _DiffPreviewDialog extends StatelessWidget {
  final String title;
  final List<FilePreview> previews;

  const _DiffPreviewDialog({required this.title, required this.previews});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final changed = previews.where((p) => p.hasChanges).toList();

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 760,
        height: 520,
        child: changed.isEmpty
            ? Center(child: Text(l10n.settingsClientProfilesNoChanges))
            : ListView.separated(
                itemCount: changed.length,
                separatorBuilder: (_, _) => const SizedBox(height: 20),
                itemBuilder: (context, index) =>
                    _FileDiff(preview: changed[index]),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: changed.isEmpty
              ? null
              : () => Navigator.of(context).pop(true),
          child: Text(l10n.settingsClientProfilesConfirmWrite),
        ),
      ],
    );
  }
}

class _FileDiff extends StatelessWidget {
  final FilePreview preview;

  const _FileDiff({required this.preview});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      height: 1.45,
    );
    final diff = computeTextDiff(preview.before, preview.after);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SelectableText(
                preview.file.path,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (preview.creates)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  l10n.settingsClientProfilesWillCreate,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: diff.tooLarge
              ? Text(
                  l10n.settingsClientProfilesDiffTooLarge,
                  style: theme.textTheme.bodySmall,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final hunk in diff.hunks) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          hunk.header,
                          style: mono?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (final line in hunk.lines)
                        _Line(line: line, style: mono),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  final DiffLine line;
  final TextStyle? style;

  const _Line({required this.line, required this.style});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = line.isAdded
        ? scheme.primary
        : line.isRemoved
        ? scheme.error
        : scheme.onSurfaceVariant;

    return ColoredBox(
      color: line.isAdded
          ? scheme.primary.withValues(alpha: 0.10)
          : line.isRemoved
          ? scheme.error.withValues(alpha: 0.10)
          : Colors.transparent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 16,
            child: Text(line.kind, style: style?.copyWith(color: color)),
          ),
          Expanded(
            child: SelectableText(
              line.text,
              style: style?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

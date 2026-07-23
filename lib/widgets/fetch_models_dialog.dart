import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/downstream.dart';
import '../providers/downstream_provider.dart';
import 'model_icon.dart';

/// Modal picker that mirrors the Go reference's "Fetch Models from
/// Provider" popup.
///
/// The server's POST /api/downstreams/{id}/fetch-models returns a list
/// of model IDs the provider offers, but does NOT auto-persist them.
/// This dialog lets the user pick which to commit. Each row's `+ Add`
/// fires a separate `POST /api/downstreams/{id}/models` (via
/// [Downstreams.addModelId]) and flips to a disabled "Added" state on
/// success. The chip list in the detail pane updates automatically
/// because the provider re-fetches the canonical downstream list.
class FetchModelsDialog extends ConsumerStatefulWidget {
  /// The downstream we're adding models to. Used both for the per-row
  /// commit and to seed the "already added" filter (rows already on
  /// the downstream start as "Added" so the user can't double-add).
  final Downstream downstream;

  /// Model IDs returned by the server.
  final List<String> modelIds;

  const FetchModelsDialog({
    required this.downstream,
    required this.modelIds,
    super.key,
  });

  @override
  ConsumerState<FetchModelsDialog> createState() => _FetchModelsDialogState();
}

class _FetchModelsDialogState extends ConsumerState<FetchModelsDialog> {
  /// Tracks which IDs have been successfully added in this session.
  /// Initialised with whatever was already on the downstream so the
  /// user sees them as "Added" without firing another POST.
  late final Set<String> _added;

  /// IDs currently mid-commit (so the row shows a spinner and the
  /// button is disabled while the request is in flight).
  final Set<String> _busy = {};

  /// IDs whose add failed. Cleared on retry.
  final Set<String> _failed = {};

  @override
  void initState() {
    super.initState();
    _added = widget.downstream.outputModelIds.toSet();
  }

  Future<void> _add(String modelId) async {
    if (_busy.contains(modelId) || _added.contains(modelId)) return;
    setState(() {
      _busy.add(modelId);
      _failed.remove(modelId);
    });
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .addModelId(widget.downstream.id, modelId);
      if (!mounted) return;
      setState(() {
        _added.add(modelId);
        _busy.remove(modelId);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _failed.add(modelId);
        _busy.remove(modelId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ids = widget.modelIds;
    return AlertDialog(
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      title: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Fetch Models from Provider',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Click + Add next to a model to add it to the output model IDs '
              'list. Click × to close without adding more.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ids.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'No models returned by the provider.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: Scrollbar(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: ids.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            thickness: 0.5,
                          ),
                          itemBuilder: (context, i) {
                            final id = ids[i];
                            final isAdded = _added.contains(id);
                            final isBusy = _busy.contains(id);
                            final hasFailed = _failed.contains(id);
                            return _ModelRow(
                              modelId: id,
                              isAdded: isAdded,
                              isBusy: isBusy,
                              hasFailed: hasFailed,
                              onAdd: () => _add(id),
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Single row in the picker dialog. Uses an [IconButton] for the `+ Add`
/// action so it lives in its own gesture-arena slot — wrapping it in
/// InkWell previously caused swipes elsewhere on the screen to swallow
/// the tap.
class _ModelRow extends StatelessWidget {
  final String modelId;
  final bool isAdded;
  final bool isBusy;
  final bool hasFailed;
  final VoidCallback onAdd;

  const _ModelRow({
    required this.modelId,
    required this.isAdded,
    required this.isBusy,
    required this.hasFailed,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disabled = isAdded || isBusy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Row(
        children: [
          ModelIcon(modelId: modelId, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              modelId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: disabled
                    ? theme.colorScheme.onSurface.withValues(alpha: 0.5)
                    : theme.colorScheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (hasFailed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: 'Add failed \u2014 tap + Add to retry',
                child: Icon(
                  Icons.error_outline,
                  size: 18,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (isAdded)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Added',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else if (isBusy)
            const SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Add to this downstream',
              icon: Icon(
                Icons.add_circle_outline,
                color: context.accent,
              ),
              onPressed: onAdd,
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/downstream.dart';
import '../providers/downstream_provider.dart';
import '../providers/connection_provider.dart' as connection;
import 'alias_group_nudge.dart';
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

  /// Configured models at opening, shared by row state and session counts.
  late final Set<String> _initialModelIds;

  /// Stable, unique discovery rows in provider order for this picker session.
  late final List<String> _modelIds;

  /// IDs currently mid-commit (so the row shows a spinner and the
  /// button is disabled while the request is in flight).
  final Set<String> _busy = {};

  /// Per-row server errors. Cleared on retry and never treated as added.
  final Map<String, String> _failed = {};

  late final connection.ConnectionState _openingSession;
  bool _sessionInvalidated = false;

  bool get _canAdd {
    final current = ref.read(connection.connectionNotifierProvider);
    return !_sessionInvalidated &&
        _openingSession.isConnected &&
        current.isConnected &&
        identical(current.config, _openingSession.config) &&
        current.token == _openingSession.token;
  }

  @override
  void initState() {
    super.initState();
    _openingSession = ref.read(connection.connectionNotifierProvider);
    ref.listenManual(connection.connectionNotifierProvider, (previous, next) {
      if (!mounted || previous == null || _sessionInvalidated) return;
      if (previous.isConnected != next.isConnected ||
          !identical(previous.config, next.config) ||
          previous.token != next.token) {
        setState(() {
          _sessionInvalidated = true;
          _busy.clear();
          _failed.clear();
        });
      }
    });
    _initialModelIds = Set<String>.unmodifiable(
      widget.downstream.outputModelIds,
    );
    _added = Set<String>.of(_initialModelIds);
    _modelIds = List<String>.unmodifiable(widget.modelIds.toSet());
  }

  Future<void> _add(String modelId) async {
    if (!_canAdd || _busy.contains(modelId) || _added.contains(modelId)) return;
    setState(() {
      _busy.add(modelId);
      _failed.remove(modelId);
    });
    try {
      await ref
          .read(downstreamsProvider.notifier)
          .addModelId(widget.downstream.id, modelId);
      if (!mounted || !_canAdd) return;
      setState(() {
        _added.add(modelId);
        _busy.remove(modelId);
      });
      // Last, and inside this try: the add already succeeded, so the nudge
      // must never undo the "Added" state. It never throws.
      await maybeOfferModelAliasGroup(
        context: context,
        ref: ref,
        downstreamId: widget.downstream.id,
        modelId: modelId,
      );
    } catch (e) {
      if (!mounted || !_canAdd) return;
      setState(() {
        _failed[modelId] = e.toString();
        _busy.remove(modelId);
      });
    }
  }

  int get _newlyAddedCount => _added.difference(_initialModelIds).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ids = _modelIds;
    final newlyAdded = _newlyAddedCount;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: theme.colorScheme.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              newlyAdded: newlyAdded,
              total: ids.length,
              alreadyPresent: ids.where(_initialModelIds.contains).length,
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, thickness: 0.5),
            if (!_canAdd)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(context.l10n.fetchConnectionChanged),
              ),
            Flexible(
              child: ids.isEmpty
                  ? const _EmptyState()
                  : Scrollbar(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                        itemCount: ids.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 2),
                        itemBuilder: (context, i) {
                          final id = ids[i];
                          return _ModelRow(
                            modelId: id,
                            isAdded: _added.contains(id),
                            isBusy: _busy.contains(id),
                            error: _failed[id],
                            onAdd: _canAdd ? () => _add(id) : null,
                          );
                        },
                      ),
                    ),
            ),
            const Divider(height: 1, thickness: 0.5),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: context.accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    child: Text(context.l10n.widgetDone),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog header: title on the left, "N added" status badge in the
/// middle (when applicable), × on the right. Sits inside a tinted
/// strip so it visually separates from the scrolling list.
class _Header extends StatelessWidget {
  final int newlyAdded;
  final int total;
  final int alreadyPresent;
  final VoidCallback onClose;

  const _Header({
    required this.newlyAdded,
    required this.total,
    required this.alreadyPresent,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.cloud_download_outlined,
              size: 20,
              color: context.accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.fetchTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _subtitle(l10n),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          if (newlyAdded > 0)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1F8B4C).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 14,
                    color: Color(0xFF1F8B4C),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l10n.fetchAddedBadge(newlyAdded),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F8B4C),
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: l10n.actionClose,
            icon: const Icon(Icons.close, size: 20),
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  String _subtitle(AppLocalizations l10n) {
    if (total == 0) return l10n.fetchNoModelsToShow;
    if (newlyAdded > 0) {
      return l10n.fetchSubtitleAdded(total, newlyAdded);
    }
    if (alreadyPresent > 0) {
      return l10n.fetchSubtitleAlready(total, alreadyPresent);
    }
    return l10n.fetchSubtitleFound(total);
  }
}

/// Empty state when the provider returns zero IDs.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off,
            size: 32,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.fetchEmptyState,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// Single row in the picker dialog. Uses a tinted fill (added) or a
/// hover-style fill (idle) and an [IconButton] for the `+ Add` action.
/// The button has its own gesture-arena slot, which avoids the
/// `flutter_slidable` swipes elsewhere from swallowing the tap.
class _ModelRow extends StatelessWidget {
  final String modelId;
  final bool isAdded;
  final bool isBusy;
  final String? error;
  final VoidCallback? onAdd;

  const _ModelRow({
    required this.modelId,
    required this.isAdded,
    required this.isBusy,
    required this.error,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final addedBg = const Color(0xFF1F8B4C).withValues(alpha: 0.08);
    final idleBg = theme.colorScheme.surfaceContainerHighest.withValues(
      alpha: 0.45,
    );
    return Material(
      color: isAdded ? addedBg : idleBg,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        child: Row(
          children: [
            ModelIcon(modelId: modelId, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                modelId,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isAdded ? FontWeight.w500 : FontWeight.w600,
                  color: isAdded
                      ? theme.colorScheme.onSurface.withValues(alpha: 0.55)
                      : theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Tooltip(
                  message: context.l10n.fetchAddFailedRetry(error!),
                  child: Icon(
                    Icons.error_outline,
                    size: 18,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            if (isAdded)
              const _AddedPill()
            else if (isBusy)
              const SizedBox(
                width: 36,
                height: 36,
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else
              _AddButton(onPressed: onAdd),
          ],
        ),
      ),
    );
  }
}

/// Compact pill used when a model is already on the downstream. The
/// filled circle + label communicates the "added" state more clearly
/// than a plain greyed label.
class _AddedPill extends StatelessWidget {
  const _AddedPill();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF1F8B4C).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 14, color: Color(0xFF1F8B4C)),
            const SizedBox(width: 4),
            Text(
              context.l10n.fetchAddedPill,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1F8B4C),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle add button: filled accent-tinted circle with a small `+`.
/// Smaller and less heavy than `Icons.add_circle_outline`.
class _AddButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _AddButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    return IconButton(
      tooltip: context.l10n.fetchAddToProvider,
      onPressed: onPressed,
      icon: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.add, size: 18, color: accent),
      ),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    );
  }
}

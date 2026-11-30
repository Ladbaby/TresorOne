import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/log_entry.dart';
import '../providers/config_provider.dart';
import 'http_status_badge.dart';
import 'log_level_badge.dart';
import 'method_badge.dart';
import '../core/fonts.dart';

/// A single log entry rendered as a free-form card. Header: timestamp,
/// level badge, method, path, status, duration. Body: input → resolved model,
/// downstream, alias chip, and error.
/// Debug entries render the raw `message` field italic
/// with a `◆` prefix instead of the request-shaped body.
class LogEntryCard extends ConsumerWidget {
  final LogEntry entry;

  const LogEntryCard({required this.entry, super.key});

  /// Background color hint for a log entry based on HTTP status and error.
  /// The default (normal) state follows the user's accent so the log
  /// list visually matches the rest of the UI; error/warn states stay
  /// fixed red/amber so they keep their meaning.
  Color rowColor(BuildContext context, LogEntry entry) {
    if (entry.error != null || entry.diagnostic != null) {
      return Colors.red.withValues(alpha: 0.15);
    }
    if (entry.status >= 500) return Colors.red.withValues(alpha: 0.1);
    if (entry.status >= 400) return Colors.amber.withValues(alpha: 0.1);
    return context.accent.withValues(alpha: 0.05);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final config = ref.watch(runtimeConfigNotifierProvider).value;
    final clickable = config?.capturePayloads ?? false;

    final inner = Container(
      decoration: BoxDecoration(
        color: rowColor(context, entry),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, muted),
          _buildBody(context, muted, ref),
        ],
      ),
    );

    if (!clickable) return inner;
    return InkWell(
      onTap: () => context.push('/logs/inspect/${entry.id}'),
      child: Tooltip(message: context.l10n.logInspectHint, child: inner),
    );
  }

  Widget _buildHeader(BuildContext c, Color muted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 500) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            LogEntryFormat.time(entry.timestamp),
                            style: Theme.of(c).textTheme.bodySmall?.copyWith(
                              fontFamily: monoFontFamily,
                              fontFamilyFallback: kMonoFontFamilyFallback,
                              color: muted,
                            ),
                          ),
                          LogLevelBadge(level: entry.level ?? 'info'),
                          MethodBadge(method: entry.method),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    HttpStatusBadge(status: entry.status),
                    const SizedBox(width: 8),
                    Text(
                      LogEntryFormat.duration(entry.duration),
                      style: Theme.of(c).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  entry.path,
                  style: Theme.of(c).textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                LogEntryFormat.time(entry.timestamp),
                style: Theme.of(c).textTheme.bodySmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                  color: muted,
                ),
              ),
              const SizedBox(width: 8),
              LogLevelBadge(level: entry.level ?? 'info'),
              const SizedBox(width: 6),
              MethodBadge(method: entry.method),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.path,
                  style: Theme.of(c).textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              HttpStatusBadge(status: entry.status),
              const SizedBox(width: 8),
              Text(
                LogEntryFormat.duration(entry.duration),
                style: Theme.of(c).textTheme.bodySmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                  color: entry.duration > 1.0 ? Colors.orange : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext c, Color muted, WidgetRef ref) {
    if ((entry.level ?? '').toLowerCase() == 'debug') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('◆ ', style: monoStyle(Theme.of(c).textTheme.bodySmall)),
            Expanded(
              child: Text(
                entry.message ?? '',
                style: Theme.of(c).textTheme.bodySmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                  fontStyle: FontStyle.italic,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final theme = Theme.of(c);
    final chips = _bodyChips(c, theme, ref);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: chips,
      ),
    );
  }

  List<Widget> _bodyChips(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    final chips = <Widget>[];
    if (entry.model.isNotEmpty) {
      chips.add(Text(entry.model, style: monoStyle(theme.textTheme.bodySmall)));
    }
    if (entry.resolvedModel != null && entry.resolvedModel != entry.model) {
      chips.add(
        Text(
          '→',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
      chips.add(
        Text(
          entry.resolvedModel!,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: monoFontFamily,
            fontFamilyFallback: kMonoFontFamilyFallback,
            color: const Color(0xFF2da44e),
          ),
        ),
      );
    }
    final ds = entry.downstreamName ?? entry.downstreamId;
    if (ds != null && ds.isNotEmpty) {
      chips.add(
        Text(
          ds,
          style: theme.textTheme.bodySmall?.copyWith(
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    final group = entry.aliasGroup;
    if (group != null && group.isNotEmpty) {
      chips.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: context.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            group,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.accent,
              fontFamily: monoFontFamily,
              fontFamilyFallback: kMonoFontFamilyFallback,
            ),
          ),
        ),
      );
    }
    // Integration entries report a stage-prefixed `diagnostic` that is more
    // specific than `error` (e.g. `request:empty_body`), so it becomes the
    // failure reason when present.
    final failure = entry.diagnostic ?? entry.error;
    if (failure != null && failure.isNotEmpty) {
      chips.add(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            l10n.logEntryErrorChip(failure),
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    final config = ref.read(runtimeConfigNotifierProvider).value;
    final capturePayloads = config?.capturePayloads ?? false;
    if (capturePayloads) {
      // Show the cache-hit rate whenever the inspector is enabled. The
      // block is supplied by the daemon only when it could extract a
      // recognisable usage shape from the downstream response; if no
      // cache-relevant field is present we render "cache N/A" instead
      // of a misleading "0%".
      final rate = entry.usage?.cacheHitRate();
      final label = rate != null
          ? l10n.logEntryCacheHit((rate * 100).round())
          : l10n.logEntryCacheUnavailable;
      chips.add(
        Tooltip(
          message: l10n.logEntryCacheTooltip,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: context.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.accent,
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ),
        ),
      );
    }
    return chips;
  }
}

/// Formatting helpers for log entries, shared by the viewer and tests.
class LogEntryFormat {
  LogEntryFormat._();

  /// Format duration in seconds to a short human-readable string.
  static String duration(double seconds) {
    final ms = (seconds * 1000).round();
    if (ms < 1000) return '${ms}ms';
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }

  /// Format timestamp to a readable string in the system local timezone.
  static String time(DateTime timestamp) {
    final local = timestamp.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}.'
        '${local.millisecond.toString().padLeft(3, '0')}';
  }
}

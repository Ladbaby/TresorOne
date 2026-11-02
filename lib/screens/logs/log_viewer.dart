import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/log_entry.dart';
import '../../providers/connection_provider.dart';
import '../../providers/log_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/log_entry_card.dart';

/// Log viewer screen with live SSE stream, filter bar, color-coded rows,
/// and a Pause / Resume button (mirrors the Tresor web UI).
class LogViewer extends ConsumerStatefulWidget {
  const LogViewer({super.key});

  @override
  ConsumerState<LogViewer> createState() => _LogViewerState();
}

class _LogViewerState extends ConsumerState<LogViewer> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _filterController = TextEditingController();
  late final LogNotifier _logNotifier;

  // Single free-text filter — matches against model, path, downstream,
  // status, error, alias group, method, message, and level (mirrors the
  // behavior of the Tresor web UI's single search box).
  String _filterQuery = '';

  // Pause / Resume toggle. Default is "live" (matching the Tresor web
  // UI's ⏸ Pause button). When paused, the SSE stream is fully stopped
  // — no new entries arrive until the user clicks Resume.
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    _logNotifier = ref.read(logNotifierProvider.notifier);
    // StatefulShellRoute keeps tab branches mounted. Dashboard navigation
    // clears the gate when this branch becomes offstage.
    Future.microtask(() {
      if (mounted) {
        ref.read(logStreamEnabledProvider.notifier).state = true;
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _filterController.dispose();
    // [ref] is unavailable once ConsumerState disposal starts. The notifier
    // was captured while mounted in initState, so teardown remains safe during
    // disconnect-driven route removal.
    _logNotifier.stopStream();
    super.dispose();
  }

  /// Apply the single free-text filter to the log entries. The query is
  /// matched (case-insensitive substring) against every user-visible
  /// field — model, path, downstream, status, error, alias group, method,
  /// message, and level — matching the behavior of the Tresor web UI.
  List<LogEntry> _filterEntries(List<LogEntry> entries) {
    if (_filterQuery.isEmpty) return entries;
    final q = _filterQuery.toLowerCase();
    return entries.where((e) {
      final haystack = [
        e.model,
        e.resolvedModel,
        e.path,
        e.downstreamName,
        e.downstreamId,
        e.error,
        e.diagnostic,
        e.aliasGroup,
        e.method,
        e.status.toString(),
        e.message,
        e.level,
      ].where((s) => s != null && s.isNotEmpty).join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final logState = ref.watch(logNotifierProvider);
    final filteredEntries = _filterEntries(logState.entries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
        automaticallyImplyLeading: true,
        actions: [
          const SizedBox(width: 12),
          // Streaming indicator (mirrors the Tresor web UI badge:
          // "● Live" / "⏸ Paused" / "✗ Offline").
          _StreamIndicator(isStreaming: logState.isStreaming, paused: _paused),
          const SizedBox(width: 12),
          // Pause / Resume toggle. Mirrors the Tresor web UI's
          // ⏸ Pause / ▶ Resume button (default state: "Pause", feed
          // is live). When paused, the SSE stream is fully stopped
          // so no new entries arrive until the user clicks Resume.
          // Resume does not jump the scroll position — the user may
          // be reading older entries and just wants the feed to
          // resume streaming in place.
          IconButton(
            icon: Icon(
              _paused ? Icons.play_arrow : Icons.pause,
              color: _paused ? Colors.grey : context.accent,
            ),
            tooltip: _paused ? 'Resume' : 'Pause',
            onPressed: () async {
              final nextPaused = !_paused;
              setState(() {
                _paused = nextPaused;
              });
              final notifier = ref.read(logNotifierProvider.notifier);
              if (nextPaused) {
                // Stop fetching — no new entries arrive until resume.
                await notifier.pauseStream();
              } else {
                // Resume fetching. Do NOT jump the scroll position —
                // the user may be reading older entries and just wants
                // the feed to start streaming again from where they
                // are. New entries will appear at the top of the list.
                await notifier.resumeStream();
              }
            },
          ),
          // Clear button
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Clear log buffer',
            onPressed: () {
              ref.read(logNotifierProvider.notifier).clearBuffer();
              setState(() {
                _filterQuery = '';
                _filterController.clear();
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter bar
          _LogFilterBar(
            controller: _filterController,
            filterQuery: _filterQuery,
            onFilterQueryChanged: (v) => setState(() => _filterQuery = v),
          ),
          // Log data table
          Expanded(child: _buildLogContent(logState, filteredEntries)),
        ],
      ),
    );
  }

  Widget _buildLogContent(LogState logState, List<LogEntry> filteredEntries) {
    // Show loading spinner during initial fetch — once the first
    // entries arrive (either from the REST backfill or a live SSE push),
    // the spinner yields to the list view.
    final connection = ref.read(connectionNotifierProvider);
    if (connection.isConnected && logState.entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // Show disconnected state
    if (!connection.isConnected) {
      return EmptyState(
        title: 'Not connected',
        message: 'Connect to a Tresor daemon to view logs',
        icon: Icons.wifi_off,
      );
    }

    if (filteredEntries.isEmpty) {
      return Column(
        children: [
          Expanded(
            child: EmptyState(
              title: 'No log entries',
              message: logState.entries.isEmpty
                  ? 'Logs will appear here when requests are processed'
                  : 'No entries match the current filters',
              icon: Icons.article_outlined,
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            itemCount: filteredEntries.length,
            findChildIndexCallback: (key) {
              if (key is! ObjectKey) return null;
              final index = filteredEntries.indexWhere(
                (entry) => identical(entry, key.value),
              );
              return index < 0 ? null : index;
            },
            itemBuilder: (context, i) => LogEntryCard(
              key: ObjectKey(filteredEntries[i]),
              entry: filteredEntries[i],
            ),
          ),
        ),
      ],
    );
  }
}

/// Filter bar with a single free-text search field. Matches against all
/// user-visible log fields (model, path, downstream, status, error, alias
/// group, method, message, level) — same behavior as the Tresor web UI.
class _LogFilterBar extends StatelessWidget {
  final TextEditingController controller;
  final String filterQuery;
  final ValueChanged<String> onFilterQueryChanged;

  const _LogFilterBar({
    required this.controller,
    required this.filterQuery,
    required this.onFilterQueryChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText:
                    'Filter logs (model, path, downstream, status, error)...',
                prefixIcon: Icon(Icons.search, size: 20),
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
              ),
              onChanged: onFilterQueryChanged,
            ),
          ),
          if (filterQuery.isNotEmpty)
            TextButton(
              onPressed: () {
                controller.clear();
                onFilterQueryChanged('');
              },
              child: const Text('Clear'),
            ),
        ],
      ),
    );
  }
}

/// Streaming connection indicator. A static status dot deliberately avoids a
/// permanent animation ticker: even a tiny repeating animation keeps Flutter's
/// desktop renderer producing frames while the app is otherwise idle.
class _StreamIndicator extends StatelessWidget {
  final bool isStreaming;
  final bool paused;

  const _StreamIndicator({required this.isStreaming, this.paused = false});

  @override
  Widget build(BuildContext context) {
    final active = isStreaming && !paused;
    final tint = active ? context.accent : Colors.grey;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          paused ? 'Paused' : (isStreaming ? 'Live' : 'Offline'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tint),
        ),
      ],
    );
  }
}

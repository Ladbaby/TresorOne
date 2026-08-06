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

  // Single free-text filter — matches against model, path, downstream,
  // status, error, alias group, method, message, and level (mirrors the
  // behavior of the Tresor web UI's single search box).
  String _filterQuery = '';

  // Pause / Resume toggle. Default is "live" (matching the Tresor web
  // UI's ⏸ Pause button). When paused, the SSE stream keeps emitting
  // entries and the buffer keeps filling — the pause only controls
  // auto-scroll displacement and shows the "N new entries" banner.
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    // The LogNotifier now self-starts the SSE stream and backfills on
    // every reconnect (see build()), so we no longer kick off a fetch
    // here. The _hasFetched gate just tracks whether the provider has
    // produced its first emission so the UI can show a spinner until
    // then.

    // Listen for scroll to detect when user scrolls up (pause) or
    // back to the bottom (resume).
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (!mounted) return;

    final position = _scrollController.position;
    final isAtBottom = position.pixels >= position.maxScrollExtent;

    // If user scrolls up while the feed is live, pause it. Defer the
    // setState to the next frame so we don't mutate state during a
    // scroll notification (which can trip Flutter's mouse-tracker
    // `_debugDuringDeviceUpdate` assertion and leave the ListView in a
    // state that swallows subsequent pointer events).
    if (!_paused &&
        !isAtBottom &&
        position.pixels < position.maxScrollExtent - 50) {
      _schedulePauseChange(true);
      return;
    }

    if (isAtBottom) {
      _schedulePauseChange(false);
      ref.read(logNotifierProvider.notifier).setAutoScroll(true);
      ref.read(logNotifierProvider.notifier).scrollToBottom();
    }
  }

  bool _pauseChangeScheduled = false;
  bool? _pendingPaused;

  void _schedulePauseChange(bool value) {
    _pendingPaused = value;
    if (_pauseChangeScheduled) return;
    _pauseChangeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pauseChangeScheduled = false;
      if (!mounted) return;
      final pending = _pendingPaused;
      _pendingPaused = null;
      // `pending` may have been cleared by another scheduled change,
      // and we want a stable local that survives the closure so the
      // analyzer can prove it is non-null past the guard below.
      final bool? target = pending;
      if (target == null || target == _paused) return;
      setState(() {
        _paused = target;
      });
      // The provider tracks `autoScroll` (true = live/scroll-locked).
      // We invert it here so the UI's `_paused` semantics match the
      // Tresor web UI (default state is "Pause" because the feed is
      // live by default).
      ref.read(logNotifierProvider.notifier).setAutoScroll(!target);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _filterController.dispose();
    // Stop SSE stream when leaving the tab
    ref.read(logNotifierProvider.notifier).stopStream();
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
          // is live). When paused, the SSE stream keeps filling the
          // buffer and the "N new entries" banner counts up instead
          // of displacing the user's scroll position.
          IconButton(
            icon: Icon(
              _paused ? Icons.play_arrow : Icons.pause,
              color: _paused ? Colors.grey : context.accent,
            ),
            tooltip: _paused ? 'Resume' : 'Pause',
            onPressed: () {
              final nextPaused = !_paused;
              setState(() {
                _paused = nextPaused;
              });
              ref.read(logNotifierProvider.notifier).setAutoScroll(!nextPaused);
              if (!nextPaused) {
                ref.read(logNotifierProvider.notifier).scrollToBottom();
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
          // New entries banner appears when the feed is paused.
          if (_paused && logState.newEntryCount > 0)
            _NewEntriesBanner(
              count: logState.newEntryCount,
              onScroll: () {
                ref.read(logNotifierProvider.notifier).scrollToBottom();
                setState(() {
                  _paused = false;
                });
                ref.read(logNotifierProvider.notifier).setAutoScroll(true);

                if (_scrollController.hasClients) {
                  _scrollController.animateTo(
                    _scrollController.position.maxScrollExtent,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  );
                }
              },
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
            itemBuilder: (context, i) =>
                LogEntryCard(entry: filteredEntries[i]),
          ),
        ),
        // New entries banner appears when the feed is paused.
        if (_paused && logState.newEntryCount > 0)
          _NewEntriesBanner(
            count: logState.newEntryCount,
            onScroll: () {
              ref.read(logNotifierProvider.notifier).scrollToBottom();
              setState(() {
                _paused = false;
              });
              ref.read(logNotifierProvider.notifier).setAutoScroll(true);

              if (_scrollController.hasClients) {
                _scrollController.animateTo(
                  _scrollController.position.maxScrollExtent,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
            },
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

/// Streaming connection indicator with animated dot. Greens when
/// the feed is live and connected; greys when the user has paused
/// the feed or the connection is dropped (mirrors the Tresor web
/// UI's `● Live` / `⏸ Paused` / `✗ Offline` badge states).
class _StreamIndicator extends StatefulWidget {
  final bool isStreaming;
  final bool paused;

  const _StreamIndicator({required this.isStreaming, this.paused = false});

  @override
  State<_StreamIndicator> createState() => _StreamIndicatorState();
}

class _StreamIndicatorState extends State<_StreamIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(
      begin: 0.4,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    // Pulse only when the feed is both connected AND not paused.
    if (widget.isStreaming && !widget.paused) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_StreamIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.isStreaming && !widget.paused;
    final wasActive = oldWidget.isStreaming && !oldWidget.paused;
    if (active && !wasActive) {
      _controller.repeat(reverse: true);
    } else if (!active && wasActive) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Live + not paused: pulse green accent. Everything else greys
    // out so users see at a glance whether the feed is being shown
    // in real time or held in the buffer.
    final active = widget.isStreaming && !widget.paused;
    final tint = active ? context.accent : Colors.grey;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _fadeAnimation,
          builder: (context, child) {
            return Opacity(
              opacity: widget.isStreaming ? _fadeAnimation.value : 1.0,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        Text(
          widget.isStreaming ? (widget.paused ? 'Paused' : 'Live') : 'Offline',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tint),
        ),
      ],
    );
  }
}

/// Banner shown at bottom when new entries arrive while the feed is paused.
class _NewEntriesBanner extends StatelessWidget {
  final int count;
  final VoidCallback onScroll;

  const _NewEntriesBanner({required this.count, required this.onScroll});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$count new entry${count == 1 ? '' : 'ies'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.arrow_downward, size: 16),
            onPressed: onScroll,
          ),
        ],
      ),
    );
  }
}

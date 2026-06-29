import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/log_entry.dart';
import '../../providers/connection_provider.dart';
import '../../providers/log_provider.dart';
import '../../widgets/connection_indicator.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/log_entry_card.dart';

/// Log viewer screen with live SSE stream, filter bar, color-coded rows,
/// and auto-scroll toggle.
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

  // Auto-scroll toggle
  bool _autoScroll = true;

  // Track whether initial fetch has been triggered
  bool _hasFetched = false;

  @override
  void initState() {
    super.initState();
    // Start SSE stream and fetch recent logs when entering the tab
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final connection = ref.read(connectionNotifierProvider);
      if (connection.isConnected) {
        ref.read(logNotifierProvider.notifier).fetchRecent(limit: 1000);
        ref.read(logNotifierProvider.notifier).startStream();
        setState(() {
          _hasFetched = true;
        });
      }
    });

    // Listen for scroll to detect when user scrolls up (disable auto-scroll)
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (!mounted) return;

    final position = _scrollController.position;
    final isAtBottom = position.pixels >= position.maxScrollExtent;

    // If user scrolls up while auto-scroll is on, disable it. Defer the
    // setState to the next frame so we don't mutate state during a
    // scroll notification (which can trip Flutter's mouse-tracker
    // `_debugDuringDeviceUpdate` assertion and leave the ListView in a
    // state that swallows subsequent pointer events).
    if (_autoScroll &&
        !isAtBottom &&
        position.pixels < position.maxScrollExtent - 50) {
      _scheduleAutoScrollChange(false);
      return;
    }

    if (isAtBottom) {
      _scheduleAutoScrollChange(true);
      ref.read(logNotifierProvider.notifier).setAutoScroll(true);
      ref.read(logNotifierProvider.notifier).scrollToBottom();
    }
  }

  bool _autoScrollChangeScheduled = false;
  bool? _pendingAutoScroll;

  void _scheduleAutoScrollChange(bool value) {
    _pendingAutoScroll = value;
    if (_autoScrollChangeScheduled) return;
    _autoScrollChangeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoScrollChangeScheduled = false;
      if (!mounted) return;
      final pending = _pendingAutoScroll;
      _pendingAutoScroll = null;
      if (pending == null || pending == _autoScroll) return;
      setState(() {
        _autoScroll = pending;
      });
      if (pending == false) {
        ref.read(logNotifierProvider.notifier).setAutoScroll(false);
      }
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
    final connection = ref.watch(connectionNotifierProvider);
    final filteredEntries = _filterEntries(logState.entries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
        actions: [
          ConnectionIndicator(
            host: connection.config.baseUrl,
            isConnected: connection.isConnected,
          ),
          const SizedBox(width: 12),
          // Streaming indicator
          _StreamIndicator(isStreaming: logState.isStreaming),
          const SizedBox(width: 12),
          // Auto-scroll toggle
          IconButton(
            icon: Icon(
              _autoScroll ? Icons.arrow_downward : Icons.pause_circle_outline,
              color: _autoScroll ? context.accent : Colors.grey,
            ),
            tooltip: _autoScroll ? 'Auto-scroll on' : 'Auto-scroll off',
            onPressed: () {
              setState(() {
                _autoScroll = !_autoScroll;
              });
              ref.read(logNotifierProvider.notifier).toggleAutoScroll();
              if (_autoScroll) {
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
    // Show loading spinner during initial fetch
    if (!_hasFetched) {
      return const Center(child: CircularProgressIndicator());
    }

    // Show disconnected state
    final connection = ref.read(connectionNotifierProvider);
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
          // New entries banner when auto-scroll is off
          if (!_autoScroll && logState.newEntryCount > 0)
            _NewEntriesBanner(
              count: logState.newEntryCount,
              onScroll: () {
                ref.read(logNotifierProvider.notifier).scrollToBottom();
                setState(() {
                  _autoScroll = true;
                });
                ref.read(logNotifierProvider.notifier).toggleAutoScroll();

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
        // New entries banner when auto-scroll is off
        if (!_autoScroll && logState.newEntryCount > 0)
          _NewEntriesBanner(
            count: logState.newEntryCount,
            onScroll: () {
              ref.read(logNotifierProvider.notifier).scrollToBottom();
              setState(() {
                _autoScroll = true;
              });
              ref.read(logNotifierProvider.notifier).toggleAutoScroll();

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

/// Streaming connection indicator with animated dot.
class _StreamIndicator extends StatefulWidget {
  final bool isStreaming;

  const _StreamIndicator({required this.isStreaming});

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
    if (widget.isStreaming) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_StreamIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming && !oldWidget.isStreaming) {
      _controller.repeat(reverse: true);
    } else if (!widget.isStreaming && oldWidget.isStreaming) {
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
                decoration: BoxDecoration(
                  color: widget.isStreaming ? context.accent : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
        Text(
          widget.isStreaming ? 'Live' : 'Paused',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: widget.isStreaming ? context.accent : Colors.grey,
          ),
        ),
      ],
    );
  }
}

/// Banner shown at bottom when new entries arrive but auto-scroll is off.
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

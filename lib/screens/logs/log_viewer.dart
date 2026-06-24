import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/log_entry.dart';
import '../../providers/connection_provider.dart';
import '../../providers/log_provider.dart';
import '../../widgets/connection_indicator.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/http_status_badge.dart';
import '../../widgets/method_badge.dart';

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

    // If user scrolls up and auto-scroll is enabled, disable it
    if (_autoScroll &&
        _scrollController.position.pixels <
            _scrollController.position.maxScrollExtent - 50) {
      setState(() {
        _autoScroll = false;
      });
      // Use setAutoScroll (idempotent) instead of toggleAutoScroll to prevent
      // repeated toggles during a single scroll gesture
      ref.read(logNotifierProvider.notifier).setAutoScroll(false);
    }

    // If user scrolls to bottom, re-enable auto-scroll
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent) {
      setState(() {
        _autoScroll = true;
      });
      ref.read(logNotifierProvider.notifier).setAutoScroll(true);
      ref.read(logNotifierProvider.notifier).scrollToBottom();
    }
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

  /// Determine row background color based on HTTP status code.
  Color _rowColor(LogEntry entry) {
    if (entry.error != null) return Colors.red.withValues(alpha: 0.15);
    if (entry.status >= 500) return Colors.red.withValues(alpha: 0.1);
    if (entry.status >= 400) return Colors.amber.withValues(alpha: 0.1);
    return Colors.green.withValues(alpha: 0.05);
  }

  /// Format duration in milliseconds.
  String _formatDuration(double seconds) {
    final ms = (seconds * 1000).round();
    if (ms < 1000) return '${ms}ms';
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }

  /// Format timestamp to a readable string in the system local timezone.
  /// The server sends RFC3339 UTC (e.g. "2026-06-23T14:00:00.123Z"),
  /// which `DateTime.parse` returns as a UTC DateTime — `toLocal()` converts
  /// it to the system timezone before reading H:M:S.
  String _formatTime(DateTime timestamp) {
    final local = timestamp.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}.'
        '${local.millisecond.toString().padLeft(3, '0')}';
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
              color: _autoScroll ? tresorAccent : Colors.grey,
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
          child: SingleChildScrollView(
            controller: _scrollController,
            child: DataTable(
              columnSpacing: 12,
              showCheckboxColumn: false,
              columns: const [
                DataColumn(label: Text('Time')),
                DataColumn(label: Text('Method')),
                DataColumn(label: Text('Path')),
                DataColumn(label: Text('Model')),
                DataColumn(label: Text('Downstream')),
                DataColumn(label: Text('Alias')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Duration')),
                DataColumn(label: Text('Error')),
              ],
              rows: filteredEntries.map((entry) {
                return DataRow(
                  color: WidgetStateProperty.resolveWith((states) {
                    return _rowColor(entry);
                  }),
                  cells: [
                    DataCell(
                      Text(
                        _formatTime(entry.timestamp),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    DataCell(MethodBadge(method: entry.method)),
                    DataCell(
                      Text(
                        entry.path,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DataCell(
                      Text(
                        entry.resolvedModel ?? entry.model,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    DataCell(
                      Text(
                        entry.downstreamName ?? entry.downstreamId ?? '-',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    DataCell(() {
                      final group = entry.aliasGroup;
                      if (group == null || group.isEmpty) {
                        return const Text('-');
                      }
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tresorAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          group,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: tresorAccent,
                                fontWeight: FontWeight.w500,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }()),
                    DataCell(HttpStatusBadge(status: entry.status)),
                    DataCell(
                      Text(
                        _formatDuration(entry.duration),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          color: entry.duration > 1.0 ? Colors.orange : null,
                        ),
                      ),
                    ),
                    DataCell(
                      entry.error != null
                          ? Text(
                              entry.error!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: Colors.red),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : const Text('-'),
                    ),
                  ],
                );
              }).toList(),
            ),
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
                  color: widget.isStreaming ? tresorAccent : Colors.grey,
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
            color: widget.isStreaming ? tresorAccent : Colors.grey,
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/log_entry.dart';
import '../../providers/connection_provider.dart';
import '../../providers/log_provider.dart';
import '../../widgets/connection_indicator.dart';
import '../../widgets/empty_state.dart';

/// Log viewer screen with live SSE stream, filter bar, color-coded rows,
/// and auto-scroll toggle.
class LogViewer extends ConsumerStatefulWidget {
  const LogViewer({super.key});

  @override
  ConsumerState<LogViewer> createState() => _LogViewerState();
}

class _LogViewerState extends ConsumerState<LogViewer> {
  final ScrollController _scrollController = ScrollController();

  // Filter state
  String? _filterMethod;
  String _filterPath = '';
  int? _filterStatusMin;
  int? _filterStatusMax;
  String _filterModel = '';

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
      // Update provider so new entries are counted instead of scrolled
      ref.read(logNotifierProvider.notifier).toggleAutoScroll();
    }

    // If user scrolls to bottom, re-enable auto-scroll
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent) {
      setState(() {
        _autoScroll = true;
      });
      ref.read(logNotifierProvider.notifier).toggleAutoScroll();
          ref.read(logNotifierProvider.notifier).scrollToBottom();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    // Stop SSE stream when leaving the tab
    ref.read(logNotifierProvider.notifier).stopStream();
    super.dispose();
  }

  /// Apply filters to the log entries.
  List<LogEntry> _filterEntries(List<LogEntry> entries) {
    var filtered = entries;

    if (_filterMethod != null) {
      filtered = filtered
          .where((e) => e.method.toUpperCase() == _filterMethod!)
          .toList();
    }

    if (_filterPath.isNotEmpty) {
      final lowerPath = _filterPath.toLowerCase();
      filtered = filtered
          .where((e) => e.path.toLowerCase().contains(lowerPath))
          .toList();
    }

    if (_filterStatusMin != null) {
      filtered = filtered
          .where((e) => e.status >= _filterStatusMin!)
          .toList();
    }

    if (_filterStatusMax != null) {
      filtered = filtered
          .where((e) => e.status <= _filterStatusMax!)
          .toList();
    }

    if (_filterModel.isNotEmpty) {
      final lowerModel = _filterModel.toLowerCase();
      filtered = filtered
          .where((e) => e.model.toLowerCase().contains(lowerModel))
          .toList();
    }

    return filtered;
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
    return '${(ms / 1000).toStringAsFixed(2)}s';
  }

  /// Format timestamp to a readable string.
  String _formatTime(DateTime timestamp) {
    return '${timestamp.hour.toString().padLeft(2, '0')}:'
        '${timestamp.minute.toString().padLeft(2, '0')}:'
        '${timestamp.second.toString().padLeft(2, '0')}.'
        '${timestamp.millisecond.toString().padLeft(3, '0')}';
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
                _filterMethod = null;
                _filterPath = '';
                _filterStatusMin = null;
                _filterStatusMax = null;
                _filterModel = '';
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter bar
          _LogFilterBar(
            filterMethod: _filterMethod,
            filterPath: _filterPath,
            filterStatusMin: _filterStatusMin,
            filterStatusMax: _filterStatusMax,
            filterModel: _filterModel,
            onFilterMethodChanged: (v) => setState(() => _filterMethod = v),
            onFilterPathChanged: (v) => setState(() => _filterPath = v),
            onFilterStatusMinChanged: (v) =>
                setState(() => _filterStatusMin = v),
            onFilterStatusMaxChanged: (v) =>
                setState(() => _filterStatusMax = v),
            onFilterModelChanged: (v) => setState(() => _filterModel = v),
          ),
          // Log data table
          Expanded(
            child: _buildLogContent(logState, filteredEntries),
          ),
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
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontFamily: 'monospace'),
                      ),
                    ),
                    DataCell(
                      _MethodBadge(method: entry.method),
                    ),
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
                    DataCell(
                      _StatusBadge(status: entry.status),
                    ),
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
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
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

/// Filter bar with method, path, status range, and model filters.
class _LogFilterBar extends StatelessWidget {
  final String? filterMethod;
  final String filterPath;
  final int? filterStatusMin;
  final int? filterStatusMax;
  final String filterModel;

  final void Function(String?) onFilterMethodChanged;
  final void Function(String) onFilterPathChanged;
  final void Function(int?) onFilterStatusMinChanged;
  final void Function(int?) onFilterStatusMaxChanged;
  final void Function(String) onFilterModelChanged;

  const _LogFilterBar({
    required this.filterMethod,
    required this.filterPath,
    required this.filterStatusMin,
    required this.filterStatusMax,
    required this.filterModel,
    required this.onFilterMethodChanged,
    required this.onFilterPathChanged,
    required this.onFilterStatusMinChanged,
    required this.onFilterStatusMaxChanged,
    required this.onFilterModelChanged,
  });

  bool get _hasFilters =>
      filterMethod != null ||
      filterPath.isNotEmpty ||
      filterStatusMin != null ||
      filterStatusMax != null ||
      filterModel.isNotEmpty;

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
          // Method filter
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                hint: const Text('Method'),
                value: filterMethod,
                isDense: true,
                items: const [
                  DropdownMenuItem(value: null, child: Text('All')),
                  DropdownMenuItem(value: 'GET', child: Text('GET')),
                  DropdownMenuItem(value: 'POST', child: Text('POST')),
                  DropdownMenuItem(value: 'PUT', child: Text('PUT')),
                  DropdownMenuItem(value: 'DELETE', child: Text('DELETE')),
                ],
                onChanged: onFilterMethodChanged,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Path filter
          Expanded(
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Path',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              onChanged: onFilterPathChanged,
            ),
          ),
          const SizedBox(width: 8),
          // Status range
          SizedBox(
            width: 50,
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Min',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              ),
              keyboardType: TextInputType.number,
              onChanged: (v) =>
                  onFilterStatusMinChanged(v.isEmpty ? null : int.tryParse(v)),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 50,
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Max',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              ),
              keyboardType: TextInputType.number,
              onChanged: (v) =>
                  onFilterStatusMaxChanged(v.isEmpty ? null : int.tryParse(v)),
            ),
          ),
          const SizedBox(width: 8),
          // Model filter
          Expanded(
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Model',
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              onChanged: onFilterModelChanged,
            ),
          ),
          // Clear filters button
          if (_hasFilters)
            TextButton(
              onPressed: () {
                onFilterMethodChanged(null);
                onFilterPathChanged('');
                onFilterStatusMinChanged(null);
                onFilterStatusMaxChanged(null);
                onFilterModelChanged('');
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
    _fadeAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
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

/// Method badge with color coding.
class _MethodBadge extends StatelessWidget {
  final String method;

  const _MethodBadge({required this.method});

  Color get _color {
    switch (method.toUpperCase()) {
      case 'GET':
        return Colors.green;
      case 'POST':
        return Colors.blue;
      case 'PUT':
        return Colors.orange;
      case 'DELETE':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        method,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _color,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }
}

/// Status badge with color coding.
class _StatusBadge extends StatelessWidget {
  final int status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status >= 500
        ? Colors.red
        : status >= 400
            ? Colors.amber
            : Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$status',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }
}

/// Banner shown at bottom when new entries arrive but auto-scroll is off.
class _NewEntriesBanner extends StatelessWidget {
  final int count;
  final VoidCallback onScroll;

  const _NewEntriesBanner({
    required this.count,
    required this.onScroll,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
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

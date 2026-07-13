import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/log_inspect.dart';
import '../../providers/api_client_provider.dart';
import '../../services/log_service.dart';

/// Modal screen that shows the captured pre-plugin request/response
/// bodies for a single log entry. Mirrors the upstream web admin's
/// "Inspect Log Entry" modal: meta grid at top, two sections (raw
/// request, raw downstream response), JSON pretty-print, copy buttons.
class LogInspectScreen extends ConsumerStatefulWidget {
  final int logId;

  const LogInspectScreen({super.key, required this.logId});

  @override
  ConsumerState<LogInspectScreen> createState() => _LogInspectScreenState();
}

class _LogInspectScreenState extends ConsumerState<LogInspectScreen> {
  late Future<LogInspect> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<LogInspect> _load() {
    final client = ref.read(apiClientProvider);
    return LogService(client).getInspect(widget.logId);
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Inspect Log #${widget.logId}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
            tooltip: 'Reload',
          ),
        ],
      ),
      body: FutureBuilder<LogInspect>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorView(
              message: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final data = snapshot.data!;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MetaPanel(data: data),
                const SizedBox(height: 16),
                _BodySection(
                  title: 'Raw client request (before plugins)',
                  body: data.request,
                ),
                const SizedBox(height: 16),
                _BodySection(
                  title: 'Raw downstream response (before plugins)',
                  body: data.response,
                ),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to Logs'),
                  onPressed: () => context.pop(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MetaPanel extends StatelessWidget {
  final LogInspect data;
  const _MetaPanel({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <(String, String)>[
      ('ID', data.id.toString()),
      ('Method', data.method),
      ('Path', data.path),
      ('Status', data.status?.toString() ?? ''),
      ('Model', data.model ?? ''),
      ('Resolved', data.resolvedModel ?? ''),
      ('Downstream', data.downstreamName ?? data.downstreamId ?? ''),
      ('Client IP', data.clientIp ?? ''),
      ('Captured at', data.timestamp),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Request Metadata',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ...rows
                .where((r) => r.$2.isNotEmpty)
                .map(
                  (r) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            r.$1,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            r.$2,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _BodySection extends StatelessWidget {
  final String title;
  final LogInspectBody body;

  const _BodySection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contentType = body.contentType ?? '';
    final text = body.body ?? '';
    final isJson = contentType.toLowerCase().contains('application/json');
    final isSse = contentType.toLowerCase().contains('text/event-stream');
    final pretty = isJson ? _prettyPrintJson(text) ?? text : text;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (contentType.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      contentType,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ),
                if (body.truncated == true) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.2),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.6),
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'truncated',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.amber.shade800,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                _CopyButton(text: text),
              ],
            ),
            const SizedBox(height: 12),
            if (text.isEmpty)
              Text(
                '(no body captured)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: SelectableText(
                  pretty,
                  style: TextStyle(
                    fontFamily: isSse ? 'monospace' : null,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String? _prettyPrintJson(String s) {
    try {
      final decoded = jsonDecode(s);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return null;
    }
  }
}

class _CopyButton extends StatefulWidget {
  final String text;
  const _CopyButton({required this.text});

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    if (widget.text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: _copy,
      icon: Icon(_copied ? Icons.check : Icons.copy, size: 16),
      label: Text(_copied ? 'Copied' : 'Copy'),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCaptureOff = message.contains('404');
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.info_outline,
            size: 48,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            isCaptureOff
                ? 'No captured payload for this log entry.'
                : 'Failed to load: $message',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          if (isCaptureOff) ...[
            const SizedBox(height: 8),
            Text(
              'Either capture is disabled (Settings → Payload Capture), or '
              'this entry has aged out of the in-memory cache.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}
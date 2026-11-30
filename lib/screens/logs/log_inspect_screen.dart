import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../../models/log_inspect.dart';
import '../../models/usage_block.dart';
import '../../providers/api_client_provider.dart';
import '../../services/inspect_parser.dart';
import '../../services/log_service.dart';
import '../../utils/decode_format.dart';
import '../../widgets/custom_window_title_bar.dart';
import '../../widgets/inspect_image.dart';
import '../../widgets/inspect_markdown.dart';
import '../../core/fonts.dart';

/// Modal screen that shows the captured pre-plugin request/response
/// bodies for a single log entry. Mirrors the upstream web admin's
/// Inspect Log Entry modal:
///
///   - Meta grid (Method, Path, Status, Model, Resolved, Downstream,
///     Client IP, Captured at)
///   - Two tabs: Parsed, Raw
///   - Parsed view re-assembles SSE streams and renders text / thinking /
///     tool calls per API format (OpenAI Chat Completions, OpenAI
///     Responses, Anthropic, Gemini)
///   - Markdown toggle renders text bodies through flutter_markdown_plus
///     (bold / code / lists) instead of plain text
///   - 404 error view detects capture-off state
class LogInspectScreen extends ConsumerStatefulWidget {
  final int logId;

  const LogInspectScreen({super.key, required this.logId});

  @override
  ConsumerState<LogInspectScreen> createState() => _LogInspectScreenState();
}

class _LogInspectScreenState extends ConsumerState<LogInspectScreen>
    with SingleTickerProviderStateMixin {
  static final _isDesktopOS =
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  late Future<LogInspect> _future;
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _tab = TabController(length: 2, vsync: this);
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
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          if (_isDesktopOS) const CustomWindowTitleBar(),
          Expanded(child: _buildInspector(context)),
        ],
      ),
    );
  }

  Widget _buildInspector(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.logInspectTitle(widget.logId)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
            tooltip: context.l10n.logInspectReload,
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          tabs: [
            Tab(text: context.l10n.logInspectTabParsed),
            Tab(text: context.l10n.logInspectTabRaw),
          ],
        ),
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
          return TabBarView(
            controller: _tab,
            children: [
              _ParsedTab(data: data),
              _RawTab(data: data),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================================
// Meta grid
// ============================================================================

class _MetaPanel extends StatelessWidget {
  final LogInspect data;
  const _MetaPanel({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final rows = <(String, String)>[
      (l10n.logInspectMetaMethod, data.method),
      (l10n.logInspectMetaPath, data.path),
      (l10n.logInspectMetaStatus, data.status?.toString() ?? ''),
      (l10n.logInspectMetaModel, data.model ?? ''),
      (l10n.logInspectMetaResolved, data.resolvedModel ?? ''),
      (
        l10n.logInspectMetaProvider,
        data.downstreamName ?? data.downstreamId ?? '',
      ),
      (l10n.logInspectMetaClientIp, data.clientIp ?? ''),
      (l10n.logInspectMetaCapturedAt, data.timestamp),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.logInspectRequestMetadata,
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
                              fontFamily: monoFontFamily,
                              fontFamilyFallback: kMonoFontFamilyFallback,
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

// ============================================================================
// Parsed tab
// ============================================================================

class _ParsedTab extends StatefulWidget {
  final LogInspect data;
  const _ParsedTab({required this.data});

  @override
  State<_ParsedTab> createState() => _ParsedTabState();
}

class _ParsedTabState extends State<_ParsedTab> {
  bool _markdown = true;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MetaPanel(data: widget.data),
          const SizedBox(height: 16),
          Row(
            children: [
              Switch(
                value: _markdown,
                onChanged: (v) => setState(() => _markdown = v),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.logInspectRenderMarkdown,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ParsedSection(
            title: context.l10n.logInspectRequestParsed,
            body: widget.data.request,
            path: widget.data.path,
            kind: 'request',
            markdown: _markdown,
          ),
          const SizedBox(height: 16),
          _ParsedSection(
            title: context.l10n.logInspectResponseParsed,
            body: widget.data.response,
            path: widget.data.path,
            kind: 'response',
            markdown: _markdown,
            decodeTokensPerSecond: widget.data.decodeTokensPerSecond,
            // A streamed capture often has no usage block inside the body, so
            // fall back to the usage the daemon recorded beside it.
            usageFallback: _parsedUsageOf(widget.data.usage),
            usageScope: widget.data.usageScope,
          ),
          if (widget.data.isIntegration) ...[
            const SizedBox(height: 16),
            _IntegrationSection(data: widget.data, markdown: _markdown),
          ],
        ],
      ),
    );
  }
}

/// Public wrapper so the usage footer and its decode-speed gate can be
/// exercised without the screen's Riverpod data loading.
class InspectParsedSection extends StatefulWidget {
  final String title;
  final LogInspectBody body;
  final String path;
  final String kind;
  final bool markdown;
  final double? decodeTokensPerSecond;
  final ParsedUsage? usageFallback;
  final String? usageScope;

  const InspectParsedSection({
    super.key,
    required this.title,
    required this.body,
    required this.path,
    required this.kind,
    this.markdown = true,
    this.decodeTokensPerSecond,
    this.usageFallback,
    this.usageScope,
  });

  @override
  State<InspectParsedSection> createState() => _InspectParsedSectionState();
}

class _InspectParsedSectionState extends State<InspectParsedSection> {
  @override
  Widget build(BuildContext context) => _ParsedSection(
    title: widget.title,
    body: widget.body,
    path: widget.path,
    kind: widget.kind,
    markdown: widget.markdown,
    decodeTokensPerSecond: widget.decodeTokensPerSecond,
    usageFallback: widget.usageFallback,
    usageScope: widget.usageScope,
  );
}

class _ParsedSection extends StatefulWidget {
  final String title;
  final LogInspectBody body;
  final String path;
  final String kind;
  final bool markdown;
  final double? decodeTokensPerSecond;

  /// Usage recorded beside the body. Used only when the body itself yields no
  /// usage, matching the daemon inspector's `usage || metadata.usage`.
  final ParsedUsage? usageFallback;
  final String? usageScope;

  const _ParsedSection({
    required this.title,
    required this.body,
    required this.path,
    required this.kind,
    required this.markdown,
    this.decodeTokensPerSecond,
    this.usageFallback,
    this.usageScope,
  });

  @override
  State<_ParsedSection> createState() => _ParsedSectionState();
}

class _ParsedSectionState extends State<_ParsedSection> {
  ParsedView? _view;

  /// The footer is a decode-speed readout, which is meaningless for an
  /// integration summary: its usage is repeated from the generations it wraps.
  bool get showDecodeSpeed => kind == 'response' && widget.usageScope != 'task';

  String get title => widget.title;
  LogInspectBody get body => widget.body;
  String get path => widget.path;
  String get kind => widget.kind;
  bool get markdown => widget.markdown;

  @override
  void didUpdateWidget(covariant _ParsedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.body.body != body.body ||
        oldWidget.body.contentType != body.contentType ||
        oldWidget.path != path ||
        oldWidget.kind != kind) {
      _view = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final header = Row(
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
        if (body.contentType?.isNotEmpty ?? false)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              body.contentType!,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
      ],
    );

    Widget child;
    if ((body.body ?? '').isEmpty) {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.logInspectNoBody,
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (kind == 'response' &&
              (widget.usageFallback != null || showDecodeSpeed)) ...[
            const SizedBox(height: 8),
            _UsageFooter(
              usage: widget.usageFallback ?? _emptyUsage,
              showDecodeSpeed: showDecodeSpeed,
              decodeTokensPerSecond: widget.decodeTokensPerSecond,
            ),
          ],
        ],
      );
    } else {
      final isStreaming = (body.contentType ?? '').toLowerCase().contains(
        'text/event-stream',
      );
      final view = _view ??= buildParsedView(
        rawBody: body.body!,
        path: path,
        kind: kind,
        isStreaming: isStreaming,
      );
      child = _ParsedViewRenderer(
        view: view,
        markdown: markdown,
        truncated: body.truncated ?? false,
        showDecodeSpeed: showDecodeSpeed,
        decodeTokensPerSecond: widget.decodeTokensPerSecond,
        usageFallback: widget.usageFallback,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [header, const SizedBox(height: 12), child],
        ),
      ),
    );
  }
}

/// Render a parsed view (request sections OR response message list)
/// using the canonical widget tree. Walks the sections in order so the
/// tools[] array lands at the position it occupies in the raw body.
class _ParsedViewRenderer extends StatelessWidget {
  final ParsedView view;
  final bool markdown;
  final bool truncated;
  final bool showDecodeSpeed;
  final double? decodeTokensPerSecond;

  /// Usage recorded beside the body, used when the body itself carries none.
  /// The daemon's inspector does the same (`usage || metadata.usage`), which is
  /// why a streamed capture otherwise shows a decode speed but no token counts.
  final ParsedUsage? usageFallback;

  const _ParsedViewRenderer({
    required this.view,
    required this.markdown,
    this.truncated = false,
    this.showDecodeSpeed = false,
    this.decodeTokensPerSecond,
    this.usageFallback,
  });

  /// Body-derived usage wins; the recorded block is only a fallback.
  ParsedUsage get _usage => view.usage ?? usageFallback ?? _emptyUsage;

  /// Token counts come from `usage || metadata.usage` regardless of scope; a
  /// task summary still reports real totals. Only the decode segment is gated,
  /// because that is the measurement a task total would double count.
  bool get _hasUsage =>
      view.usage != null || usageFallback != null || showDecodeSpeed;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    if (truncated || !view.complete) {
      children.add(
        _IncompleteNotice(truncated: truncated, complete: view.complete),
      );
      children.add(const SizedBox(height: 8));
    }
    if (view.format == null) {
      children.add(
        _fallback(context, context.l10n.logInspectParserUnavailable),
      );
      if (_hasUsage) {
        children.add(
          _UsageFooter(
            usage: _usage,
            showDecodeSpeed: showDecodeSpeed,
            decodeTokensPerSecond: decodeTokensPerSecond,
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    if (view.sections != null && view.sections!.isNotEmpty) {
      for (final sec in view.sections!) {
        children.add(_renderSection(context, sec));
        children.add(const SizedBox(height: 12));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    if (view.messages != null && view.messages!.isNotEmpty) {
      for (final m in view.messages!) {
        children.add(_renderMessage(context, m));
      }
      if (_hasUsage) {
        children.add(const SizedBox(height: 8));
        children.add(
          _UsageFooter(
            usage: _usage,
            showDecodeSpeed: showDecodeSpeed,
            decodeTokensPerSecond: decodeTokensPerSecond,
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    children.add(_fallback(context, context.l10n.logInspectNoParsedContent));
    if (_hasUsage) {
      children.add(
        _UsageFooter(
          usage: _usage,
          showDecodeSpeed: showDecodeSpeed,
          decodeTokensPerSecond: decodeTokensPerSecond,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _renderSection(BuildContext context, InspectSection sec) {
    return switch (sec) {
      SystemSection(:final content) => Column(
        children: [for (final b in content) _renderBlock(context, b)],
      ),
      ToolsSection(:final tools) => _ToolsList(
        tools: tools,
        markdown: markdown,
      ),
      MessagesSection(:final messages, :final usage) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in messages) _renderMessage(context, m),
          if (usage != null) ...[
            const SizedBox(height: 8),
            _UsageFooter(
              usage: usage,
              showDecodeSpeed: showDecodeSpeed,
              decodeTokensPerSecond: decodeTokensPerSecond,
            ),
          ],
        ],
      ),
      JsonSection(:final label, :final value) => _JsonSection(
        label: label,
        value: value,
      ),
    };
  }

  Widget _renderMessage(BuildContext context, ParsedMessage m) {
    var blocks = [
      ...normaliseContentBlocks(m.content),
      ...normaliseToolCalls(m.toolCalls),
    ];
    // OpenAI Chat tool results arrive as role:"tool" messages with a plain
    // string content and a tool_call_id sibling. Render them through the
    // tool_result block path so they get the same labelled header as
    // Anthropic tool_result blocks, instead of a bare text block.
    if (m.role == 'tool' &&
        (m.toolCallId ?? '').isNotEmpty &&
        blocks.isNotEmpty &&
        !blocks.any((b) => b is ToolResultBlock)) {
      blocks = [
        ToolResultBlock(
          toolUseId: m.toolCallId!,
          isError: false,
          content: m.content is String
              ? m.content
              : blocks.whereType<TextBlock>().map((b) => b.text).join('\n'),
        ),
      ];
    }
    if (blocks.isEmpty) {
      return _MessageCard(
        role: m.role,
        child: Text(context.l10n.logInspectEmptyBlock),
      );
    }
    return _MessageCard(
      role: m.role,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final block in blocks) ...[
            _renderBlock(context, block),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _renderBlock(BuildContext context, ParsedContentBlock block) {
    return switch (block) {
      TextBlock(:final text) => _TextBlockView(text: text, markdown: markdown),
      ThinkingBlock(:final thinking) => _ThinkingBlockView(
        thinking: thinking,
        markdown: markdown,
      ),
      ToolUseBlock(:final name, :final input) => _ToolUseBlockView(
        name: name,
        input: input,
      ),
      ToolResultBlock(:final toolUseId, :final isError, :final content) =>
        // Tool result content is opaque to the renderer (bash output, JSON,
        // stack traces, etc.), so don't push it through MarkdownBody — that
        // would mangle patterns like `#`, `*`, `_`, and collapse newlines.
        _ToolResultBlockView(
          toolUseId: toolUseId,
          isError: isError,
          content: content,
          markdown: false,
        ),
      ImageBlock(:final url) => InspectImage(url: url),
      SystemReminderBlock(:final tag, :final label, :final text) =>
        _SystemReminderBlockView(
          tag: tag,
          label: label,
          text: text,
          markdown: markdown,
        ),
      RawBlock(:final value) => _JsonSection(label: '', value: value),
    };
  }

  Widget _fallback(BuildContext context, String note) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
      ),
      child: Text(note, style: theme.textTheme.bodySmall),
    );
  }
}

class _MessageCard extends StatelessWidget {
  final String role;
  final Widget child;
  const _MessageCard({required this.role, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Two-tone palette mirrors the web admin's Inspect modal:
    // - assistant: purple header bar
    // - user: blue header bar
    // Tints scale with brightness so dark mode stays legible.
    final isDark = theme.brightness == Brightness.dark;
    final palette = switch (role) {
      'assistant' => (
        accent: isDark ? Colors.purple.shade200 : const Color(0xFF5E35B1),
        tint: isDark
            ? Colors.purple.shade900.withValues(alpha: 0.35)
            : const Color(0xFFEDE7F6),
      ),
      'user' => (
        accent: isDark ? Colors.blue.shade200 : const Color(0xFF1565C0),
        tint: isDark
            ? Colors.blue.shade900.withValues(alpha: 0.35)
            : const Color(0xFFE3F2FD),
      ),
      'system' => (
        accent: isDark ? Colors.teal.shade200 : const Color(0xFF00695C),
        tint: isDark
            ? Colors.teal.shade900.withValues(alpha: 0.35)
            : const Color(0xFFE0F2F1),
      ),
      _ => (
        accent: theme.colorScheme.onSurface.withValues(alpha: 0.7),
        tint: theme.colorScheme.surfaceContainerHighest,
      ),
    };
    final label = role.toUpperCase();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: palette.accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            color: palette.tint,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: palette.accent,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: isDark ? Colors.black : Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Inline notice shown above a parsed view when the upstream capture
/// buffer cut off the body or the SSE stream was incomplete. Mirrors
/// the warning chip upstream renders at the top of the modal.
class _IncompleteNotice extends StatelessWidget {
  final bool truncated;
  final bool complete;
  const _IncompleteNotice({required this.truncated, required this.complete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String label;
    if (truncated) {
      label = context.l10n.logInspectTruncatedNotice;
    } else if (!complete) {
      label = context.l10n.logInspectIncompleteNotice;
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber,
            size: 18,
            color: scheme.onTertiaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onTertiaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TextBlockView extends StatelessWidget {
  final String text;
  final bool markdown;

  /// Base style for the body text. Callers pass [monoStyle] when the payload
  /// should keep its column alignment; omitting it keeps the default UI face.
  final TextStyle? baseStyle;
  const _TextBlockView({
    required this.text,
    required this.markdown,
    this.baseStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (markdown) {
      return InspectMarkdown(data: text);
    }
    if (text.length > 24000) {
      return _PagedInspectText(
        text: text,
        style: baseStyle ?? theme.textTheme.bodyMedium,
      );
    }
    return SelectableText(text, style: baseStyle ?? theme.textTheme.bodyMedium);
  }
}

class _PagedInspectText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  const _PagedInspectText({required this.text, this.style});
  @override
  State<_PagedInspectText> createState() => _PagedInspectTextState();
}

class _PagedInspectTextState extends State<_PagedInspectText> {
  int page = 0;
  static const size = 12000;
  @override
  void didUpdateWidget(covariant _PagedInspectText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final count = (widget.text.length / size).ceil();
    final start = page * size;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            IconButton(
              tooltip: context.l10n.logInspectPreviousPage,
              onPressed: page == 0 ? null : () => setState(() => page--),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(context.l10n.logInspectPageOf(page + 1, count)),
            IconButton(
              tooltip: context.l10n.logInspectNextPage,
              onPressed: page + 1 >= count
                  ? null
                  : () => setState(() => page++),
              icon: const Icon(Icons.chevron_right),
            ),
            TextButton.icon(
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: widget.text)),
              icon: const Icon(Icons.copy, size: 16),
              label: Text(context.l10n.logInspectCopyFullText),
            ),
          ],
        ),
        SelectableText(
          widget.text.substring(
            start,
            (start + size).clamp(0, widget.text.length),
          ),
          key: ValueKey(page),
          style: widget.style,
        ),
      ],
    );
  }
}

class _ThinkingBlockView extends StatefulWidget {
  final String thinking;
  final bool markdown;
  const _ThinkingBlockView({required this.thinking, required this.markdown});

  @override
  State<_ThinkingBlockView> createState() => _ThinkingBlockViewState();
}

class _ThinkingBlockViewState extends State<_ThinkingBlockView> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    _open ? Icons.expand_more : Icons.chevron_right,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    context.l10n.logInspectThinking,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: _TextBlockView(
                text: widget.thinking,
                markdown: widget.markdown,
              ),
            ),
        ],
      ),
    );
  }
}

class _ToolUseBlockView extends StatelessWidget {
  final String name;
  final Object? input;
  const _ToolUseBlockView({required this.name, required this.input});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pretty = _formatInput(input);
    // Tool call uses a fixed amber/orange tone (matches the web admin's
    // Inspect modal) instead of the user-chosen accent seed, so the
    // semantic role stays consistent across themes.
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFFFB74D) : const Color(0xFFd49e00);
    final neutralSurface = isDark
        ? const Color(0xFF252525)
        : const Color(0xFFF6F8FA);
    final neutralBorder = isDark
        ? const Color(0xFF555555)
        : const Color(0xFFC7C7C7);
    return Container(
      decoration: BoxDecoration(
        color: neutralSurface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: neutralBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Text(
              context.l10n.logInspectToolCall(name),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.bold,
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: SelectableText(
              pretty,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatInput(Object? input) {
    if (input == null) return '';
    if (input is String) return input;
    try {
      return const JsonEncoder.withIndent('  ').convert(input);
    } catch (_) {
      return input.toString();
    }
  }
}

class _ToolResultBlockView extends StatelessWidget {
  final String toolUseId;
  final bool isError;
  final Object? content;
  final bool markdown;

  const _ToolResultBlockView({
    required this.toolUseId,
    required this.isError,
    required this.content,
    required this.markdown,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Success uses a fixed green palette and error a fixed red palette
    // (both modeled on the web admin's Inspect modal). Each tint scales
    // with brightness so dark mode stays legible instead of rendering as a
    // near-white wash over the dark surface.
    final isDark = theme.brightness == Brightness.dark;
    final Color accent;
    final Color background;
    if (isError) {
      accent = isDark ? const Color(0xFFFF6B7A) : const Color(0xFFdc3545);
      background = isDark ? const Color(0x33dc3545) : const Color(0xFFfdf3f4);
    } else {
      accent = isDark ? const Color(0xFF5BD8A0) : const Color(0xFF056046);
      background = isDark ? const Color(0x33056046) : const Color(0xFFF4FBF5);
    }
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Row(
              children: [
                Text(
                  isError
                      ? context.l10n.logInspectToolResultError
                      : context.l10n.logInspectToolResult,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                    fontFamily: monoFontFamily,
                    fontFamilyFallback: kMonoFontFamilyFallback,
                  ),
                ),
                if (toolUseId.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    toolUseId,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      fontFamily: monoFontFamily,
                      fontFamilyFallback: kMonoFontFamilyFallback,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: _ToolResultViewport(child: _renderContent(context, theme)),
          ),
        ],
      ),
    );
  }

  Widget _renderContent(BuildContext context, ThemeData theme) {
    if (content == null || content == '') {
      return Text(
        context.l10n.logInspectEmptyResult,
        style: theme.textTheme.bodySmall?.copyWith(
          fontStyle: FontStyle.italic,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      );
    }
    if (content is String) {
      return _TextBlockView(
        text: content as String,
        markdown: markdown,
        baseStyle: monoStyle(Theme.of(context).textTheme.bodyMedium),
      );
    }
    if (content is List) {
      final widgets = <Widget>[];
      for (final c in content as List) {
        if (c == null) continue;
        if (c is String) {
          widgets.add(
            _TextBlockView(
              text: c,
              markdown: markdown,
              baseStyle: monoStyle(Theme.of(context).textTheme.bodyMedium),
            ),
          );
        } else if (c is Map) {
          if (c['type'] == 'text' || c['text'] != null) {
            widgets.add(
              _TextBlockView(
                text: (c['text'] as String?) ?? '',
                markdown: markdown,
                baseStyle: monoStyle(Theme.of(context).textTheme.bodyMedium),
              ),
            );
          } else if (looksLikeImagePart(c)) {
            widgets.add(InspectImage(url: resolveImageReference(c)));
          } else {
            widgets.add(_JsonSection(label: '', value: c));
          }
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widgets,
      );
    }
    return _JsonSection(label: '', value: content!);
  }
}

class _ToolResultViewport extends StatefulWidget {
  static const _maxHeight = 320.0;

  final Widget child;
  const _ToolResultViewport({required this.child});

  @override
  State<_ToolResultViewport> createState() => _ToolResultViewportState();
}

class _ToolResultViewportState extends State<_ToolResultViewport> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxHeight: _ToolResultViewport._maxHeight,
      ),
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scrollController,
          child: widget.child,
        ),
      ),
    );
  }
}

class _SystemReminderBlockView extends StatefulWidget {
  final String tag;
  final String label;
  final String text;
  final bool markdown;
  const _SystemReminderBlockView({
    required this.tag,
    required this.label,
    required this.text,
    required this.markdown,
  });

  @override
  State<_SystemReminderBlockView> createState() =>
      _SystemReminderBlockViewState();
}

class _SystemReminderBlockViewState extends State<_SystemReminderBlockView> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    _open ? Icons.expand_more : Icons.chevron_right,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    widget.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.tertiary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: _TextBlockView(
                text: widget.text,
                markdown: widget.markdown,
              ),
            ),
        ],
      ),
    );
  }
}

class _UsageFooter extends StatelessWidget {
  final ParsedUsage usage;
  final bool showDecodeSpeed;
  final double? decodeTokensPerSecond;
  const _UsageFooter({
    required this.usage,
    this.showDecodeSpeed = false,
    this.decodeTokensPerSecond,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final counts = [
      (usage.inputTokens, l10n.logInspectUsageIn),
      (usage.outputTokens, l10n.logInspectUsageOut),
      (usage.cacheReadInputTokens, l10n.logInspectUsageCached),
    ];
    final numberStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurface,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < counts.length; i++) ...[
              if (i > 0) const TextSpan(text: ' · '),
              TextSpan(
                text: '${counts[i].$1 ?? l10n.logInspectNotAvailable}',
                style: numberStyle,
              ),
              TextSpan(text: ' ${counts[i].$2}'),
            ],
            if (showDecodeSpeed) ...[
              const TextSpan(text: ' · '),
              TextSpan(
                text: formatDecodeSpeed(
                  decodeTokensPerSecond,
                ).replaceFirst(' tok/s', ''),
                style: numberStyle,
              ),
              TextSpan(text: l10n.logInspectDecodeSuffix),
            ],
          ],
        ),
        style: theme.textTheme.bodySmall?.copyWith(
          fontFamily: monoFontFamily,
          fontFamilyFallback: kMonoFontFamilyFallback,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

class _JsonSection extends StatelessWidget {
  final String label;
  final Object value;
  const _JsonSection({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String pretty;
    try {
      pretty = const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      pretty = value.toString();
    }
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: SelectableText(
              pretty,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Raw tab
// ============================================================================

class _RawTab extends StatelessWidget {
  final LogInspect data;
  const _RawTab({required this.data});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MetaPanel(data: data),
          const SizedBox(height: 16),
          _BodySection(
            title: context.l10n.logInspectRawClientRequest,
            body: data.request,
          ),
          const SizedBox(height: 16),
          _BodySection(
            // For an integration the stored body is the client-facing
            // projection, not the provider's own response.
            title: data.isIntegration
                ? context.l10n.logInspectRawClientResponse
                : context.l10n.logInspectRawProviderResponse,
            body: data.response,
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.arrow_back),
            label: Text(context.l10n.logInspectBackToLogs),
            onPressed: () => context.pop(),
          ),
        ],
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
    final isSse =
        contentType.toLowerCase().contains('text/event-stream') ||
        looksLikeSse(text);
    final pretty = isJson && !isSse ? _prettyPrintJson(text) ?? text : text;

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
                        fontFamily: monoFontFamily,
                        fontFamilyFallback: kMonoFontFamilyFallback,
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
                      context.l10n.logInspectTruncated,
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
                context.l10n.logInspectNoBody,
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
                child: pretty.length > 24000
                    ? _PagedInspectText(
                        text: pretty,
                        style: TextStyle(
                          fontFamily: isSse ? 'monospace' : null,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      )
                    : SelectableText(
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
      label: Text(
        _copied ? context.l10n.logInspectCopied : context.l10n.logInspectCopy,
      ),
    );
  }
}

class _ToolsList extends StatelessWidget {
  final List<ParsedTool> tools;
  final bool markdown;
  const _ToolsList({required this.tools, required this.markdown});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Use a plain Column (not a ListView): the tools section is rendered
    // inside an outer SingleChildScrollView, so a nested ListView would
    // receive unbounded vertical constraints and assert at layout time.
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
                child: Text(
                  context.l10n.logInspectAvailableTools(tools.length),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (var index = 0; index < tools.length; index++)
                _ToolCard(
                  tool: tools[index],
                  markdown: markdown,
                  showTopBorder: index > 0,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolCard extends StatefulWidget {
  final ParsedTool tool;
  final bool markdown;
  final bool showTopBorder;
  const _ToolCard({
    required this.tool,
    required this.markdown,
    required this.showTopBorder,
  });

  @override
  State<_ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<_ToolCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desc = widget.tool.description;
    return Container(
      decoration: BoxDecoration(
        border: widget.showTopBorder
            ? Border(top: BorderSide(color: theme.colorScheme.outlineVariant))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _open ? Icons.expand_more : Icons.chevron_right,
                    size: 18,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    flex: 2,
                    child: Text(
                      widget.tool.name.isEmpty
                          ? context.l10n.logInspectUnnamedTool
                          : widget.tool.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontFamily: monoFontFamily,
                        fontFamilyFallback: kMonoFontFamilyFallback,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (desc.isNotEmpty)
                    Expanded(
                      flex: 5,
                      child: Text(
                        _shortDescription(desc),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (desc.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _TextBlockView(
                        text: desc,
                        markdown: widget.markdown,
                      ),
                    ),
                  if (widget.tool.schema is Map &&
                      (widget.tool.schema as Map).isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        context.l10n.logInspectInputSchema,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: SelectableText(
                        const JsonEncoder.withIndent(
                          '  ',
                        ).convert(widget.tool.schema),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: monoFontFamily,
                          fontFamilyFallback: kMonoFontFamilyFallback,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _shortDescription(String desc) {
    final s = desc.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length <= 120) return s;
    // Prefer a sentence boundary if it falls in the first 200 chars.
    final sentenceEnd = RegExp(r'[.!?]\s').firstMatch(s);
    if (sentenceEnd != null &&
        sentenceEnd.start > 30 &&
        sentenceEnd.start < 200) {
      return '${s.substring(0, sentenceEnd.start + 1)} …';
    }
    return '${s.substring(0, 117)}…';
  }
}

// ============================================================================
// Error / capture-off view
// ============================================================================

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
                ? context.l10n.logInspectNoPayload
                : context.l10n.logInspectLoadFailed(message),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          if (isCaptureOff) ...[
            const SizedBox(height: 8),
            Text(
              context.l10n.logInspectNoPayloadHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.refresh),
            label: Text(context.l10n.actionRetry),
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Integration (managed tool loop) details
// ============================================================================

const _emptyUsage = ParsedUsage(
  inputTokens: null,
  outputTokens: null,
  cacheReadInputTokens: null,
);

/// Bridges the recorded usage block into the renderer's normalised shape. The
/// two cache spellings are unified the same way `UsageBlock.cachedTotal` does.
ParsedUsage? _parsedUsageOf(UsageBlock? usage) {
  if (usage == null) return null;
  final cached = usage.cacheReadTokens ?? usage.cachedTokens;
  if (usage.inputTokens == null &&
      usage.outputTokens == null &&
      cached == null) {
    return null;
  }
  return ParsedUsage(
    inputTokens: usage.inputTokens,
    outputTokens: usage.outputTokens,
    cacheReadInputTokens: cached,
  );
}

/// Public wrapper so the section can be exercised without the screen's
/// data-loading scaffold (the screen itself fetches through Riverpod).
class InspectIntegrationSection extends StatelessWidget {
  final LogInspect data;
  final bool markdown;

  const InspectIntegrationSection({
    super.key,
    required this.data,
    this.markdown = true,
  });

  @override
  Widget build(BuildContext context) =>
      _IntegrationSection(data: data, markdown: markdown);
}

/// The daemon's "Integration details" view: one collapsible block per round.
///
/// Only [LogFlowEvent.renderedKinds] are shown. `tool_call`, `recovery` and
/// replayed events are deliberately omitted — the call is already visible in the
/// generation request, and recoveries are transport detail — but an `error`
/// event gets its own block because it explains why the run stopped.
class _IntegrationSection extends StatelessWidget {
  final LogInspect data;
  final bool markdown;

  const _IntegrationSection({required this.data, required this.markdown});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final flow = data.flow ?? const <LogFlowEvent>[];
    final errors = flow.where((e) => e.kind == LogFlowEvent.errorKind).toList();
    // Group the rendered events by round, preserving first-seen order so a
    // partially captured flow still reads in execution order.
    final rounds = <int, List<LogFlowEvent>>{};
    for (final event in flow) {
      if (!LogFlowEvent.renderedKinds.contains(event.kind)) continue;
      rounds.putIfAbsent(event.generation, () => []).add(event);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.logInspectIntegrationDetails,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (data.usageScope == 'task')
                  Text(
                    context.l10n.logInspectUsageTaskTotal,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
              ],
            ),
            if (data.flowTruncated == true) ...[
              const SizedBox(height: 8),
              Text(
                context.l10n.logInspectFlowTruncated,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            for (final entry in rounds.entries)
              _IntegrationRound(
                generation: entry.key,
                events: entry.value,
                markdown: markdown,
                initiallyExpanded: rounds.length == 1,
              ),
            if (errors.isNotEmpty) ...[
              const SizedBox(height: 8),
              _IntegrationErrorCard(errors: errors),
            ],
            if (rounds.isEmpty && errors.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                context.l10n.logInspectNoEvents,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            if (data.taskId != null ||
                data.executionId != null ||
                data.inferenceId != null) ...[
              const SizedBox(height: 12),
              _MetaRow(
                label: context.l10n.logInspectMetaTask,
                value: data.taskId,
              ),
              _MetaRow(
                label: context.l10n.logInspectMetaExecution,
                value: data.executionId,
              ),
              _MetaRow(
                label: context.l10n.logInspectMetaInference,
                value: data.inferenceId,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String? value;

  const _MetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final text = value;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntegrationErrorCard extends StatelessWidget {
  final List<LogFlowEvent> errors;

  const _IntegrationErrorCard({required this.errors});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.logInspectRequestFailed,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.error,
            ),
          ),
          for (final event in errors)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(
                event.error ?? context.l10n.logInspectNoErrorDetail,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One "Round N" block: the generation request, the generation response, and the
/// tool results produced by that round.
class _IntegrationRound extends StatelessWidget {
  final int generation;
  final List<LogFlowEvent> events;
  final bool markdown;
  final bool initiallyExpanded;

  const _IntegrationRound({
    required this.generation,
    required this.events,
    required this.markdown,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Consecutive tool results belong to one tool call, so they are clustered
    // into a single card instead of a card per result.
    final clusters = <List<LogFlowEvent>>[];
    for (final event in events) {
      if (event.kind == LogFlowEvent.toolResult &&
          clusters.isNotEmpty &&
          clusters.last.first.kind == LogFlowEvent.toolResult) {
        clusters.last.add(event);
      } else {
        clusters.add([event]);
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('round-$generation'),
          initiallyExpanded: initiallyExpanded,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(left: 8, bottom: 8),
          title: Text(
            context.l10n.logInspectRound(generation),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            context.l10n.logInspectEventCount(events.length),
            style: theme.textTheme.labelSmall,
          ),
          children: [
            for (final cluster in clusters)
              if (cluster.first.kind == LogFlowEvent.toolResult)
                _IntegrationToolResults(events: cluster)
              else
                _IntegrationBodyCard(
                  label: cluster.first.kind == LogFlowEvent.generationRequest
                      ? context.l10n.logInspectLabelRequest
                      : context.l10n.logInspectLabelResponse,
                  event: cluster.first,
                  markdown: markdown,
                ),
          ],
        ),
      ),
    );
  }
}

/// A generation request or response, rendered with the existing parsed renderer.
/// A generation always uses `chat_completions`, so the format is a constant
/// rather than a guess derived from the client's URL.
class _IntegrationBodyCard extends StatelessWidget {
  final String label;
  final LogFlowEvent event;
  final bool markdown;

  const _IntegrationBodyCard({
    required this.label,
    required this.event,
    required this.markdown,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = event.body ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (event.truncated)
                Text(
                  context.l10n.logInspectTruncated,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (body.isEmpty)
            Text(
              context.l10n.logInspectNoBody,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            )
          else
            _ParsedViewRenderer(
              view: buildParsedView(
                rawBody: body,
                path: '/v1/chat/completions',
                kind: event.kind == LogFlowEvent.generationResponse
                    ? 'response'
                    : 'request',
                isStreaming: false,
              ),
              markdown: markdown,
            ),
        ],
      ),
    );
  }
}

/// One card for a run of consecutive tool results.
class _IntegrationToolResults extends StatelessWidget {
  final List<LogFlowEvent> events;

  const _IntegrationToolResults({required this.events});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            events.length == 1
                ? context.l10n.logInspectToolResult
                : context.l10n.logInspectToolResults(events.length),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final event in events) ...[
            const SizedBox(height: 6),
            if (event.toolName != null && event.toolName!.isNotEmpty)
              Text(
                event.toolName!,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            SelectableText(
              (event.body ?? '').isEmpty
                  ? context.l10n.logInspectEmptyResult
                  : event.body!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

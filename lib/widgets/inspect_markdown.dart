import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart' as math;
import 'package:markdown/markdown.dart' as md;

import '../l10n/l10n.dart';
import 'inspect_image.dart';
import '../core/fonts.dart';

/// Markdown presentation used for free-text bodies in the log inspector.
///
/// It preserves ordinary source line breaks while retaining GFM table parsing,
/// and gives tables, code blocks, quotes, and headings the same compact,
/// bordered treatment as the Tresor web inspector.
class InspectMarkdown extends StatefulWidget {
  final String data;

  const InspectMarkdown({super.key, required this.data});

  @override
  State<InspectMarkdown> createState() => _InspectMarkdownState();
}

class _InspectMarkdownState extends State<InspectMarkdown> {
  static const _paginateAt = 24000;
  static const _pageTarget = 12000;
  late List<_MarkdownPage> _pages;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _partition();
  }

  @override
  void didUpdateWidget(covariant InspectMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _partition();
      _pageIndex = 0;
    }
  }

  void _partition() {
    _pages = widget.data.length <= _paginateAt
        ? [_MarkdownPage(widget.data)]
        : _partitionMarkdown(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final data = _pages[_pageIndex].text;
    final markdown = _pages[_pageIndex].fallback
        ? SelectableText(data, key: const ValueKey('inspect-markdown-fallback'))
        : _buildMarkdown(context, data);
    if (_pages.length == 1) return markdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            IconButton(
              key: const ValueKey('inspect-markdown-previous'),
              tooltip: context.l10n.inspectMarkdownPreviousPage,
              onPressed: _pageIndex == 0
                  ? null
                  : () => setState(() => _pageIndex--),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              context.l10n.logInspectPageOf(_pageIndex + 1, _pages.length),
              key: const ValueKey('inspect-markdown-page-indicator'),
            ),
            IconButton(
              key: const ValueKey('inspect-markdown-next'),
              tooltip: context.l10n.inspectMarkdownNextPage,
              onPressed: _pageIndex + 1 == _pages.length
                  ? null
                  : () => setState(() => _pageIndex++),
              icon: const Icon(Icons.chevron_right),
            ),
            TextButton.icon(
              key: const ValueKey('inspect-markdown-copy-all'),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: widget.data)),
              icon: const Icon(Icons.copy),
              label: Text(context.l10n.inspectMarkdownCopyAll),
            ),
          ],
        ),
        markdown,
      ],
    );
  }

  Widget _buildMarkdown(BuildContext context, String data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = theme.textTheme.bodyMedium!;
    final tableBorder = TableBorder.all(color: scheme.outlineVariant);

    return MarkdownBody(
      data: data,
      selectable: true,
      // flutter_markdown_plus defaults to GFM, including tables. Let it retain
      // source newlines at render time instead of mutating the Markdown source:
      // modifying every newline into a hard break prevents the table parser
      // from recognizing the header/separator/row sequence.
      softLineBreak: true,
      syntaxHighlighter: _InspectCodeBlockHighlighter(
        body.copyWith(
          fontFamily: monoFontFamily,
          fontFamilyFallback: kMonoFontFamilyFallback,
          fontSize: (body.fontSize ?? 14) * 0.9,
          color: scheme.onSurface,
        ),
      ),
      builders: {
        'pre': _InspectCodeBlockBuilder(
          textStyle: body.copyWith(
            fontFamily: monoFontFamily,
            fontFamilyFallback: kMonoFontFamilyFallback,
            fontSize: (body.fontSize ?? 14) * 0.9,
            color: scheme.onSurface,
          ),
          backgroundColor: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
              : const Color(0xFFF6F8FA),
          borderColor: scheme.outlineVariant,
        ),
        'inline-code': _InspectInlineCodeBuilder(
          textStyle: body.copyWith(
            fontFamily: monoFontFamily,
            fontFamilyFallback: kMonoFontFamilyFallback,
            fontSize: (body.fontSize ?? 14) * 0.9,
            color: scheme.onSurface,
          ),
          backgroundColor: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHighest
              : const Color(0xFFF6F8FA),
          borderColor: scheme.outlineVariant,
        ),
        'inline-math': _InspectMathBuilder(
          textStyle: body.copyWith(color: scheme.onSurface),
          displayMode: false,
        ),
        'block-math': _InspectMathBuilder(
          textStyle: body.copyWith(color: scheme.onSurface),
          displayMode: true,
        ),
      },
      inlineSyntaxes: [
        _InspectInlineCodeSyntax(),
        // Math runs before emphasis so `*`, `_`, and `\` inside TeX survive
        // as formula source instead of being eaten by Markdown formatting.
        _InspectInlineMathSyntax(r'\$\$(?!\s)((?:.|\n)+?)(?<!\s)\$\$'),
        _InspectInlineMathSyntax(
          r'(?<!\\)\$(?!\$)(?!\s)((?:[^$\n\\]|\\.)+?)(?<!\s)(?<!\\)\$(?!\$)',
        ),
        _InspectInlineMathSyntax(r'\\\((.+?)\\\)'),
      ],
      blockSyntaxes: [
        _InspectBlockMathSyntax(RegExp(r'^\s*\$\$'), RegExp(r'\$\$\s*$')),
        _InspectBlockMathSyntax(RegExp(r'^\s*\\\['), RegExp(r'\\\]\s*$')),
      ],
      // Images written as markdown (`![](data:image/...)`) go through the same
      // bounded thumbnail path as structured image blocks, so an inline capture
      // can't blow up the modal at its decoded size.
      imageBuilder: (uri, title, alt) => InspectImage(url: uri.toString()),
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: body.copyWith(height: 1.5),
        pPadding: const EdgeInsets.only(bottom: 8),
        a: body.copyWith(
          color: scheme.primary,
          decoration: TextDecoration.underline,
          decorationColor: scheme.primary,
        ),
        h1: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
        h2: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
        h3: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        h4: body.copyWith(fontWeight: FontWeight.w600),
        h5: body.copyWith(fontWeight: FontWeight.w600),
        h6: body.copyWith(fontWeight: FontWeight.w600),
        blockSpacing: 8,
        listIndent: 22,
        code: body.copyWith(
          fontFamily: monoFontFamily,
          fontFamilyFallback: kMonoFontFamilyFallback,
          fontSize: (body.fontSize ?? 14) * 0.9,
          color: scheme.onSurface,
          backgroundColor: scheme.surfaceContainerHighest,
        ),
        codeblockPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        codeblockDecoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
              : const Color(0xFFF6F8FA),
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(6),
        ),
        blockquote: body.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
        blockquotePadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        blockquoteDecoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          border: Border(left: BorderSide(color: scheme.outline, width: 3)),
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(6),
          ),
        ),
        tableHead: body.copyWith(
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
        tableBody: body.copyWith(height: 1.4),
        tableHeadAlign: TextAlign.left,
        tablePadding: const EdgeInsets.only(bottom: 8),
        // Intrinsic sizing permits wide tables to scroll horizontally rather
        // than squeezing their cells into unreadable narrow columns.
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableScrollbarThumbVisibility: true,
        tableBorder: tableBorder,
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        tableCellsDecoration: BoxDecoration(color: scheme.surface),
        tableHeadCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        tableHeadCellsDecoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
      ),
    );
  }
}

/// Renders a fenced code block at the full available width. The package's
/// default `pre` layout is sized by its text; this builder keeps a full-width
/// surface while allowing a long unwrapped line to scroll horizontally.
class _InspectCodeBlockBuilder extends MarkdownElementBuilder {
  final TextStyle textStyle;
  final Color backgroundColor;
  final Color borderColor;

  _InspectCodeBlockBuilder({
    required this.textStyle,
    required this.backgroundColor,
    required this.borderColor,
  });

  @override
  bool isBlockElement() => true;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.textContent.replaceFirst(RegExp(r'\n$'), '');
    return Container(
      key: const ValueKey('inspect-fenced-code-block'),
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SelectableText(code, style: textStyle),
      ),
    );
  }
}

class _MarkdownPage {
  final String text;
  final bool fallback;
  const _MarkdownPage(this.text, {this.fallback = false});
}

List<_MarkdownPage> _partitionMarkdown(String source) {
  const target = _InspectMarkdownState._pageTarget;
  final pages = <_MarkdownPage>[];
  var start = 0;
  var fence = '';
  final markerPattern = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  void emit(int end) {
    final text = source.substring(start, end);
    if (text.length <= target * 2) {
      pages.add(_MarkdownPage(text));
    } else {
      // A single enormous paragraph/table/fence cannot safely be rendered
      // as Markdown fragments. Keep its exact source, in order, on bounded
      // plain-text pages instead.
      for (var offset = 0; offset < text.length; offset += target) {
        pages.add(
          _MarkdownPage(
            text.substring(offset, (offset + target).clamp(0, text.length)),
            fallback: true,
          ),
        );
      }
    }
    start = end;
  }

  var offset = 0;
  var mathFence = '';
  final mathStartDollar = RegExp(r'^\s*\$\$');
  final mathStartBracket = RegExp(r'^\s*\\\[');
  while (offset < source.length) {
    final newline = source.indexOf('\n', offset);
    final end = newline < 0 ? source.length : newline + 1;
    final line = source.substring(offset, end);
    final match = markerPattern.firstMatch(line);
    if (match != null) {
      final marker = match.group(1)!;
      if (fence.isEmpty) {
        fence = marker;
      } else if (marker[0] == fence[0] &&
          marker.length >= fence.length &&
          line.substring(match.end).trim().isEmpty) {
        fence = '';
      }
    }
    // Display-math blocks (`$$ ... $$`, `\[ ... \]`) must survive pagination
    // intact for the same reason code fences do. Skip them while inside a
    // code fence, where delimiters are literal text.
    if (fence.isEmpty) {
      if (mathFence.isEmpty) {
        if (mathStartDollar.hasMatch(line)) {
          mathFence = r'$$';
          if (RegExp(
            r'\$\$',
          ).hasMatch(line.substring(line.indexOf(r'$$') + 2))) {
            mathFence = '';
          }
        } else if (mathStartBracket.hasMatch(line)) {
          mathFence = r'\]';
          if (line.contains(r'\]')) mathFence = '';
        }
      } else if (line.contains(mathFence)) {
        mathFence = '';
      }
    }
    if (fence.isEmpty &&
        mathFence.isEmpty &&
        line.trim().isEmpty &&
        end - start >= target) {
      emit(end);
    }
    offset = end;
  }
  if (start < source.length) emit(source.length);
  return pages;
}

/// the `code` nested inside a fenced `pre` block.
class _InspectInlineCodeSyntax extends md.InlineSyntax {
  _InspectInlineCodeSyntax() : super(_pattern);

  static const _pattern = r'(`+(?!`))((?:.|\n)*?[^`])\1(?!`)';

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final markerLength = match[1]!.length;
    final contentStart = parser.pos + markerLength;
    final contentEnd = contentStart + match.group(0)!.length - markerLength * 2;
    var code = parser.source.substring(contentStart, contentEnd);
    if (code.length >= 2 && code.startsWith(' ') && code.endsWith(' ')) {
      code = code.substring(1, code.length - 1);
    }
    parser.addNode(md.Element.text('inline-code', code.replaceAll('\n', ' ')));
    return true;
  }
}

/// Renders inline backticks as GitHub-like chips rather than background-only
/// text spans, which cannot express padding or rounded corners.
class _InspectInlineCodeBuilder extends MarkdownElementBuilder {
  final TextStyle textStyle;
  final Color backgroundColor;
  final Color borderColor;

  _InspectInlineCodeBuilder({
    required this.textStyle,
    required this.backgroundColor,
    required this.borderColor,
  });

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        baseline: TextBaseline.alphabetic,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 1),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(element.textContent, style: textStyle),
        ),
      ),
    );
  }
}

/// Applies the block-code text style without the inline-code background.
///
/// `flutter_markdown_plus` uses [MarkdownStyleSheet.code] for both inline
/// backticks and fenced blocks. A syntax highlighter supplies an alternate
/// span for `pre` content, allowing the outer block decoration to stand alone.
class _InspectCodeBlockHighlighter extends SyntaxHighlighter {
  final TextStyle style;

  _InspectCodeBlockHighlighter(this.style);

  @override
  TextSpan format(String source) => TextSpan(text: source, style: style);
}

/// Captures inline LaTeX math (`$...$`, `$$...$$` mid-paragraph, `\(...\)`)
/// as an opaque element so Markdown emphasis cannot mangle the TeX source.
/// Code spans win first: the inline-code syntax runs earlier in the parser.
class _InspectInlineMathSyntax extends md.InlineSyntax {
  _InspectInlineMathSyntax(super.pattern);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    // `$$` that stayed inline (e.g. glued to surrounding prose) still renders
    // in display style, matching KaTeX's treatment of `$$` anywhere.
    parser.addNode(
      md.Element.text(
        'inline-math',
        match[1]!,
      )..attributes['display'] = match[0]!.startsWith(r'$$') ? 'true' : 'false',
    );
    return true;
  }
}

/// Captures display math blocks fenced by `$$ ... $$` or `\[ ... \]`,
/// including multi-line bodies. The raw TeX is kept verbatim — no inline
/// Markdown parsing happens inside.
class _InspectBlockMathSyntax extends md.BlockSyntax {
  @override
  final RegExp pattern;
  final RegExp _endPattern;

  _InspectBlockMathSyntax(this.pattern, this._endPattern);

  @override
  md.Node? parse(md.BlockParser parser) {
    final lines = <String>[];
    // The opening line may already carry the closing delimiter (`$$x^2$$`),
    // in which case only that line belongs to the block.
    final first = parser.current.content;
    lines.add(first);
    parser.advance();
    final openerLength = pattern.firstMatch(first)!.end;
    if (!_endPattern.hasMatch(first.substring(openerLength))) {
      // Consume lines until the closing delimiter. An unterminated block runs
      // to the end of the source, mirroring an unclosed code fence.
      while (!parser.isDone) {
        final content = parser.current.content;
        lines.add(content);
        parser.advance();
        if (_endPattern.hasMatch(content)) break;
      }
    }
    var tex = lines.join('\n').trim();
    if (tex.startsWith(r'$$')) {
      tex = tex.substring(2);
      if (tex.endsWith(r'$$')) tex = tex.substring(0, tex.length - 2);
    } else if (tex.startsWith(r'\[')) {
      tex = tex.substring(2);
      if (tex.endsWith(r'\]')) tex = tex.substring(0, tex.length - 2);
    }
    return md.Element.text('block-math', tex.trim());
  }
}

/// Renders captured TeX with flutter_math_fork. Inline math flows inside the
/// paragraph via a [WidgetSpan]; display math is centered on its own line and
/// scrolls horizontally when wider than the pane. Invalid TeX falls back to
/// the literal source rather than a red error box, since log bodies routinely
/// contain `$` amounts and other near-math text.
class _InspectMathBuilder extends MarkdownElementBuilder {
  final TextStyle textStyle;
  final bool displayMode;

  _InspectMathBuilder({required this.textStyle, required this.displayMode});

  @override
  bool isBlockElement() => displayMode;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.textContent;
    final display = displayMode || element.attributes['display'] == 'true';
    final fallback = Text(tex, style: monoStyle(textStyle));
    final formula = math.Math.tex(
      tex,
      key: ValueKey('inspect-math:$tex'),
      mathStyle: display ? math.MathStyle.display : math.MathStyle.text,
      textStyle: textStyle,
      onErrorFallback: (_) => fallback,
    );
    if (!displayMode) {
      return Text.rich(
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: formula),
      );
    }
    return Container(
      key: ValueKey('inspect-block-math:$tex'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: formula,
      ),
    );
  }
}

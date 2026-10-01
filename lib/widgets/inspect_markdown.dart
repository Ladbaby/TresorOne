import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

/// Markdown presentation used for free-text bodies in the log inspector.
///
/// It preserves ordinary source line breaks while retaining GFM table parsing,
/// and gives tables, code blocks, quotes, and headings the same compact,
/// bordered treatment as the Tresor web inspector.
class InspectMarkdown extends StatelessWidget {
  final String data;

  const InspectMarkdown({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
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
          fontFamily: 'monospace',
          fontSize: (body.fontSize ?? 14) * 0.9,
          color: scheme.onSurface,
        ),
      ),
      builders: {
        'pre': _InspectCodeBlockBuilder(
          textStyle: body.copyWith(
            fontFamily: 'monospace',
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
            fontFamily: 'monospace',
            fontSize: (body.fontSize ?? 14) * 0.9,
            color: scheme.onSurface,
          ),
          backgroundColor: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHighest
              : const Color(0xFFF6F8FA),
          borderColor: scheme.outlineVariant,
        ),
      },
      inlineSyntaxes: [_InspectInlineCodeSyntax()],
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
          fontFamily: 'monospace',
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

/// Parses inline backticks into a distinct tag so styling them does not affect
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

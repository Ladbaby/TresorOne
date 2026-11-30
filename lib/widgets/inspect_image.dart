import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../utils/encoded_image_size.dart';
import '../core/fonts.dart';

/// Renders one image reference from a captured payload.
///
/// Tresor captures multimodal requests verbatim, so an image normally arrives
/// as a `data:` URI whose base64 payload *is* the image. Printing that URI —
/// which is what the inspector used to do — buries the conversation under tens
/// of thousands of base64 characters. Inline data is decoded and drawn instead.
///
/// Remote `http(s)` references stay as selectable text on purpose: the
/// inspector is an offline diagnostic view, and fetching an arbitrary host from
/// it could stall the screen or leak the operator's address to a third-party
/// server.
class InspectImage extends StatefulWidget {
  /// Bounds of the thumbnail. Still large enough to read on-screen text inside
  /// a captured screenshot; small captures are never upscaled.
  static const double maxWidth = 360;
  static const double maxHeight = 280;

  /// Decode budgets. Decoding a 4000×3000 capture at full size just to paint a
  /// 360 px box would allocate ~48 MB per image, and a single inspect screen
  /// can hold several. Public so tests can pin the bound: layout limits alone
  /// do not stop the codec from allocating the whole raw bitmap.
  static const int thumbnailDecodeWidth = 720;
  static const int fullDecodeWidth = 2048;

  final String? url;

  const InspectImage({super.key, this.url});

  @override
  State<InspectImage> createState() => _InspectImageState();
}

class _InspectImageState extends State<InspectImage> {
  Uint8List? _bytes;
  Size? _intrinsic;
  bool _decodeFailed = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant InspectImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _decode();
    }
  }

  void _decode() {
    _bytes = null;
    _intrinsic = null;
    _decodeFailed = false;
    final url = widget.url;
    if (url == null || !isDataUri(url)) return;
    try {
      final bytes = decodeDataUri(url);
      _bytes = bytes;
      _intrinsic = encodedImageSize(bytes);
    } on FormatException {
      // A capture truncated mid-base64 is indistinguishable from genuinely
      // malformed data, so both are reported the same way.
      _decodeFailed = true;
    }
  }

  static bool isDataUri(String value) => value.startsWith('data:');

  /// Split `data:<mime>;base64,<payload>` and decode the payload.
  ///
  /// Deliberately bypasses [Uri]: base64 bodies are full of `/`, `+`, and `=`,
  /// and some providers fold newlines into long payloads.
  static Uint8List decodeDataUri(String dataUri) {
    final comma = dataUri.indexOf(',');
    if (comma < 0) throw const FormatException('data URI has no payload');
    final payload = dataUri.substring(comma + 1).replaceAll(RegExp(r'\s'), '');
    return base64Decode(payload);
  }

  /// Thumbnail box that fits the capture's real aspect ratio, never upscaled
  /// past its intrinsic size and never past the thumbnail limits.
  Size _thumbExtent(Size? intrinsic) {
    if (intrinsic == null) {
      return const Size(InspectImage.maxWidth, InspectImage.maxHeight);
    }
    final scale = [
      InspectImage.maxWidth / intrinsic.width,
      InspectImage.maxHeight / intrinsic.height,
      1.0,
    ].reduce((a, b) => a < b ? a : b);
    return Size(intrinsic.width * scale, intrinsic.height * scale);
  }

  void _openFullSize() {
    final l10n = context.l10n;
    final bytes = _bytes;
    if (bytes == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 800),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: InteractiveViewer(
              maxScale: 8,
              child: Center(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  cacheWidth: InspectImage.fullDecodeWidth,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: l10n.inspectImageSemanticLabel,
                  errorBuilder: (_, _, _) => const _UndecodableImage(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = widget.url;

    if (url == null || url.isEmpty) {
      return _note(context, context.l10n.inspectImageNoData);
    }

    if (!isDataUri(url)) {
      // Remote reference: keep it copyable rather than fetching it.
      return SelectableText(
        url,
        style: theme.textTheme.bodySmall?.copyWith(
          fontFamily: monoFontFamily,
          fontFamilyFallback: kMonoFontFamilyFallback,
          color: theme.colorScheme.primary,
        ),
      );
    }

    final bytes = _bytes;
    if (_decodeFailed || bytes == null) {
      return _note(
        context,
        context.l10n.inspectImageDecodeFailed(
          _decodeFailed
              ? context.l10n.inspectImageDecodeError
              : context.l10n.inspectImageNoDataShort,
        ),
      );
    }

    // The intrinsic ratio is known from the encoded header, so the thumbnail
    // reserves its final height up front. Sizing it by the decoded frame
    // instead makes a tall capture jump the whole inspector once the codec
    // answers, and leaves the image unconstrained while it decodes.
    final intrinsic = _intrinsic;
    final extent = _thumbExtent(intrinsic);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _openFullSize,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: InspectImage.maxWidth,
                maxHeight: InspectImage.maxHeight,
              ),
              child: Image.memory(
                key: const ValueKey('inspect-inline-image'),
                bytes,
                width: extent.width,
                height: extent.height,
                fit: BoxFit.contain,
                cacheWidth: InspectImage.thumbnailDecodeWidth,
                filterQuality: FilterQuality.medium,
                semanticLabel: context.l10n.inspectImageSemanticLabel,
                errorBuilder: (_, _, _) => const _UndecodableImage(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Icon(
              Icons.image_outlined,
              size: 14,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            Text(
              _caption(context.l10n, bytes),
              key: const ValueKey('inspect-inline-image-caption'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('inspect-inline-image-zoom'),
              onPressed: _openFullSize,
              icon: const Icon(Icons.zoom_in, size: 16),
              label: Text(context.l10n.inspectImageViewFullSize),
            ),
          ],
        ),
      ],
    );
  }

  String _caption(AppLocalizations l10n, Uint8List bytes) {
    final size = l10n.inspectImageKilobytes(
      (bytes.lengthInBytes / 1024).ceil(),
    );
    final intrinsic = _intrinsic;
    if (intrinsic != null) {
      return l10n.inspectImagePixelSize(
        intrinsic.width.round(),
        intrinsic.height.round(),
        size,
      );
    }
    // Header unreadable, so fall back to the format the payload declared. It
    // is the only thing still known about a capture whose header was cut.
    final mime = dataUriMimeType(widget.url ?? '');
    return mime == null ? size : '$mime · $size';
  }

  Widget _note(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        fontStyle: FontStyle.italic,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
      ),
    );
  }
}

class _UndecodableImage extends StatelessWidget {
  const _UndecodableImage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 120,
      height: 90,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.broken_image_outlined,
              color: theme.colorScheme.error.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.inspectImageUndecodable,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

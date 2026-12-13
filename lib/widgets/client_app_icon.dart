import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'client_app_icon.g.dart';

/// Brand icon for one LLM app row.
///
/// Resolution order — never a hard dependency on the network:
///
///  1. The Simple Icons CDN SVG for [slug], fetched once and cached in memory.
///     The CDN serves the brand colour in the SVG's own `fill`, so the mark is
///     rendered as-is — tinting it would throw that colour away.
///  2. The bundled glyph ([fallback]) when the slug is absent, 404s, or the
///     machine is offline.
///
/// Several of these projects have no Simple Icons entry at all (`aider`, and
/// `openai` — only `openaigym` exists), so the fallback is the normal path for
/// them rather than an error case.
class ClientAppIcon extends ConsumerWidget {
  /// Simple Icons slug, e.g. `claude`. Null skips the network entirely.
  final String? slug;

  /// Bundled glyph rendered when no brand SVG resolves.
  final IconData fallback;

  /// Pixel size for both width and height.
  final double size;

  const ClientAppIcon({
    super.key,
    required this.slug,
    required this.fallback,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final glyph = Icon(
      fallback,
      size: size,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final iconSlug = slug;
    if (iconSlug == null || iconSlug.isEmpty) return glyph;

    final source = ref.watch(simpleIconProvider(iconSlug));
    return source.maybeWhen(
      data: (bytes) => bytes == null
          ? glyph
          : SvgPicture.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.contain,
              // Keep the brand colour: the CDN serves it in the SVG's own
              // `fill`. Marks that ship pure black are the exception — they
              // vanish on a dark surface, so those get the row's foreground.
              colorFilter: _brandIsBlack(bytes)
                  ? ColorFilter.mode(
                      theme.colorScheme.onSurfaceVariant,
                      BlendMode.srcIn,
                    )
                  : null,
            ),
      // Show the bundled glyph while the request is in flight rather than a
      // spinner: the row is already readable and a spinner would flicker.
      orElse: () => glyph,
    );
  }
}

/// True when the SVG's own colours are effectively pure black.
///
/// Simple Icons serves the brand colour as a `fill` on the root `<svg>`:
/// `#D97757` for Claude, `#000000` for OpenCode and Cursor. Black is not a
/// written colour so much as an absence of one, and it is invisible against a
/// dark surface — those marks get tinted to the row's foreground instead.
bool _brandIsBlack(Uint8List bytes) {
  // Only the opening tag matters; it is short and always at the front.
  final head = String.fromCharCodes(bytes.take(400));
  final fill = RegExp(r'fill="([^"]+)"').firstMatch(head)?.group(1);
  if (fill == null) return false;
  return fill == '#000000' || fill == '#000' || fill == 'black';
}

/// Raw SVG bytes for [slug], or null when unavailable.
///
/// Keep-alive per slug: a page re-render must not re-hit the CDN, and the result
/// is identical for the lifetime of the process. A 404 is cached as null too —
/// asking again on every rebuild would be a request per frame.
@Riverpod(keepAlive: true)
Future<Uint8List?> simpleIcon(Ref ref, String slug) async {
  final client = http.Client();
  try {
    final response = await client
        .get(Uri.parse('https://cdn.simpleicons.org/$slug'))
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;
    // A CDN error page can come back as 200 through a proxy; require SVG so we
    // never hand non-SVG bytes to SvgPicture.
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('svg')) return null;
    return response.bodyBytes;
  } on Object {
    // Offline, DNS failure, timeout: the bundled glyph is the intended fallback.
    return null;
  } finally {
    client.close();
  }
}

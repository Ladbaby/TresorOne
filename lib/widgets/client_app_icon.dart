import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/app_data_dir.dart';
import '../services/brand_icon_fetcher.dart';

/// Brand icon for one LLM app or agent row.
///
/// Resolution order — never a hard dependency on the network:
///
///  1. LobeHub's `@lobehub/icons-static-svg` on jsDelivr (the catalog Tresor's
///     own daemon uses, which has the agent and model marks simple-icons
///     lacks), trying the `-color` variant before the monochrome one.
///  2. Simple Icons (`cdn.simpleicons.org`), which still has slugs LobeHub does
///     not — `googlegemini`, `moonshotai`, `mistralai`, `zedindustries`.
///  3. The bundled glyph ([fallback]) when the slug is absent, both sources
///     404, or the machine is offline.
///
/// Both CDNs serve the mark in its own colours, so those bytes render as-is.
/// LobeHub's monochrome variants and Simple Icons' black marks use
/// `currentColor`/`#000000`, which is invisible on a dark surface — those get
/// the row's foreground tinted in instead.
///
/// [brandIconProvider] caches each slug in memory for the life of the process,
/// so a re-render never re-requests. See [BrandIconFetcher] for the disk cache.
class ClientAppIcon extends ConsumerWidget {
  /// Brand slug, e.g. `claude`. Null skips the network entirely.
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

    final source = ref.watch(brandIconProvider(iconSlug));
    return source.maybeWhen(
      data: (icon) => icon == null
          ? glyph
          : SvgPicture.memory(
              icon.bytes,
              width: size,
              height: size,
              fit: BoxFit.contain,
              // Keep the brand colours when the SVG carries them. Marks that
              // ship pure black are the exception — they vanish on a dark
              // surface, so those get the row's foreground.
              colorFilter: _brandIsBlack(icon.bytes)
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

/// True when the SVG has no colour of its own.
///
/// LobeHub's monochrome variants put `fill="currentColor"` on the root and
/// Simple Icons puts `#000000` there — both paint black, which is invisible on
/// a dark surface, so those get tinted to the row's foreground instead. A
/// `-color` mark paints its own `fill="#D97757"` and must be left alone —
/// tinting it was the bug this guards against.
bool _brandIsBlack(Uint8List bytes) {
  // Only the opening tag matters; it is short and always at the front.
  final head = String.fromCharCodes(bytes.take(400));
  final fill = RegExp(r'fill="([^"]+)"').firstMatch(head)?.group(1);
  if (fill == null) return false;
  return fill == '#000000' ||
      fill == '#000' ||
      fill == 'black' ||
      fill == 'currentColor';
}

// ============================================================================
// Providers
// ============================================================================

/// The one fetcher the whole app shares, so its memory cache and token bucket
/// are global — two tabs showing the same agent must not each pay a request.
final brandIconFetcherProvider = Provider<BrandIconFetcher>((ref) {
  final fetcher = BrandIconFetcher(
    cacheDir: '${tresorAppDataDir().path}${Platform.pathSeparator}icon_cache',
  );
  ref.onDispose(fetcher.dispose);
  return fetcher;
});

/// Raw SVG bytes for [slug] from LobeHub or Simple Icons, or null when both
/// refuse it.
///
/// The icon for one slug, resolved through [brandIconFetcherProvider].
///
/// Auto-disposing is fine and deliberate: the fetcher is the cache. A slug that
/// has already been resolved comes back on the next microtask with no request,
/// so a page rebuilt after a tab switch still shows the mark immediately.
final brandIconProvider = FutureProvider.family<IconBytes?, String>(
  (ref, slug) => ref.watch(brandIconFetcherProvider).fetch(slug),
);

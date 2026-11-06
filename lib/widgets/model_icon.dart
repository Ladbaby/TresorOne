import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../providers/icon_provider.dart';
import '../services/icon_service.dart';
import 'icon_registry.dart';

/// Renders a vendor / model icon. Resolution order:
///
///  1. Watch [iconFor] — fetches the SVG from the daemon's
///     `/api/icons/{modelID}` endpoint with token-bucket pacing. A declared
///     slug ([ModelIcon.declaredSlug]) goes through [declaredIconFor] instead,
///     so the daemon resolves it literally rather than guessing.
///  2. If the future completes with [IconSource.missing] or the
///     daemon is offline, [IconRegistry] resolves a bundled
///     `assets/icons/*.svg` path. Render that while we wait so we
///     never flash a missing-glyph state.
///  3. If both fail, render a neutral placeholder glyph.
///
/// Sized to fit a 16–28 px chip / list cell. Pass [size] to override
/// the default of 18.
class ModelIcon extends ConsumerWidget {
  /// Model id used to look up the icon. Also accepts downstream name
  /// and alias identifiers — anything slug-shaped.
  final String modelId;

  /// When [modelId] is a slug a provider recipe declared rather than a name to
  /// infer one from, set this so the icon is requested verbatim.
  ///
  /// The daemon's icon endpoint otherwise runs its name-pattern table, which
  /// rewrites slugs like "ai302-color" to "ai-color" and misses. Declared slugs
  /// are data, so they must not be guessed at.
  final bool declaredSlug;

  /// Pixel size for both width and height. Defaults to 18 — matches
  /// the new `.model-tag .model-icon` rule in the Tresor web popup
  /// (commit 838b9a1) so existing 18 px sites render at the new size
  /// without code changes.
  final double size;

  /// Opacity multiplier applied to the rendered icon (0.0–1.0).
  /// Defaults to 1.0 (fully opaque). Use a smaller value to de-emphasize
  /// secondary icons — e.g. the provider icon that sits next to a
  /// primary model-id icon on alias option cards.
  final double opacity;

  const ModelIcon({
    required this.modelId,
    this.declaredSlug = false,
    this.size = 18,
    this.opacity = 1.0,
    super.key,
  });

  /// An icon for a downstream or catalog entry, which may carry a declared slug.
  ///
  /// This is the one place the rule lives: a declared slug is used verbatim, and
  /// only a downstream with no recipe behind it falls back to name inference.
  factory ModelIcon.forDeclared({
    required String? icon,
    required String? fallbackName,
    double size = 18,
    double opacity = 1.0,
    Key? key,
  }) {
    final slug = icon?.trim();
    if (slug != null && slug.isNotEmpty) {
      return ModelIcon(
        modelId: slug,
        declaredSlug: true,
        size: size,
        opacity: opacity,
        key: key,
      );
    }
    return ModelIcon(
      modelId: fallbackName ?? '',
      size: size,
      opacity: opacity,
      key: key,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Resolved asset shown immediately during loading/error and as the
    // ultimate fallback. Pre-computing it from the static registry
    // avoids any paint-time delay.
    final localAsset = IconRegistry.resolveLocal(modelId);

    final sourceAsync = declaredSlug
        ? ref.watch(declaredIconForProvider(modelId))
        : ref.watch(iconForProvider(modelId));
    final theme = Theme.of(context);

    Widget content;
    final source = sourceAsync.valueOrNull;
    if (source != null && !source.isMissing && source.bytes != null) {
      // The daemon always serves SVG bytes; never feed them to
      // `Image.memory` which only decodes raster formats (PNG, JPEG, ...).
      // A wrong codec triggers "Invalid image data" at decode time.
      content = SvgPicture.memory(
        Uint8List.fromList(source.bytes!),
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    } else if (localAsset != null) {
      content = SvgPicture.asset(
        localAsset,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    } else {
      content = Icon(
        Icons.auto_awesome_outlined,
        size: size,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
      );
    }

    // Wrap the painted icon (svg or fallback glyph) in an Opacity so
    // callers can soften secondary icons — the white rounded container
    // stays fully opaque so the icon backdrop remains readable. The
    // 6 px corner radius matches the new `.model-icon` rule in the
    // Tresor web popup (commit 838b9a1).
    return Container(
      width: size + 4,
      height: size + 4,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: SizedBox(width: size, height: size, child: content),
      ),
    );
  }
}

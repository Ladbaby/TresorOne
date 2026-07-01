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
///     `/api/icons/{modelID}` endpoint with token-bucket pacing.
///  2. If the future completes with [IconSource.missing] or the
///     daemon is offline, [IconRegistry] resolves a bundled
///     `assets/icons/*.svg` path. Render that while we wait so we
///     never flash a missing-glyph state.
///  3. If both fail, render a neutral placeholder glyph.
///
/// Sized to fit a 16–28 px chip / list cell. Pass [size] to override
/// the default of 20.
class ModelIcon extends ConsumerWidget {
  /// Model id used to look up the icon. Also accepts downstream name
  /// and alias identifiers — anything slug-shaped.
  final String modelId;

  /// Pixel size for both width and height. Defaults to 20.
  final double size;

  const ModelIcon({required this.modelId, this.size = 20, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Resolved asset shown immediately during loading/error and as the
    // ultimate fallback. Pre-computing it from the static registry
    // avoids any paint-time delay.
    final localAsset = IconRegistry.resolveLocal(modelId);

    final sourceAsync = ref.watch(iconForProvider(modelId));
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

    return Container(
      width: size + 4,
      height: size + 4,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: SizedBox(width: size, height: size, child: content),
    );
  }
}

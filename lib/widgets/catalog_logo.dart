import 'package:flutter/material.dart';

/// A catalog item's picture, the port of magpie's `logo`
/// (`internal/gui/assets/plugins/library/client.js:13277`).
///
/// A rounded tile with the owner's avatar or the registry's icon on a white
/// plate, and the name's first letter on a neutral tile when there is no
/// picture — or when the picture will not load.
class CatalogLogo extends StatefulWidget {
  final String url;
  final String name;

  /// Magpie's grid uses 36 px, its sheet 44.
  final double size;

  const CatalogLogo({
    super.key,
    required this.url,
    required this.name,
    this.size = 36,
  });

  @override
  State<CatalogLogo> createState() => _CatalogLogoState();
}

class _CatalogLogoState extends State<CatalogLogo> {
  bool _failed = false;

  /// The first letter magpie shows: the name with its leading punctuation
  /// dropped, uppercased, or `?`.
  String get _initial {
    final trimmed = widget.name.replaceFirst(RegExp(r'^[^a-zA-Z0-9]+'), '');
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.size * 0.25);
    final mono = widget.url.isEmpty || _failed;

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: mono ? scheme.surfaceContainerHighest : Colors.white,
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: mono
          ? Text(
              _initial,
              style: TextStyle(
                fontSize: widget.size * 0.42,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            )
          : Image.network(
              widget.url,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              // An avatar that will not load leaves the letter, which is what
              // magpie's logo falls back to as well.
              errorBuilder: (context, error, stack) {
                if (!_failed) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _failed = true);
                  });
                }
                return Center(
                  child: Text(
                    _initial,
                    style: TextStyle(
                      fontSize: widget.size * 0.42,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
    );
  }
}

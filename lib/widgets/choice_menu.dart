import 'package:flutter/material.dart';

/// One choice offered by a [ChoiceMenu].
class ChoiceOption<T> {
  final T value;
  final String label;

  const ChoiceOption({required this.value, required this.label});
}

/// A bordered trigger that opens a menu of mutually exclusive choices.
///
/// Extracted from the alias tab's routing-mode picker so every such control in
/// the app reads the same: an outlined button (8 px radius, 60 % outline border,
/// translucent surface) with its label and a chevron, opening a padded menu whose
/// current choice carries a check mark and the primary colour.
///
/// The menu is used rather than a `DropdownButton` because the current choice is
/// marked inside the menu: the trigger is covered while it is open, so it cannot
/// say which one is set at that moment.
class ChoiceMenu<T> extends StatelessWidget {
  final T value;
  final List<ChoiceOption<T>> options;
  final ValueChanged<T> onChanged;

  /// When false the trigger is inert and dimmed by the button's own disabled
  /// styling, which is what an unavailable choice should look like.
  final bool enabled;

  /// Announced by screen readers in place of the bare label, which on its own
  /// ("Singapore") does not say what is being chosen.
  final String? semanticsLabel;

  /// Fixes the label column so the trigger does not change width as the choice
  /// changes. Null lets the trigger hug its longest visible label instead, which
  /// suits values of very different lengths.
  final double? labelWidth;

  final double minWidth;

  /// Tightens the trigger's horizontal padding and chevron spacing so it fits
  /// a phone-width row next to other controls without wrapping.
  final bool dense;

  /// Caps the trigger so a long value cannot push a neighbouring control out of
  /// its row. Only bites when [labelWidth] is null.
  final double maxWidth;
  final double menuItemMinWidth;
  final double menuMinWidth;

  const ChoiceMenu({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.semanticsLabel,
    this.labelWidth,
    this.minWidth = 148,
    this.dense = false,
    this.maxWidth = double.infinity,
    this.menuItemMinWidth = 168,
    this.menuMinWidth = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final current = options.where((o) => o.value == value);
    final label = current.isEmpty ? '' : current.first.label;

    return MenuAnchor(
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        minimumSize: WidgetStatePropertyAll(Size(menuMinWidth, 0)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
      ),
      menuChildren: [
        for (final option in options)
          MenuItemButton(
            style: ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(menuItemMinWidth, 40)),
              foregroundColor: option.value == value
                  ? WidgetStatePropertyAll(colors.primary)
                  : null,
              backgroundColor: option.value == value
                  ? WidgetStatePropertyAll(
                      colors.primary.withValues(alpha: 0.06),
                    )
                  : null,
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: option.value == value
                      ? BorderSide(color: colors.primary)
                      : BorderSide.none,
                ),
              ),
            ),
            trailingIcon: option.value == value
                ? const Icon(Icons.check, size: 18)
                : const SizedBox(width: 18),
            onPressed: enabled
                ? () {
                    if (option.value != value) onChanged(option.value);
                  }
                : null,
            child: Text(option.label),
          ),
      ],
      builder: (context, controller, child) => ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
        child: OutlinedButton(
          onPressed: enabled
              ? () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                }
              : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.onSurface,
            backgroundColor: colors.surface.withValues(alpha: 0.6),
            side: BorderSide(color: colors.outline.withValues(alpha: 0.6)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 12),
            minimumSize: Size(0, dense ? 32 : 36),
          ),
          child: Semantics(
            label: semanticsLabel,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (labelWidth != null)
                  SizedBox(
                    width: labelWidth,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  // A loose fit keeps the trigger as wide as its label. Flexible
                  // (rather than plain Text) so a long label can still ellipsis
                  // inside the surrounding constraints instead of overflowing,
                  // but it must not be the default `FlexFit.tight` sibling that
                  // eats the whole row.
                  Flexible(
                    fit: FlexFit.loose,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: dense ? 16 : 18,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

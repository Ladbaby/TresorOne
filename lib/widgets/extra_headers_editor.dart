import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/extra_headers.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../core/fonts.dart';

export '../core/extra_headers.dart';

/// Form name used for a value the three-form editor cannot represent (two forms
/// set at once, a non-string form body, an unknown shape). Such a row is kept
/// visible and blocks saving instead of being silently rewritten; the daemon
/// rejects these, so seeing one means the recipe was hand-edited.
const _invalidForm = 'invalid';

/// Localized display label for a header value form.
String formLabel(AppLocalizations l10n, String form) => switch (form) {
  'literal' => l10n.headerFormLiteral,
  'from_claim' => l10n.headerFormFromClaim,
  'template' => l10n.headerFormTemplate,
  _ => l10n.headerFormInvalid,
};

/// One editable `extra_headers` row. Owns its controllers; the parent owns the
/// list and must [dispose] every draft.
class ExtraHeaderDraft {
  final TextEditingController name;
  final TextEditingController value;

  /// One of [headerForms], or [_invalidForm] for a value this editor cannot
  /// represent. Mutable: the row's form selector writes it directly.
  String form;

  /// Original decoded value, kept only for the [_invalidForm] case so
  /// [toValue] can hand back what was loaded until the user repairs the row.
  Object? raw;

  ExtraHeaderDraft({
    String name = '',
    String value = '',
    this.form = 'literal',
    this.raw,
  }) : name = TextEditingController(text: name),
       value = TextEditingController(text: value);

  /// Decodes a recipe's `extra_headers` map into rows. A bare string is a
  /// literal; a single-key object is one of the other two forms.
  static List<ExtraHeaderDraft> decode(Object? encoded) {
    if (encoded is! Map) return [];
    return [
      for (final entry in encoded.entries)
        _decodeOne(entry.key.toString(), entry.value),
    ];
  }

  static ExtraHeaderDraft _decodeOne(String name, Object? encoded) {
    if (encoded is String) {
      return ExtraHeaderDraft(name: name, value: encoded);
    }
    if (encoded is Map && encoded.length == 1) {
      final form = encoded.keys.single.toString();
      final body = encoded.values.single;
      if (headerForms.contains(form) && body is String) {
        return ExtraHeaderDraft(name: name, value: body, form: form);
      }
    }
    return ExtraHeaderDraft(
      name: name,
      form: _invalidForm,
      value: jsonEncode(encoded),
      raw: encoded,
    );
  }

  /// The wire value for this row: a bare string for a literal, otherwise a
  /// single-key object.
  Object? toValue() {
    if (form == _invalidForm) return raw;
    // Values are not trimmed: leading or trailing spaces in a literal are the
    // user's business, and the daemon compares nothing here.
    return form == 'literal' ? value.text : {form: value.text};
  }

  /// Drop the preserved original after the user picks a real form for a row that
  /// could not be represented, so the stale encoding cannot be written back.
  void clearRaw() {
    raw = null;
    value.clear();
  }

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

/// Builds the wire map for [drafts], or reports the first problem.
///
/// Validation runs on the encoded form so the editor and [validateExtraHeaders]
/// cannot drift: the editor only adds the checks a map cannot express (empty and
/// duplicate names).
({Map<String, Object?>? headers, String? error}) buildExtraHeaders(
  List<ExtraHeaderDraft> drafts, {
  AppLocalizations? l10n,
}) {
  final t = l10n ?? lookupAppLocalizations(const Locale('en'));
  final headers = <String, Object?>{};
  for (final draft in drafts) {
    final name = draft.name.text.trim();
    if (name.isEmpty) {
      return (headers: null, error: t.headerEnterNameOrRemove);
    }
    if (headers.containsKey(name)) {
      return (headers: null, error: t.headerDuplicate(name));
    }
    headers[name] = draft.toValue();
  }
  if (headers.isEmpty) return (headers: null, error: null);
  return (headers: headers, error: validateExtraHeaders(headers));
}

InputDecoration _plainHeaderDecoration(BuildContext context, {String? hint}) =>
    InputDecoration(isDense: true, hintText: hint);

/// One custom-header row: name, value form, then the form's single input.
///
/// The three forms share one text field rather than three, because they are
/// mutually exclusive on the wire; switching the selector keeps whatever was
/// typed so an accidental change is not destructive.
///
/// Stateful so a form change repaints the row's own hints without requiring the
/// host to rebuild it.
class ExtraHeaderRowField extends StatefulWidget {
  final ExtraHeaderDraft draft;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  /// Called when a field loses focus. The parents save on blur, so the row does
  /// not need its own save button.
  final VoidCallback onBlur;

  /// Lets each host keep its own field styling.
  final InputDecoration Function(BuildContext context, {String? hint})
  decorationBuilder;

  const ExtraHeaderRowField({
    super.key,
    required this.draft,
    required this.enabled,
    required this.onChanged,
    required this.onRemove,
    required this.onBlur,
    this.decorationBuilder = _plainHeaderDecoration,
  });

  @override
  State<ExtraHeaderRowField> createState() => _ExtraHeaderRowFieldState();
}

class _ExtraHeaderRowFieldState extends State<ExtraHeaderRowField> {
  ExtraHeaderDraft get draft => widget.draft;
  bool get enabled => widget.enabled;
  InputDecoration Function(BuildContext context, {String? hint})
  get decorationBuilder => widget.decorationBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final invalid = draft.form == _invalidForm;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Focus(
                  onFocusChange: (focused) {
                    if (!focused) widget.onBlur();
                  },
                  child: TextField(
                    key: ValueKey('header-name-${draft.name.hashCode}'),
                    controller: draft.name,
                    enabled: enabled,
                    onChanged: (_) => widget.onChanged(),
                    onSubmitted: (_) => widget.onBlur(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: monoFontFamily,
                      fontFamilyFallback: kMonoFontFamilyFallback,
                    ),
                    decoration: decorationBuilder(
                      context,
                      hint: l10n.headerName,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 178,
                child: DropdownButtonFormField<String>(
                  initialValue: draft.form,
                  isExpanded: true,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: invalid ? theme.colorScheme.error : null,
                  ),
                  decoration: decorationBuilder(context),
                  items: [
                    // An invalid row keeps its placeholder item so the dropdown
                    // has a valid current value, but picking any real form is
                    // allowed: that is how a row whose value the editor cannot
                    // represent gets repaired in place instead of only deleted.
                    for (final form in [
                      ...headerForms,
                      if (invalid) _invalidForm,
                    ])
                      DropdownMenuItem(
                        value: form,
                        child: Text(formLabel(l10n, form)),
                      ),
                  ],
                  onChanged: enabled
                      ? (value) {
                          setState(() {
                            final repairing = invalid;
                            draft.form = value!;
                            // Repairing an unrepresentable row starts from a
                            // blank value; switching between two real forms is
                            // not destructive and keeps the text.
                            if (repairing && value != _invalidForm) {
                              draft.clearRaw();
                            }
                          });
                          widget.onChanged();
                        }
                      : null,
                ),
              ),
              IconButton(
                tooltip: l10n.headerRemoveTooltip,
                onPressed: enabled ? widget.onRemove : null,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Focus(
            onFocusChange: (focused) {
              if (!focused) widget.onBlur();
            },
            child: TextField(
              key: ValueKey('header-value-${draft.value.hashCode}'),
              controller: draft.value,
              enabled: enabled,
              onChanged: (_) => widget.onChanged(),
              onSubmitted: (_) => widget.onBlur(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
              ),
              decoration: decorationBuilder(
                context,
                hint: switch (draft.form) {
                  'from_claim' => l10n.headerHintClaimPath,
                  // The ARB holds the placeholders; passing each variable
                  // wrapped in braces keeps the hint showing the literal
                  // `{os}` template syntax the user must type.
                  'template' => l10n.headerHintTemplate(
                    '{${headerTemplateVars[0]}}',
                    '{${headerTemplateVars[1]}}',
                    '{${headerTemplateVars[2]}}',
                  ),
                  'literal' => l10n.headerValue,
                  _ => l10n.headerHintUnsupported,
                },
              ),
            ),
          ),
          if (draft.form == 'template')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.headerAvailableVars(
                  headerTemplateVars.map((v) => '{$v}').join(', '),
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (draft.form == 'from_claim')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.headerClaimPathHelp,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (invalid)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.headerInvalidHelp,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

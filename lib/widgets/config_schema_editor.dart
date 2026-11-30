import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../core/fonts.dart';

/// Renders and edits one plugin step's `config` from a plugin's
/// `config_schema` fact map.
///
/// The daemon validates every config against the schema subset it supports
/// (`internal/jsplugins/config_schema.go`): `type` (object/string/boolean/
/// integer/number/array), `properties`, `required`, `additionalProperties`,
/// `items`, `enum`, `default`, `minLength`, `maxLength`, `minimum`, `maximum`,
/// `minItems`, `maxItems`, `title`, `description`, `secret` and `format`
/// (`password`|`uri`). This editor deliberately mirrors that subset and stays
/// permissive: the daemon is the authority, so the form never blocks a save on
/// validation it cannot reproduce exactly (unknown fields, array items and
/// nested optional values all fall back to a JSON text field).
///
/// Values are kept as plain JSON-decoded Dart objects (the same shape the
/// daemon round-trips) so an untouched step's config is written back verbatim.
class ConfigSchemaEditor extends StatelessWidget {
  /// The plugin's `config_schema`. Anything that is not a schema object with
  /// `type: object` renders as `null` from [isEditableSchema].
  final Map<String, dynamic> schema;

  /// Current config values. `null` means "not set yet".
  final Map<String, dynamic> values;

  /// Called with the fully updated config map.
  final void Function(Map<String, dynamic>) onChanged;

  /// Disables interaction while the form is saving.
  final bool enabled;

  const ConfigSchemaEditor({
    required this.schema,
    required this.values,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  /// Returns the schema object when it is something this editor can render,
  /// or `null` when the step should show no config UI at all.
  static Map<String, dynamic>? editableSchema(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.map((key, value) => MapEntry(key.toString(), value));
    if (map['type'] != 'object') return null;
    final properties = map['properties'];
    if (properties is! Map || properties.isEmpty) return null;
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final properties = _asMap(schema['properties']) ?? const {};
    final required = _requiredNames(schema['required']);
    final allowsExtra = schema['additionalProperties'] == true;
    final extra = allowsExtra ? _unclaimedValues(properties) : const {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in properties.entries)
          if (_asMap(entry.value) case final property?)
            _ConfigField(
              path: entry.key,
              label: _label(entry.key, property),
              description: property['description'] as String?,
              property: property,
              value: values[entry.key],
              required: required.contains(entry.key),
              enabled: enabled,
              onChanged: (next) => _emit(entry.key, next),
            ),
        if (allowsExtra)
          _ConfigField(
            // Also covers a config that already carries undeclared keys: the
            // schema permits them, so they stay visible and editable instead of
            // being dropped on save.
            path: 'additional',
            label: context.l10n.widgetConfigAdditionalFields,
            description: context.l10n.widgetConfigAdditionalFieldsHelp,
            property: const {'type': 'object'},
            value: extra,
            required: false,
            enabled: enabled,
            onChanged: (next) {
              final base = {
                for (final key in properties.keys)
                  if (values.containsKey(key)) key: values[key],
              };
              onChanged(next is Map ? {...base, ...next} : base);
            },
          ),
      ],
    );
  }

  void _emit(String key, Object? next) {
    final updated = {...values};
    if (next == null) {
      updated.remove(key);
    } else {
      updated[key] = next;
    }
    onChanged(updated);
  }

  /// Values present in [values] whose key is not declared in the schema, so a
  /// schema-less addition (allowed when `additionalProperties: true`) stays
  /// visible and editable instead of being silently dropped on save.
  Map<String, dynamic> _unclaimedValues(Map properties) => {
    for (final entry in values.entries)
      if (!properties.containsKey(entry.key)) entry.key: entry.value,
  };

  static String _label(String key, Map property) =>
      (property['title'] as String?)?.trim().isNotEmpty == true
      ? property['title'] as String
      : key;

  static Set<String> _requiredNames(dynamic raw) => raw is List
      ? {
          for (final name in raw)
            if (name is String) name,
        }
      : const {};
}

class _ConfigField extends StatefulWidget {
  final String path;
  final String label;
  final String? description;
  final Map property;
  final Object? value;
  final bool required;
  final bool enabled;
  final void Function(Object?) onChanged;

  const _ConfigField({
    required this.path,
    required this.label,
    required this.description,
    required this.property,
    required this.value,
    required this.required,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<_ConfigField> createState() => _ConfigFieldState();
}

class _ConfigFieldState extends State<_ConfigField> {
  late final TextEditingController _controller = TextEditingController(
    text: _textFor(widget.value),
  );

  /// Text the controller should show for [value].
  static String _textFor(Object? value) => switch (value) {
    null => '',
    final String text => text,
    final Object other => _prettyJson(other),
  };

  @override
  void didUpdateWidget(_ConfigField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only resync when the value changed from the outside. Writing the
    // controller during build would re-enter the form's change notification;
    // a value that already matches what the user typed needs no write.
    if (oldWidget.value == widget.value) return;
    final text = _textFor(widget.value);
    if (_controller.text == text) return;
    // Defer so an in-flight build/frame finishes first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.text != text) _controller.text = text;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final property = widget.property;
    final type = property['type'];
    final enumValues = property['enum'];
    final l10n = context.l10n;
    final description = (<String?>[
      widget.description,
      if (widget.required) l10n.widgetConfigRequired,
    ]).whereType<String>().where((s) => s.isNotEmpty).join(' ');

    final Widget field;
    // Only scalar enums can be dropdown items: object/array enum members have no
    // value equality, so they could never match a stored value and would trip
    // DropdownButton's duplicate-value assertion.
    final scalarEnum =
        enumValues is List &&
        enumValues.isNotEmpty &&
        enumValues.every(
          (option) =>
              option == null ||
              option is String ||
              option is num ||
              option is bool,
        );
    if (scalarEnum) {
      final allowed = [for (final option in enumValues) option];
      final current = allowed.contains(widget.value) ? widget.value : null;
      field = DropdownButtonFormField<Object?>(
        initialValue: current,
        isDense: true,
        isExpanded: true,
        items: [
          if (!widget.required)
            DropdownMenuItem<Object?>(
              value: null,
              child: Text(l10n.widgetConfigUnset),
            ),
          for (final option in allowed)
            DropdownMenuItem<Object?>(
              value: option,
              child: Text('$option', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: widget.enabled ? widget.onChanged : null,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: description.isEmpty ? null : description,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      );
    } else {
      switch (type) {
        case 'boolean':
          field = SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              widget.label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: description.isEmpty ? null : Text(description),
            value: widget.value == true,
            onChanged: widget.enabled
                ? (on) => widget.onChanged(on ? true : null)
                : null,
            dense: true,
          );
        case 'integer':
        case 'number':
          field = TextFormField(
            controller: _controller,
            enabled: widget.enabled,
            keyboardType: TextInputType.numberWithOptions(
              decimal: type == 'number',
              signed: true,
            ),
            decoration: InputDecoration(
              labelText: widget.label,
              helperText: description.isEmpty ? null : description,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (text) => widget.onChanged(
              _parseNumber(text, integral: type == 'integer'),
            ),
          );
        case 'array':
          field = TextFormField(
            controller: _controller,
            enabled: widget.enabled,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            style: monoStyle(const TextStyle(fontSize: 12)),
            decoration: InputDecoration(
              labelText: widget.label,
              helperText: description.isEmpty
                  ? l10n.widgetConfigJsonArray
                  : l10n.widgetConfigJsonArrayWith(description),
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (text) {
              final trimmed = text.trim();
              if (trimmed.isEmpty) return widget.onChanged(null);
              final decoded = _tryDecode(trimmed);
              if (decoded is List) widget.onChanged(decoded);
            },
          );
        case 'object':
          // Nested objects stay JSON, but must decode back to a map — emitting
          // the raw text would change the value's type and the daemon would
          // reject the step as `invalid plugin config`.
          field = TextFormField(
            controller: _controller,
            enabled: widget.enabled,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            style: monoStyle(const TextStyle(fontSize: 12)),
            decoration: InputDecoration(
              labelText: widget.label,
              helperText: description.isEmpty
                  ? l10n.widgetConfigJsonObject
                  : l10n.widgetConfigJsonObjectWith(description),
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (text) {
              final trimmed = text.trim();
              if (trimmed.isEmpty) return widget.onChanged(null);
              final decoded = _tryDecode(trimmed);
              if (decoded is Map) {
                widget.onChanged(
                  decoded.map((key, value) => MapEntry(key.toString(), value)),
                );
              }
            },
          );
        default:
          final secret = property['secret'] == true;
          final multiline = property['format'] == null && !secret;
          field = TextFormField(
            controller: _controller,
            enabled: widget.enabled,
            obscureText: secret,
            maxLines: multiline ? null : 1,
            keyboardType: multiline
                ? TextInputType.multiline
                : TextInputType.text,
            decoration: InputDecoration(
              labelText: widget.label,
              helperText: description.isEmpty
                  ? (secret ? l10n.widgetConfigStoredPlainText : null)
                  : (secret
                        ? l10n.widgetConfigStoredPlainTextWith(description)
                        : description),
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (text) => widget.onChanged(text.isEmpty ? null : text),
          );
      }
    }

    return Padding(padding: const EdgeInsets.only(bottom: 12), child: field);
  }
}

Object? _parseNumber(String raw, {required bool integral}) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (integral) {
    // "1.5" must not slip through as a number: the daemon types the field as
    // integer and would reject the step.
    return int.tryParse(text);
  }
  return num.tryParse(text);
}

Map<String, dynamic>? _asMap(dynamic value) => value is Map
    ? value.map((key, item) => MapEntry(key.toString(), item))
    : null;

String _prettyJson(Object value) =>
    const JsonEncoder.withIndent('  ').convert(value);

Object? _tryDecode(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}

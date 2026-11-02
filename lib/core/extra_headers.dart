/// The value forms one `extra_headers` entry can take, mirroring the daemon's
/// `config.HeaderValue`: a header carries **exactly one** of [headerForms].
///
/// On the wire a literal is a bare string (`"originator": "pi"`) so a config
/// round-trips to the YAML it came from; the other two are single-key objects
/// (`{"from_claim": "..."}`, `{"template": "..."}`).
const headerForms = ['literal', 'from_claim', 'template'];

/// The only variables a `template` value may reference. The set is closed on
/// purpose — templates are data served by a provider catalog, so they must not
/// be able to read the environment or evaluate an expression.
const headerTemplateVars = ['os', 'os_release', 'arch'];

/// Mirrors the daemon's `config.ValidateHeaderValues`, which runs on every
/// downstream create/update. Names are visited in sorted order so the first
/// reported problem is deterministic, and a value missing a form is rejected
/// because the daemon's `HeaderValue.Form()` reports "" for it.
///
/// Lives here rather than beside the editor so services can validate a payload
/// without importing a widget.
String? validateExtraHeaders(Object? encoded) {
  if (encoded == null) return null;
  if (encoded is! Map) return 'Custom headers must be a map of header names.';
  final entries = encoded.entries.toList()
    ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
  for (final entry in entries) {
    final name = entry.key.toString();
    if (name.trim().isEmpty) return 'A custom header name is empty.';
    if (_hasControl(name)) return 'Header "$name" cannot contain newlines.';
    final problem = _validateHeaderValue(name, entry.value);
    if (problem != null) return problem;
  }
  return null;
}

String? _validateHeaderValue(String name, Object? encoded) {
  String form;
  String body;
  if (encoded is String) {
    form = 'literal';
    body = encoded;
  } else if (encoded is Map && encoded.length == 1) {
    form = encoded.keys.single.toString();
    final inner = encoded.values.single;
    if (!headerForms.contains(form) || inner is! String) {
      return _formProblem(name);
    }
    body = inner;
  } else {
    return _formProblem(name);
  }
  // The daemon treats an empty body as "no form set", which then fails its own
  // "exactly one form" check — so an empty value is not saveable. A
  // whitespace-only body *is* set, and a literal of a single space is legal.
  if (body.isEmpty) return 'Header "$name" needs a value.';
  if (_hasControl(body)) return 'Header "$name" cannot contain newlines.';
  return switch (form) {
    'from_claim' => _validateClaimPath(name, body),
    'template' => _validateTemplate(name, body),
    _ => null,
  };
}

String _formProblem(String name) =>
    'Header "$name": set exactly one of literal, from_claim or template.';

bool _hasControl(String value) => RegExp(r'[\r\n]').hasMatch(value);

/// A claim path is a dotted route (`auth.tenant.id`) or a single leaf name
/// (`chatgpt_account_id`, resolved by searching at any depth).
String? _validateClaimPath(String name, String path) {
  final segments = path.split('.');
  if (segments.length == 1 && segments.first.trim().isEmpty) {
    return 'Header "$name" has an empty claim path.';
  }
  for (final segment in segments) {
    if (segment.isEmpty) {
      return 'Claim path "$path" has an empty segment.';
    }
    for (final unit in segment.codeUnits) {
      if (unit <= 0x20 || unit == 0x7f) {
        return 'Claim path "$path" has a segment with whitespace.';
      }
    }
  }
  return null;
}

String? _validateTemplate(String name, String template) {
  var rest = template;
  while (true) {
    final open = rest.indexOf('{');
    if (open < 0) break;
    final shut = rest.indexOf('}', open);
    if (shut < 0) {
      return 'Template for "$name" has an unclosed "{".';
    }
    final variable = rest.substring(open + 1, shut);
    if (!headerTemplateVars.contains(variable)) {
      return 'Template for "$name" uses unknown variable {$variable}; allowed: '
          '${headerTemplateVars.map((v) => '{$v}').join(', ')}.';
    }
    rest = rest.substring(shut + 1);
  }
  if (rest.contains('{') || rest.contains('}')) {
    return 'Template for "$name" has a stray brace.';
  }
  return null;
}

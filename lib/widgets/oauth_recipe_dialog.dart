import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'extra_headers_editor.dart';

// Auth blocks from Tresor v0.11.0 config.example.yaml. YAML space-delimited
// scopes become wire arrays; scalar authorize parameters become strings.
const oauthRecipePresets = <String, Map<String, dynamic>>{
  'ChatGPT / Codex': {
    'type': 'oauth',
    'flow': 'device',
    'device_auth_url':
        'https://auth.openai.com/api/accounts/deviceauth/usercode',
    'device_token_url': 'https://auth.openai.com/api/accounts/deviceauth/token',
    'device_verify_url': 'https://auth.openai.com/codex/device',
    'token_url': 'https://auth.openai.com/oauth/token',
    'client_id': 'app_EMoamEEZ73f0CkXaXp7hrann',
    'device_redirect_uri': 'https://auth.openai.com/deviceauth/callback',
    // Identity headers are declared data now, not server-side injection. Without
    // chatgpt-account-id the Codex backend rejects an otherwise valid token.
    'extra_headers': {
      'chatgpt-account-id': {
        'from_claim': 'https://api.openai.com/auth.chatgpt_account_id',
      },
      'originator': 'pi',
      'User-Agent': {'template': 'pi ({os} {os_release}; {arch})'},
    },
  },
  'Grok': {
    'type': 'oauth',
    'flow': 'auth_code',
    'discovery_url': 'https://auth.x.ai/.well-known/openid-configuration',
    'client_id': 'b1a00492-073a-47ea-816f-4c329264a828',
    'scopes': [
      'openid',
      'profile',
      'email',
      'offline_access',
      'grok-cli:access',
      'api:access',
    ],
    // x.ai issues short-lived tokens without a standard expiry, so the daemon
    // needs all of these to refresh reliably. Omitting them lets the login
    // succeed and then fail later in ways the user cannot diagnose.
    'request_nonce': true,
    'require_refresh_token': true,
    'default_token_lifetime_secs': 3600,
    'refresh_on_unknown_expiry': true,
    'refresh_skew_secs': 120,
    'allowed_endpoint_hosts': ['x.ai', '*.x.ai'],
    'persist_discovered_endpoints': true,
  },
};

/// Validates a complete draft before any credential replacement is sent.
String? validateOAuthRecipe(Map<String, dynamic> recipe) {
  final flow = recipe['flow'];
  if (flow != 'auth_code' && flow != 'device')
    return 'Choose auth_code or device flow.';
  for (final field in [
    'authorization_url',
    'token_url',
    'discovery_url',
    'device_auth_url',
    'device_token_url',
    'device_verify_url',
    'device_redirect_uri',
  ]) {
    final value = recipe[field];
    if (value == null || value == '') continue;
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return '$field must be an absolute HTTP(S) URL without credentials or a fragment.';
    }
  }
  bool missing(String field) => recipe[field] == null || recipe[field] == '';
  if (flow == 'auth_code' &&
      missing('discovery_url') &&
      (missing('authorization_url') || missing('token_url'))) {
    return 'Auth-code flow requires authorization_url and token_url, or discovery_url.';
  }
  if (flow == 'device' &&
      (missing('device_auth_url') || missing('device_token_url'))) {
    return 'Device flow requires device_auth_url and device_token_url. Supply token_url too when the provider exchanges a code.';
  }
  final port = recipe['redirect_port'];
  if (port != null && (port is! int || port < 0 || port > 65535)) {
    return 'redirect_port must be 0 (default) or a port between 1 and 65535.';
  }
  final path = recipe['redirect_path'];
  if (path != null &&
      path != '' &&
      (path is! String || validateFormatPath(path) != null)) {
    return 'redirect_path must be a relative path starting with /, not //.';
  }
  // Authorize params are scalars by definition; headers accept the daemon's
  // three value forms and get their own validator.
  final params = recipe['extra_authorize_params'];
  if (params != null &&
      (params is! Map<String, dynamic> ||
          params.entries.any(
            (entry) => entry.key.isEmpty || entry.value is! String,
          ))) {
    return 'extra_authorize_params must contain nonempty keys and string values.';
  }
  final headers = validateExtraHeaders(recipe['extra_headers']);
  if (headers != null) return headers;
  return validateAllowedEndpointHosts(recipe['allowed_endpoint_hosts']);
}

/// Mirrors the daemon's `validHostPattern`: lowercase DNS labels, each 1-63
/// characters, no leading or trailing hyphen, optionally one leading `*.`.
/// Validated client-side so the user sees the error in the field rather than the
/// daemon's rejection after the fact.
String? validateAllowedEndpointHosts(Object? value) {
  if (value == null) return null;
  if (value is! List) return 'Allowed endpoint hosts must be a list of hosts.';
  for (final raw in value) {
    if (raw is! String || raw.isEmpty) {
      return 'Endpoint host entries must be nonempty strings.';
    }
    // The daemon lowercases and strips one trailing dot before validating.
    final normalized = raw.toLowerCase();
    final problem = _hostPatternProblem(
      normalized.endsWith('.')
          ? normalized.substring(0, normalized.length - 1)
          : normalized,
    );
    if (problem != null) {
      return 'Invalid allowed endpoint host "$raw": $problem';
    }
  }
  return null;
}

String? _hostPatternProblem(String pattern) {
  var host = pattern;
  if (host.startsWith('*.')) {
    host = host.substring(2);
  } else if (host.contains('*')) {
    return 'a wildcard may only appear once, as a leading *.';
  }
  if (host.isEmpty) return 'the host is empty.';
  if (host.contains(RegExp(r'[:/\\_ ]'))) {
    return 'hosts cannot contain ports, paths, backslashes, underscores or '
        'spaces.';
  }
  for (final label in host.split('.')) {
    if (label.isEmpty) return 'labels cannot be empty.';
    if (label.length > 63) return 'labels cannot exceed 63 characters.';
    if (label.startsWith('-') || label.endsWith('-')) {
      return 'labels cannot start or end with a hyphen.';
    }
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(label)) {
      return 'labels may only contain a-z, 0-9 and hyphens.';
    }
  }
  return null;
}

/// Complete daemon wire recipe, edited locally until an explicit save.
Future<void> showOAuthRecipeDialog({
  required BuildContext context,
  required DownstreamAuth recipe,
  required Future<void> Function(DownstreamAuth, SecretIntent) onSave,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _RecipeDialog(recipe: recipe, onSave: onSave),
  );
}

class _RecipeDialog extends StatefulWidget {
  final DownstreamAuth recipe;
  final Future<void> Function(DownstreamAuth, SecretIntent) onSave;
  const _RecipeDialog({required this.recipe, required this.onSave});
  @override
  State<_RecipeDialog> createState() => _RecipeDialogState();
}

class _RecipeDialogState extends State<_RecipeDialog> {
  static const strings = [
    'authorization_url',
    'token_url',
    'discovery_url',
    'redirect_path',
    'device_auth_url',
    'device_token_url',
    'device_verify_url',
    'device_redirect_uri',
    'client_id',
  ];
  static const integers = [
    'redirect_port',
    'refresh_skew_secs',
    'default_token_lifetime_secs',
  ];

  /// Behavioural settings a preset may set and that the daemon reads at runtime.
  static const policyKeys = [
    'request_nonce',
    'require_refresh_token',
    'refresh_on_unknown_expiry',
    'persist_discovered_endpoints',
    'allowed_endpoint_hosts',
  ];
  static const jsonFields = [
    'scopes',
    'extra_authorize_params',
    'extra_headers',
  ];
  final controllers = <String, TextEditingController>{};
  final secret = TextEditingController();
  String flow = 'auth_code';
  String secretIntent = 'preserve';
  bool busy = false;
  String? error;
  String? preset;

  /// Preset keys with no editor in this dialog — the policy block, notably. They
  /// are carried through to the saved block verbatim: a preset that describes a
  /// working provider must not arrive at the daemon with half its recipe missing.
  final unrendered = <String, dynamic>{};

  /// The keys a preset owns outright. Applying a preset replaces this whole
  /// namespace, so switching from a Grok recipe to a Codex one cannot inherit
  /// `allowed_endpoint_hosts: [x.ai]` — the daemon then rejects OpenAI's own
  /// endpoints at login, which is the "authenticates, then fails" trap this
  /// section exists to remove.
  /// Only the keys this dialog cannot render. Every rendered field is already
  /// owned by its controller, which `applyPreset` blanks and `save()` rewrites
  /// or removes, so listing one here would be redundant.
  ///
  /// `wire` is deliberately absent: no preset declares one, and §5 requires a
  /// profile-installed provider's dialect to survive verbatim. Stripping it here
  /// would delete the dialect of the provider the user was editing.
  static const presetOwned = policyKeys;

  void applyPreset(String name) {
    final draft = oauthRecipePresets[name]!;
    unrendered
      ..clear()
      ..addEntries(
        draft.entries.where(
          (entry) =>
              !strings.contains(entry.key) &&
              !integers.contains(entry.key) &&
              !jsonFields.contains(entry.key) &&
              entry.key != 'flow' &&
              entry.key != 'type',
        ),
      );
    setState(() {
      preset = name;
      flow = draft['flow'] as String;
      for (final field in [...strings, ...integers, ...jsonFields]) {
        final value = draft[field];
        controllers[field]!.text = value == null
            ? ''
            : jsonFields.contains(field)
            ? jsonEncode(value)
            : value.toString();
      }
      // Never reuse a different provider's stored secret implicitly.
      secret.clear();
      secretIntent = 'clear';
      error = null;
    });
  }

  @override
  void initState() {
    super.initState();
    final json = widget.recipe.toJson();
    secretIntent = json['client_secret'] is String ? 'preserve' : 'clear';
    flow = json['flow'] == 'device' ? 'device' : 'auth_code';
    for (final field in [...strings, ...integers, ...jsonFields]) {
      final value = json[field];
      controllers[field] = TextEditingController(
        text: value == null
            ? ''
            : jsonFields.contains(field)
            ? jsonEncode(value)
            : value.toString(),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    secret.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // An applied preset is the source of truth for the keys it owns: whatever
      // the stored block held there belongs to a different provider.
      final stored = widget.recipe.toJson();
      if (preset != null) presetOwned.forEach(stored.remove);
      final json = stored
        ..['type'] = 'oauth'
        ..['flow'] = flow
        // Keys the preset sets but this dialog has no widget for (the policy
        // block). They follow the preset, since nothing here can edit them.
        ..addAll(preset == null ? const {} : unrendered);
      // Masks are never draft edits. The service merges explicit secret intent.
      json.remove('client_secret');
      for (final field in [...strings, ...integers, ...jsonFields]) {
        final text = controllers[field]!.text.trim();
        if (text.isEmpty) {
          json.remove(field);
          continue;
        }
        if (integers.contains(field)) {
          final number = int.tryParse(text);
          if (number == null || number < 0) {
            throw FormatException('$field must be a nonnegative integer');
          }
          json[field] = number;
        } else if (jsonFields.contains(field)) {
          final value = jsonDecode(text);
          if (field == 'scopes') {
            if (value is! List || value.any((item) => item is! String)) {
              throw const FormatException(
                'scopes must be a JSON array of strings',
              );
            }
          } else if (value is! Map<String, dynamic>) {
            throw FormatException('$field must be a JSON object.');
          } else if (field == 'extra_headers') {
            // Values are literals (bare strings) or one-form objects; the
            // dedicated validator owns the rules.
            final problem = validateExtraHeaders(value);
            if (problem != null) throw FormatException(problem);
          } else if (value.values.any((item) => item is! String)) {
            throw FormatException(
              '$field must be a JSON object of string values',
            );
          }
          json[field] = value;
        } else {
          json[field] = text;
        }
      }
      final validation = validateOAuthRecipe(json);
      if (validation != null) throw FormatException(validation);
      final intent = switch (secretIntent) {
        'change' => SecretIntent.change(secret.text),
        'clear' => const SecretIntent.clear(),
        _ => const SecretIntent.preserve(),
      };
      await widget.onSave(DownstreamAuth.fromJson(json), intent);
      if (mounted) Navigator.pop(context);
    } catch (failure) {
      if (mounted) setState(() => error = 'Recipe not saved: $failure');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Edit OAuth recipe'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Draft only. Save the complete recipe before login. Scopes use a JSON array; extra_authorize_params uses a JSON object of strings. Custom header values are a bare string, or one of {"from_claim": …} / {"template": …} / {"literal": …}. Unknown recipe fields are retained.',
              ),
              DropdownButtonFormField<String>(
                initialValue: preset,
                decoration: const InputDecoration(
                  labelText: 'Apply editable recipe preset',
                ),
                items: [
                  for (final name in oauthRecipePresets.keys)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: busy ? null : (value) => applyPreset(value!),
              ),
              if (preset != null)
                Text(switch (preset) {
                  'ChatGPT / Codex' =>
                    'Auth draft only. Also configure base URL https://chatgpt.com/backend-api/codex, format openai_responses and request path /responses in the provider editor.',
                  'Grok' =>
                    'Auth draft only. Provider base URL: https://api.x.ai/v1; format: openai.',
                  _ => '',
                }),
              DropdownButtonFormField<String>(
                key: ValueKey('flow-$preset'),
                initialValue: flow,
                decoration: const InputDecoration(labelText: 'flow'),
                items: const [
                  DropdownMenuItem(
                    value: 'auth_code',
                    child: Text('auth_code'),
                  ),
                  DropdownMenuItem(value: 'device', child: Text('device')),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => flow = value!),
              ),
              for (final field in [...strings, ...integers, ...jsonFields])
                TextField(
                  controller: controllers[field],
                  enabled: !busy,
                  decoration: InputDecoration(labelText: field),
                ),
              DropdownButtonFormField<String>(
                key: ValueKey('secret-$preset'),
                initialValue: secretIntent,
                decoration: const InputDecoration(
                  labelText: 'client_secret intent',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'preserve',
                    child: Text('Preserve stored secret'),
                  ),
                  DropdownMenuItem(
                    value: 'change',
                    child: Text('Change secret'),
                  ),
                  DropdownMenuItem(
                    value: 'clear',
                    child: Text('Clear / public client'),
                  ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => secretIntent = value!),
              ),
              if (secretIntent == 'change')
                TextField(
                  controller: secret,
                  obscureText: true,
                  enabled: !busy,
                  decoration: const InputDecoration(labelText: 'client_secret'),
                ),
              if (error != null) Text(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Saving…' : 'Save recipe'),
        ),
      ],
    ),
  );
}

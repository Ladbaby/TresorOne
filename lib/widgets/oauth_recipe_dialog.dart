import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/downstream.dart';
import '../services/downstream_service.dart';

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
  },
  'Gemini': {
    'type': 'oauth',
    'flow': 'auth_code',
    'authorization_url': 'https://accounts.google.com/o/oauth2/auth',
    'token_url': 'https://oauth2.googleapis.com/token',
    'scopes': ['https://www.googleapis.com/auth/generative-language'],
    'extra_authorize_params': {'access_type': 'offline', 'prompt': 'true'},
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
  for (final field in ['extra_authorize_params', 'extra_headers']) {
    final value = recipe[field];
    if (value != null &&
        (value is! Map<String, dynamic> ||
            value.entries.any(
              (entry) =>
                  entry.key.isEmpty ||
                  entry.value is! String ||
                  (field == 'extra_headers' &&
                      (RegExp(r'[\r\n]').hasMatch(entry.key) ||
                          RegExp(r'[\r\n]').hasMatch(entry.value as String))),
            ))) {
      return '$field must contain nonempty keys and string values (headers cannot contain newlines).';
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
  static const integers = ['redirect_port', 'refresh_skew_secs'];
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

  void applyPreset(String name) {
    final draft = oauthRecipePresets[name]!;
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
      secretIntent = name == 'Gemini' ? 'change' : 'clear';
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
      final json = widget.recipe.toJson()
        ..['type'] = 'oauth'
        ..['flow'] = flow;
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
          } else if (value is! Map<String, dynamic> ||
              value.values.any((item) => item is! String)) {
            throw FormatException(
              '$field must be a JSON object of string values',
            );
          }
          json[field] = value;
        } else {
          json[field] = text;
        }
      }
      if (preset == 'Gemini' &&
          (controllers['client_id']!.text.trim().isEmpty ||
              secretIntent == 'clear' ||
              (secretIntent == 'change' &&
                  (secret.text.trim().isEmpty || secret.text == '***')) ||
              (secretIntent == 'preserve' &&
                  widget.recipe.toJson()['client_secret'] is! String))) {
        throw const FormatException(
          'Gemini confidential clients require your client_id and client_secret. Use a stored secret only if it belongs to this client.',
        );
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
                'Draft only. Save the complete recipe before login. Scopes use a JSON array; parameter/header maps use JSON objects. Unknown recipe fields are retained.',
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
                    'Auth draft only. Provider base URL: https://cli-chat-proxy.grok.com/v1; format: openai.',
                  _ =>
                    'Auth draft only. Provider base URL: https://generativelanguage.googleapis.com; format: gemini. Supply your confidential client ID and secret. No example credentials are inserted.',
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

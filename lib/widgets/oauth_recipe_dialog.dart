import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'extra_headers_editor.dart';

/// English strings for validators called outside a build context (tests,
/// service layers); UI callers pass their `context.l10n`.
AppLocalizations _fallbackL10n() => lookupAppLocalizations(const Locale('en'));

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
String? validateOAuthRecipe(
  Map<String, dynamic> recipe, {
  AppLocalizations? l10n,
}) {
  final t = l10n ?? _fallbackL10n();
  final flow = recipe['flow'];
  if (flow != 'auth_code' && flow != 'device') return t.oauthChooseFlow;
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
      return t.oauthFieldAbsoluteUrl(field);
    }
  }
  bool missing(String field) => recipe[field] == null || recipe[field] == '';
  if (flow == 'auth_code' &&
      missing('discovery_url') &&
      (missing('authorization_url') || missing('token_url'))) {
    return t.oauthAuthCodeRequires;
  }
  if (flow == 'device' &&
      (missing('device_auth_url') || missing('device_token_url'))) {
    return t.oauthDeviceRequires;
  }
  final port = recipe['redirect_port'];
  if (port != null && (port is! int || port < 0 || port > 65535)) {
    return t.oauthRedirectPortInvalid;
  }
  final path = recipe['redirect_path'];
  if (path != null &&
      path != '' &&
      (path is! String || validateFormatPath(path) != null)) {
    return t.oauthRedirectPathInvalid;
  }
  // Authorize params are scalars by definition; headers accept the daemon's
  // three value forms and get their own validator.
  final params = recipe['extra_authorize_params'];
  if (params != null &&
      (params is! Map<String, dynamic> ||
          params.entries.any(
            (entry) => entry.key.isEmpty || entry.value is! String,
          ))) {
    return t.oauthExtraParamsInvalid;
  }
  final headers = validateExtraHeaders(recipe['extra_headers']);
  if (headers != null) return headers;
  return validateAllowedEndpointHosts(
    recipe['allowed_endpoint_hosts'],
    l10n: l10n,
  );
}

/// Mirrors the daemon's `validHostPattern`: lowercase DNS labels, each 1-63
/// characters, no leading or trailing hyphen, optionally one leading `*.`.
/// Validated client-side so the user sees the error in the field rather than the
/// daemon's rejection after the fact.
String? validateAllowedEndpointHosts(Object? value, {AppLocalizations? l10n}) {
  final t = l10n ?? _fallbackL10n();
  if (value == null) return null;
  if (value is! List) return t.oauthHostsMustBeList;
  for (final raw in value) {
    if (raw is! String || raw.isEmpty) {
      return t.oauthHostsNonemptyStrings;
    }
    // The daemon lowercases and strips one trailing dot before validating.
    final normalized = raw.toLowerCase();
    final problem = _hostPatternProblem(
      normalized.endsWith('.')
          ? normalized.substring(0, normalized.length - 1)
          : normalized,
      t,
    );
    if (problem != null) {
      return t.oauthHostInvalid(raw, problem);
    }
  }
  return null;
}

String? _hostPatternProblem(String pattern, AppLocalizations t) {
  var host = pattern;
  if (host.startsWith('*.')) {
    host = host.substring(2);
  } else if (host.contains('*')) {
    return t.oauthHostWildcardOnce;
  }
  if (host.isEmpty) return t.oauthHostEmpty;
  if (host.contains(RegExp(r'[:/\\_ ]'))) {
    return t.oauthHostNoPortsPaths;
  }
  for (final label in host.split('.')) {
    if (label.isEmpty) return t.oauthHostLabelEmpty;
    if (label.length > 63) return t.oauthHostLabelTooLong;
    if (label.startsWith('-') || label.endsWith('-')) {
      return t.oauthHostLabelHyphen;
    }
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(label)) {
      return t.oauthHostLabelChars;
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
    final l10n = context.l10n;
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
            throw FormatException(l10n.oauthFieldNonnegativeInteger(field));
          }
          json[field] = number;
        } else if (jsonFields.contains(field)) {
          final value = jsonDecode(text);
          if (field == 'scopes') {
            if (value is! List || value.any((item) => item is! String)) {
              throw FormatException(l10n.oauthScopesJsonArray);
            }
          } else if (value is! Map<String, dynamic>) {
            throw FormatException(l10n.oauthFieldJsonObject(field));
          } else if (field == 'extra_headers') {
            // Values are literals (bare strings) or one-form objects; the
            // dedicated validator owns the rules.
            final problem = validateExtraHeaders(value);
            if (problem != null) throw FormatException(problem);
          } else if (value.values.any((item) => item is! String)) {
            throw FormatException(l10n.oauthFieldJsonStringObject(field));
          }
          json[field] = value;
        } else {
          json[field] = text;
        }
      }
      final validation = validateOAuthRecipe(json, l10n: l10n);
      if (validation != null) throw FormatException(validation);
      final intent = switch (secretIntent) {
        'change' => SecretIntent.change(secret.text),
        'clear' => const SecretIntent.clear(),
        _ => const SecretIntent.preserve(),
      };
      await widget.onSave(DownstreamAuth.fromJson(json), intent);
      if (mounted) Navigator.pop(context);
    } catch (failure) {
      if (mounted) {
        setState(() => error = l10n.oauthRecipeNotSaved('$failure'));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(l10n.oauthDialogTitle),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.oauthDialogIntro),
                DropdownButtonFormField<String>(
                  initialValue: preset,
                  decoration: InputDecoration(labelText: l10n.oauthPresetLabel),
                  items: [
                    for (final name in oauthRecipePresets.keys)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: busy ? null : (value) => applyPreset(value!),
                ),
                if (preset != null)
                  Text(switch (preset) {
                    'ChatGPT / Codex' => l10n.oauthPresetHintCodex,
                    'Grok' => l10n.oauthPresetHintGrok,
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
                  decoration: InputDecoration(
                    labelText: l10n.oauthSecretIntentLabel,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'preserve',
                      child: Text(l10n.oauthSecretPreserve),
                    ),
                    DropdownMenuItem(
                      value: 'change',
                      child: Text(l10n.oauthSecretChange),
                    ),
                    DropdownMenuItem(
                      value: 'clear',
                      child: Text(l10n.oauthSecretClear),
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
                    decoration: const InputDecoration(
                      labelText: 'client_secret',
                    ),
                  ),
                if (error != null) Text(error!),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? l10n.widgetSaving : l10n.oauthSaveRecipe),
          ),
        ],
      ),
    );
  }
}

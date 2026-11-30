import 'package:flutter/material.dart';

import 'collapsible_section.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'oauth_recipe_dialog.dart';

/// Inline daemon recipe editor. Writes complete validated drafts on blur.
class OAuthRecipeEditor extends StatefulWidget {
  final DownstreamAuth recipe;
  final bool enabled;
  final Future<void> Function(DownstreamAuth, SecretIntent) onSave;

  /// The row's **current** stored header block, re-read from the provider on
  /// every build. The save path replaces the whole auth block, so re-sending the
  /// value captured at [initState] would revert a header edit made in the detail
  /// pane's ADVANCED REQUEST block in the meantime. This is not edited here.
  final Map<String, Object?>? storedHeaders;

  const OAuthRecipeEditor({
    super.key,
    required this.recipe,
    this.enabled = true,
    this.storedHeaders,
    required this.onSave,
  });
  @override
  State<OAuthRecipeEditor> createState() => _EditorState();
}

class _EditorState extends State<OAuthRecipeEditor> {
  static const labels = {
    'discovery_url': 'Discovery URL',
    'authorization_url': 'Authorization URL',
    'token_url': 'Token URL',
    'device_auth_url': 'Device Auth URL',
    'device_token_url': 'Device Token URL',
    'device_verify_url': 'Verify URL',
    'device_redirect_uri': 'Device Redirect URI',
    'client_id': 'Client ID',
    'scopes': 'Scopes',
    'redirect_port': 'Redirect port',
    'redirect_path': 'Redirect path',
    'refresh_skew_secs': 'Refresh skew (seconds)',
    'default_token_lifetime_secs': 'Default token lifetime (seconds)',
  };

  /// Localized display label for a recipe field. The English map above stays
  /// as the stable reference; only this mapping is translated.
  static String fieldLabel(AppLocalizations l10n, String field) =>
      switch (field) {
        'discovery_url' => l10n.oauthFieldDiscoveryUrl,
        'authorization_url' => l10n.oauthFieldAuthorizationUrl,
        'token_url' => l10n.oauthFieldTokenUrl,
        'device_auth_url' => l10n.oauthFieldDeviceAuthUrl,
        'device_token_url' => l10n.oauthFieldDeviceTokenUrl,
        'device_verify_url' => l10n.oauthFieldVerifyUrl,
        'device_redirect_uri' => l10n.oauthFieldDeviceRedirectUri,
        'client_id' => l10n.oauthFieldClientId,
        'scopes' => l10n.oauthFieldScopes,
        'redirect_port' => l10n.oauthFieldRedirectPort,
        'redirect_path' => l10n.oauthFieldRedirectPath,
        'refresh_skew_secs' => l10n.oauthFieldRefreshSkew,
        'default_token_lifetime_secs' => l10n.oauthFieldDefaultLifetime,
        _ => labels[field] ?? field,
      };
  final fields = <String, TextEditingController>{};
  final nodes = <String, FocusNode>{};
  final maps = <String, List<(TextEditingController, TextEditingController)>>{};

  /// Policy booleans, seeded from the stored block. A `null` value means the
  /// user never expressed a preference, so the key is omitted on save rather
  /// than written as `false` — the daemon treats absent and false differently
  /// for `omitempty` round trips and profiles set these deliberately.
  final policy = <String, bool?>{};
  static const policyFields = {
    'request_nonce': 'Send a request nonce',
    'require_refresh_token': 'Require a refresh token',
    'refresh_on_unknown_expiry': 'Refresh when expiry is unknown',
    'persist_discovered_endpoints': 'Remember discovered endpoints',
  };

  /// Localized display label for a policy toggle (see [fieldLabel]).
  static String policyLabel(AppLocalizations l10n, String key) => switch (key) {
    'request_nonce' => l10n.oauthPolicyNonce,
    'require_refresh_token' => l10n.oauthPolicyRequireRefresh,
    'refresh_on_unknown_expiry' => l10n.oauthPolicyRefreshUnknown,
    'persist_discovered_endpoints' => l10n.oauthPolicyPersistEndpoints,
    _ => policyFields[key] ?? key,
  };

  /// One host per line, as the daemon's `allowed_endpoint_hosts[]`.
  final hosts = TextEditingController();
  late final FocusNode hostsNode;

  /// Read-only: a dialect belongs to a provider profile, not to this editor.
  String? wire;

  /// Live host-pattern error, so the message appears under the field rather than
  /// only in the shared error line after a save attempt.
  String? hostsError;

  /// Parses the text field into the daemon's list form.
  List<String> hostLines() => hosts.text
      .split(RegExp(r'[\n,]'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  void revalidateHosts() {
    final lines = hostLines();
    setState(() {
      hostsError = validateAllowedEndpointHosts(
        lines.isEmpty ? null : lines,
        l10n: context.l10n,
      );
    });
  }

  /// Flow through Scopes are setup-time fields a returning user rarely touches,
  /// so they collapse the same way ADVANCED REQUEST does.
  bool oauthAdvancedOpen = false;
  final retired = <TextEditingController>[];
  final secret = TextEditingController();
  late Map<String, dynamic> baseline;
  late String flow;
  late String intent;
  bool busy = false, dirty = false, pending = false;
  String? error;
  @override
  void initState() {
    super.initState();
    baseline = widget.recipe.toJson();
    flow = baseline['flow'] as String? ?? 'auth_code';
    intent = baseline['client_secret'] is String ? 'preserve' : 'clear';
    for (final field in labels.keys) {
      final value = baseline[field];
      fields[field] = TextEditingController(
        text: value is List ? value.join(' ') : value?.toString() ?? '',
      );
    }
    for (final name in ['extra_authorize_params']) {
      maps[name] = [
        for (final entry in (baseline[name] as Map? ?? {}).entries)
          (
            TextEditingController(text: entry.key.toString()),
            TextEditingController(text: entry.value.toString()),
          ),
      ];
    }
    for (final name in policyFields.keys) {
      final value = baseline[name];
      policy[name] = value is bool ? value : null;
    }
    // Saves on blur like the scalar fields: a multi-line field only gets an
    // `onSubmitted` for the last line, so losing focus is the real signal.
    hostsNode = FocusNode()
      ..addListener(() {
        if (!hostsNode.hasFocus) save();
      });
    final allowed = baseline['allowed_endpoint_hosts'];
    hosts.text = allowed is List ? allowed.join('\n') : '';
    wire = baseline['wire'] is String ? baseline['wire'] as String : null;
    final scalar = baseline['refresh_skew_secs'];
    if (scalar is int) fields['refresh_skew_secs']!.text = '$scalar';
  }

  @override
  void dispose() {
    for (final node in nodes.values) {
      node.dispose();
    }
    hostsNode.dispose();
    for (final c in [
      ...fields.values,
      secret,
      hosts,
      ...retired,
      ...maps.values.expand((rows) => rows.expand((r) => [r.$1, r.$2])),
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void changed() {
    dirty = true;
  }

  Future<void> save() async {
    if (!mounted || !widget.enabled || !dirty) return;
    if (busy) {
      pending = true;
      return;
    }
    final l10n = context.l10n;
    final draft = Map<String, dynamic>.from(baseline)..remove('client_secret');
    draft['flow'] = flow;
    for (final entry in fields.entries) {
      final text = entry.value.text.trim();
      if (text.isEmpty) {
        draft.remove(entry.key);
      } else if ([
        'redirect_port',
        'refresh_skew_secs',
        'default_token_lifetime_secs',
      ].contains(entry.key)) {
        final n = int.tryParse(text);
        if (n == null || n < 0) {
          setState(
            () => error = l10n.oauthFieldNonnegativeInteger(
              fieldLabel(l10n, entry.key),
            ),
          );
          return;
        }
        draft[entry.key] = n;
      } else {
        draft[entry.key] = text;
      }
    }
    for (final entry in maps.entries) {
      final map = <String, String>{};
      for (final row in entry.value) {
        final key = row.$1.text.trim();
        if (key.isEmpty) {
          setState(() => error = l10n.oauthEnterNameOrRemove);
          return;
        }
        if (map.containsKey(key)) {
          setState(() => error = l10n.oauthDuplicateName(key));
          return;
        }
        map[key] = row.$2.text;
      }
      if (map.isEmpty) {
        draft.remove(entry.key);
      } else {
        draft[entry.key] = map;
      }
    }
    // `extra_headers` is not edited here any more: the detail pane's ADVANCED
    // REQUEST block owns it for both auth types. It still has to be carried
    // through, because this PUT replaces the whole auth block — dropping the key
    // would erase whatever the user last saved there. Take the live stored value
    // rather than the snapshot from initState, so saving a recipe never reverts a
    // header edit made since.
    final headers = widget.storedHeaders;
    if (headers == null || headers.isEmpty) {
      draft.remove('extra_headers');
    } else {
      draft['extra_headers'] = headers;
    }
    // Policy booleans: keep an explicit value, drop one the user never set.
    for (final entry in policy.entries) {
      final value = entry.value;
      if (value == null) {
        draft.remove(entry.key);
      } else {
        draft[entry.key] = value;
      }
    }
    // Hosts: blank means no restriction, which is the daemon's default.
    final allowed = hostLines();
    if (allowed.isEmpty) {
      draft.remove('allowed_endpoint_hosts');
    } else {
      draft['allowed_endpoint_hosts'] = allowed;
    }
    final validation = validateOAuthRecipe(draft, l10n: l10n);
    if (validation != null) {
      setState(() => error = validation);
      return;
    }
    if (intent == 'change' && (secret.text.isEmpty || secret.text == '***')) {
      setState(() => error = l10n.oauthEnterNewSecret);
      return;
    }
    setState(() {
      busy = true;
      dirty = false;
      error = null;
    });
    try {
      await widget.onSave(DownstreamAuth.fromJson(draft), switch (intent) {
        'change' => SecretIntent.change(secret.text),
        'clear' => const SecretIntent.clear(),
        _ => const SecretIntent.preserve(),
      });
      if (!mounted) return;
      final storedSecret = baseline['client_secret'];
      baseline = draft;
      if (intent == 'preserve' && storedSecret is String) {
        baseline['client_secret'] = storedSecret;
      }
      if (intent == 'change') {
        baseline['client_secret'] = '***';
        intent = 'preserve';
        secret.clear();
      }
    } catch (e) {
      if (mounted) {
        dirty = true;
        setState(() => error = l10n.oauthRecipeNotSaved('$e'));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (pending) {
          pending = false;
          await save();
        }
      }
    }
  }

  InputDecoration decoration(BuildContext context, {String? hint}) =>
      InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
          fontFamily: 'Consolas',
        ),
        filled: true,
        fillColor: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      );
  Widget row(String label, Widget input) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: LayoutBuilder(
      builder: (context, c) {
        final text = Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
        return c.maxWidth < 480
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, const SizedBox(height: 4), input],
              )
            : Row(
                children: [
                  SizedBox(width: 170, child: text),
                  const SizedBox(width: 12),
                  Expanded(child: input),
                ],
              );
      },
    ),
  );
  Widget input(String name, {bool password = false}) {
    final node = nodes.putIfAbsent(name, () {
      final node = FocusNode();
      node.addListener(() {
        if (!node.hasFocus) save();
      });
      return node;
    });
    return TextField(
      key: ValueKey('oauth-$name'),
      controller: name == 'client_secret' ? secret : fields[name],
      focusNode: node,
      enabled: widget.enabled && !busy,
      obscureText: password,
      onChanged: (_) => changed(),
      onSubmitted: (_) => save(),
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(fontFamily: 'Consolas'),
      decoration: decoration(
        context,
        hint: name == 'scopes' ? context.l10n.oauthScopesHint : null,
      ),
    );
  }

  Widget mapBlock(String name, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 20),
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          OutlinedButton(
            onPressed: busy || !widget.enabled
                ? null
                : () => setState(() {
                    maps[name]!.add((
                      TextEditingController(),
                      TextEditingController(),
                    ));
                    changed();
                  }),
            child: Text(context.l10n.widgetAddInline),
          ),
        ],
      ),
      if (maps[name]!.isEmpty)
        Text(
          context.l10n.widgetNone,
          style: TextStyle(
            fontStyle: FontStyle.italic,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      for (final r in maps[name]!)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(
                child: Focus(
                  onFocusChange: (focused) {
                    if (!focused) save();
                  },
                  child: TextField(
                    controller: r.$1,
                    enabled: widget.enabled && !busy,
                    onChanged: (_) => changed(),
                    onSubmitted: (_) => save(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontFamily: 'Consolas'),
                    decoration: decoration(
                      context,
                      hint: context.l10n.headerName,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Focus(
                  onFocusChange: (focused) {
                    if (!focused) save();
                  },
                  child: TextField(
                    controller: r.$2,
                    enabled: widget.enabled && !busy,
                    onChanged: (_) => changed(),
                    onSubmitted: (_) => save(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontFamily: 'Consolas'),
                    decoration: decoration(
                      context,
                      hint: context.l10n.headerValue,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.l10n.oauthRemoveEntry(label),
                onPressed: busy || !widget.enabled
                    ? null
                    : () => setState(() {
                        maps[name]!.remove(r);
                        retired.addAll([r.$1, r.$2]);
                        changed();
                        Future.microtask(save);
                      }),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CollapsibleSection(
          label: l10n.oauthSectionAdvanced,
          open: oauthAdvancedOpen,
          onToggle: () =>
              setState(() => oauthAdvancedOpen = !oauthAdvancedOpen),
          children: [
            row(
              l10n.oauthFlowLabel,
              DropdownButtonFormField<String>(
                initialValue: flow,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                ),
                isExpanded: true,
                decoration: decoration(context),
                items: [
                  DropdownMenuItem(
                    value: 'auth_code',
                    child: Text(l10n.oauthFlowAuthCode),
                  ),
                  DropdownMenuItem(
                    value: 'device',
                    child: Text(l10n.oauthFlowDevice),
                  ),
                ],
                onChanged: busy || !widget.enabled
                    ? null
                    : (v) => setState(() {
                        flow = v!;
                        changed();
                      }),
              ),
            ),
            for (final name
                in flow == 'device'
                    ? [
                        'device_auth_url',
                        'device_token_url',
                        'device_verify_url',
                        'device_redirect_uri',
                        'token_url',
                      ]
                    : ['discovery_url', 'authorization_url', 'token_url'])
              row(
                name == 'token_url' && flow == 'device'
                    ? l10n.oauthTokenUrlCodeExchange
                    : fieldLabel(l10n, name),
                input(name),
              ),
            row(l10n.oauthFieldClientId, input('client_id')),
            if (flow == 'auth_code') ...[
              row(
                l10n.oauthClientSecretLabel,
                DropdownButtonFormField<String>(
                  key: ValueKey(intent),
                  initialValue: intent,
                  isExpanded: true,
                  decoration: decoration(context),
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
                      child: Text(l10n.oauthSecretPublicClear),
                    ),
                  ],
                  onChanged: busy || !widget.enabled
                      ? null
                      : (v) {
                          setState(() {
                            intent = v!;
                            changed();
                          });
                          if (v != 'change') save();
                        },
                ),
              ),
              if (intent == 'change')
                row(
                  l10n.oauthNewSecret,
                  input('client_secret', password: true),
                ),
            ],
            row(l10n.oauthScopesLabel, input('scopes')),
            // Refresh policy and endpoint restriction travel with the rest of the
            // recipe setup, so this block is the single advanced section.
            for (final entry in policyFields.entries)
              row(
                policyLabel(l10n, entry.key),
                Switch(
                  key: ValueKey('oauth-policy-${entry.key}'),
                  value: policy[entry.key] ?? false,
                  onChanged: busy || !widget.enabled
                      ? null
                      : (value) {
                          setState(() {
                            policy[entry.key] = value;
                            changed();
                          });
                          Future.microtask(save);
                        },
                ),
              ),
            row(l10n.oauthFieldRefreshSkew, input('refresh_skew_secs')),
            row(
              l10n.oauthFieldDefaultLifetime,
              input('default_token_lifetime_secs'),
            ),
            row(
              l10n.oauthAllowedHostsLabel,
              TextField(
                key: const ValueKey('oauth-allowed-hosts'),
                controller: hosts,
                focusNode: hostsNode,
                enabled: widget.enabled && !busy,
                maxLines: 3,
                minLines: 1,
                onChanged: (_) {
                  changed();
                  revalidateHosts();
                },
                onSubmitted: (_) => save(),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontFamily: 'Consolas'),
                decoration: decoration(
                  context,
                  hint: l10n.oauthAllowedHostsHint,
                ).copyWith(errorText: hostsError),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l10n.oauthAllowedHostsHelp,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (wire case final name? when name.isNotEmpty)
              row(
                l10n.oauthProviderDialect,
                Text(
                  name,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontFamily: 'Consolas'),
                ),
              ),
            if (wire case final name? when name.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l10n.oauthProviderDialectHelp(name),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        if (flow == 'auth_code')
          mapBlock('extra_authorize_params', l10n.oauthExtraAuthorizeParams),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}

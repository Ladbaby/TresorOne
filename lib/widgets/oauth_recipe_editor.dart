import 'package:flutter/material.dart';
import '../models/downstream.dart';
import '../services/downstream_service.dart';
import 'oauth_recipe_dialog.dart';

/// Inline daemon recipe editor. Writes complete validated drafts on blur.
class OAuthRecipeEditor extends StatefulWidget {
  final DownstreamAuth recipe;
  final bool enabled;
  final Future<void> Function(DownstreamAuth, SecretIntent) onSave;
  const OAuthRecipeEditor({
    super.key,
    required this.recipe,
    this.enabled = true,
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
  };
  final fields = <String, TextEditingController>{};
  final nodes = <String, FocusNode>{};
  final maps = <String, List<(TextEditingController, TextEditingController)>>{};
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
    for (final name in ['extra_headers', 'extra_authorize_params']) {
      maps[name] = [
        for (final entry in (baseline[name] as Map? ?? {}).entries)
          (
            TextEditingController(text: entry.key.toString()),
            TextEditingController(text: entry.value.toString()),
          ),
      ];
    }
  }

  @override
  void dispose() {
    for (final node in nodes.values) {
      node.dispose();
    }
    for (final c in [
      ...fields.values,
      secret,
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
    final draft = Map<String, dynamic>.from(baseline)..remove('client_secret');
    draft['flow'] = flow;
    for (final entry in fields.entries) {
      final text = entry.value.text.trim();
      if (text.isEmpty) {
        draft.remove(entry.key);
      } else if (['redirect_port', 'refresh_skew_secs'].contains(entry.key)) {
        final n = int.tryParse(text);
        if (n == null || n < 0) {
          setState(
            () => error = '${labels[entry.key]} must be a nonnegative integer',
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
          setState(() => error = 'Enter a name or remove the empty row.');
          return;
        }
        if (map.containsKey(key)) {
          setState(() => error = 'Duplicate name: $key');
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
    final validation = validateOAuthRecipe(draft);
    if (validation != null) {
      setState(() => error = validation);
      return;
    }
    if (intent == 'change' && (secret.text.isEmpty || secret.text == '***')) {
      setState(() => error = 'Enter a new client secret.');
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
        setState(() => error = 'Recipe not saved: $e');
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
        hint: name == 'scopes' ? 'space-separated, optional' : null,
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
            child: const Text('+ Add'),
          ),
        ],
      ),
      if (maps[name]!.isEmpty)
        Text(
          'None',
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
                    decoration: decoration(context, hint: 'Name'),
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
                    decoration: decoration(context, hint: 'Value'),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove $label entry',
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      row(
        'Flow',
        DropdownButtonFormField<String>(
          initialValue: flow,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
          isExpanded: true,
          decoration: decoration(context),
          items: const [
            DropdownMenuItem(
              value: 'auth_code',
              child: Text('Auth Code + PKCE'),
            ),
            DropdownMenuItem(
              value: 'device',
              child: Text('Device Code (RFC 8628)'),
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
              ? 'Token URL (code exchange)'
              : labels[name]!,
          input(name),
        ),
      row('Client ID', input('client_id')),
      if (flow == 'auth_code') ...[
        row(
          'Client Secret',
          DropdownButtonFormField<String>(
            key: ValueKey(intent),
            initialValue: intent,
            isExpanded: true,
            decoration: decoration(context),
            items: const [
              DropdownMenuItem(
                value: 'preserve',
                child: Text('Preserve stored secret'),
              ),
              DropdownMenuItem(value: 'change', child: Text('Change secret')),
              DropdownMenuItem(
                value: 'clear',
                child: Text('Public client / clear'),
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
          row('New secret', input('client_secret', password: true)),
      ],
      row('Scopes', input('scopes')),
      if (flow == 'auth_code')
        mapBlock('extra_authorize_params', 'Extra Authorize Params'),
      mapBlock('extra_headers', 'Extra Headers'),
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}

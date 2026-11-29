import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/oauth_recipe_editor.dart';
import 'package:tresor_one/services/downstream_service.dart';
import 'package:tresor_one/widgets/extra_headers_editor.dart';
import 'package:tresor_one/widgets/oauth_recipe_dialog.dart';
import 'package:tresor_one/widgets/downstream_oauth_status.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/alias_group_ensure.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/downstream_oauth.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;
import 'package:tresor_one/providers/alias_provider.dart';
import 'package:tresor_one/providers/downstream_provider.dart';
import 'package:tresor_one/providers/quota_provider.dart';
import 'package:tresor_one/models/quota.dart';
import 'package:tresor_one/screens/downstreams/downstream_detail.dart';
import 'package:tresor_one/screens/downstreams/downstream_list.dart';

class _Downstreams extends Downstreams {
  final Downstream downstream;
  _Downstreams(this.downstream);
  void replaceForTest(Downstream next) => state = AsyncData([next]);
  void catalogForTest(AsyncValue<List<Downstream>> next) => state = next;
  final saves = <String>[];
  DownstreamAuth? savedPreserveFrom;
  bool failSave = false;
  Completer<void>? toggleGate;
  int toggleCalls = 0;
  final discoveryGate = Completer<List<String>>();
  final discoveryCalls = <String>[];
  final discoveryGatesById = <String, Completer<List<String>>>{};

  final pathSaves = <Map<String, String>>[];
  int statusCalls = 0;
  int disconnectCalls = 0;
  bool failStatus = false;
  Map<String, dynamic> statusJson = {
    'status': 'failed',
    'has_token': true,
    'needs_login': true,
    'error': 'Provider denied refresh',
  };
  @override
  Future<DownstreamOAuth> oauthStatus(String id) async {
    statusCalls++;
    if (failStatus) throw TimeoutException('status unavailable');
    return DownstreamOAuth.fromJson(statusJson);
  }

  @override
  Future<DownstreamOAuth> startOAuth(String id) async {
    statusJson = {'status': 'pending'};
    return DownstreamOAuth.fromJson({
      'status': 'pending',
      'verification_url': 'https://provider.test/device',
      'user_code': 'TEST-CODE',
    });
  }

  @override
  Future<void> disconnectOAuth(String id) async {
    disconnectCalls++;
    state = AsyncData([downstream.copyWith(auth: DownstreamAuth.apiKey(''))]);
  }

  final headerSaves = <Map<String, Object?>?>[];

  /// Unmasked key the fake daemon hands back for `?reveal=1`.
  String? revealedApiKey;

  @override
  Future<String?> revealApiKey(String id) async => revealedApiKey;

  /// Every partial PUT the pane issued, in order. Mirrors
  /// [Downstreams.patch]'s "write then re-read" contract by applying the
  /// fields to the cached row.
  final patches = <Map<String, dynamic>>[];
  bool failPatch = false;

  @override
  Future<void> patch(String id, Map<String, dynamic> fields) async {
    if (failPatch) throw Exception('patch rejected');
    patches.add(Map<String, dynamic>.of(fields));
    final current = state.valueOrNull?.single ?? downstream;
    state = AsyncData([
      current.copyWith(
        name: fields['name'] as String?,
        baseUrl: fields['base_url'] as String?,
        formatUrls: fields['format_urls'] == null
            ? null
            : Map<String, String>.from(fields['format_urls'] as Map),
      ),
    ]);
  }

  @override
  Future<void> saveHeaders(String id, Map<String, Object?>? headers) async {
    headerSaves.add(headers);
  }

  @override
  Future<void> saveFormatPaths(String id, Map<String, String> paths) async {
    pathSaves.add(Map.of(paths));
    state = AsyncData([state.value!.single.copyWith(formatPaths: paths)]);
  }

  @override
  Future<List<String>> fetchModels(String id) {
    discoveryCalls.add(id);
    return (discoveryGatesById[id] ?? discoveryGate).future;
  }

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    toggleCalls++;
    if (toggleGate != null) await toggleGate!.future;
    if (failSave) throw Exception('toggle rejected');
    state = AsyncData([downstream.copyWith(isEnabled: enabled)]);
  }

  @override
  Future<void> saveApiKey(
    String id,
    String key, {
    DownstreamAuth? preserveFrom,
  }) async {
    if (failSave) throw Exception('save rejected');
    savedPreserveFrom = preserveFrom;
    saves.add(key);
  }

  /// Model IDs this pane added, in order.
  final addedModels = <String>[];
  final ensureCalls = <String>[];

  /// Rows to expose beyond [downstream] so claimant lookups can be exercised.
  List<Downstream> extraProviders = const [];

  @override
  Future<void> addModelId(String id, String modelId) async {
    addedModels.add(modelId);
    state = AsyncData([
      for (final d in [downstream, ...extraProviders])
        if (d.id == id)
          d.copyWith(outputModelIds: [...d.outputModelIds, modelId])
        else
          d,
    ]);
  }

  /// Seam: the pane now offers an alias-group nudge after a successful add.
  /// `covered` keeps every unrelated test prompt-free and network-free.
  @override
  Future<EnsureAliasGroupResult> ensureModelAliasGroup(
    String id,
    String modelId,
  ) async {
    ensureCalls.add('$id/$modelId');
    return const EnsureAliasGroupResult(status: 'covered');
  }

  @override
  AsyncValue<List<Downstream>> build() =>
      AsyncData([downstream, ...extraProviders]);
}

/// Serves a fixed group list so the nudge can be exercised without a daemon.
class _FakeAliases extends Aliases {
  final List<AliasGroup> groups;

  _FakeAliases(this.groups);

  @override
  AsyncValue<List<AliasGroup>> build() => AsyncData(groups);

  @override
  Future<List<AliasGroup>?> refreshSilently() async => groups;
}

class _CapabilityConnection extends connection.ConnectionNotifier {
  final String? version;
  final bool connected;
  _CapabilityConnection(this.version, this.connected);
  @override
  connection.ConnectionState build() => connection.ConnectionState(
    config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: connected,
    daemonVersion: DaemonVersion(version: version),
  );
}

class _Connected extends connection.ConnectionNotifier {
  void replaceForTest(connection.ConnectionState next) => state = next;
  connection.ConnectionState get currentForTest => state;
  @override
  connection.ConnectionState build() => const connection.ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510),
    isConnected: true,
    daemonVersion: DaemonVersion(version: 'v0.11.0'),
  );
}

/// Expands the collapsed ADVANCED OAUTH block so the setup fields
/// (Flow, URLs, Client ID, Scopes) render.
Future<void> expandOAuthAdvanced(WidgetTester tester) async {
  final header = find.text('ADVANCED OAUTH');
  if (header.evaluate().isEmpty) return;
  await tester.ensureVisible(header);
  await tester.tap(header);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adding a shared model offers to create an alias group', (
    tester,
  ) async {
    final ds = Downstream(
      id: 'ds',
      name: 'Mine',
      baseUrl: 'https://provider.test',
      outputModelIds: const ['solo'],
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(ds);
    notifier.extraProviders = [
      Downstream(
        id: 'other',
        name: 'OpenAI',
        baseUrl: 'https://openai.test',
        outputModelIds: const ['shared'],
        createdAt: DateTime(2026),
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          aliasesProvider.overrideWith(() => _FakeAliases(const [])),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add Model'));
    await tester.tap(find.text('Add Model'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(
      TextField,
      'Add model ID (e.g. gpt-4, claude-3-opus)',
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, 'shared');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(notifier.addedModels, ['shared']);
    expect(find.text('Create alias group?'), findsOneWidget);
    expect(
      find.textContaining('"shared" is also provided by "OpenAI"'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(notifier.ensureCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adding a unique model raises no alias prompt', (tester) async {
    final ds = Downstream(
      id: 'ds',
      name: 'Mine',
      baseUrl: 'https://provider.test',
      outputModelIds: const ['solo'],
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(ds);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
          aliasesProvider.overrideWith(() => _FakeAliases(const [])),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add Model'));
    await tester.tap(find.text('Add Model'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(
      TextField,
      'Add model ID (e.g. gpt-4, claude-3-opus)',
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, 'brand-new');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(notifier.addedModels, ['brand-new']);
    expect(find.text('Create alias group?'), findsNothing);
    expect(find.text('Add to alias group?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('API key switches directly to inline OAuth without popup', (
    tester,
  ) async {
    final ds = Downstream(
      id: 'ds',
      name: 'Provider',
      baseUrl: 'https://provider.test',
      auth: DownstreamAuth.apiKey('saved-key'),
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(ds);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OAuth'));
    await tester.pumpAndSettle();
    await expandOAuthAdvanced(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Flow'), findsOneWidget);
    expect(find.text('Additional OAuth settings'), findsNothing);
    expect(
      tester
          .widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>))
          .selected,
      {'oauth'},
    );
    await tester.ensureVisible(find.text('API key'));
    await tester.tap(find.text('API key'));
    await tester.pumpAndSettle();
    expect(find.text('Flow'), findsNothing);
    expect(notifier.downstream.auth!.apiKey, 'saved-key');
    expect(tester.takeException(), isNull);
  });
  testWidgets('inline OAuth saves validated scopes and header rows on blur', (
    tester,
  ) async {
    final writes = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OAuthRecipeEditor(
              recipe: DownstreamAuth.fromJson({
                'type': 'oauth',
                'flow': 'device',
                'device_auth_url': 'https://provider.test/device',
                'device_token_url': 'https://provider.test/token',
                'future_field': 'kept',
              }),
              onSave: (recipe, secret) async {
                expect(secret, isA<ClearSecret>());
                writes.add(recipe.toJson());
              },
            ),
          ),
        ),
      ),
    );
    await expandOAuthAdvanced(tester);
    final scopes = find.byKey(const ValueKey('oauth-scopes'));
    await tester.ensureVisible(scopes);
    await tester.enterText(scopes, 'openid offline_access');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(writes.single['scopes'], 'openid offline_access');
    expect(writes.single['future_field'], 'kept');
    final url = find.byKey(const ValueKey('oauth-device_auth_url'));
    await tester.ensureVisible(url);
    await tester.enterText(url, 'bad-url');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(writes.length, 1);
    expect(find.textContaining('absolute HTTP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
    'example OAuth recipes use final wire values without example secrets',
    () {
      for (final recipe in oauthRecipePresets.values) {
        expect(validateOAuthRecipe(recipe), isNull);
        expect(recipe.containsKey('client_secret'), isFalse);
      }
      expect(
        oauthRecipePresets['ChatGPT / Codex']!['token_url'],
        'https://auth.openai.com/oauth/token',
      );
      expect(oauthRecipePresets['Grok']!['scopes'], contains('offline_access'));
      // Gemini subscription support was dropped upstream; an API key needs no
      // preset, so no api_key recipe replaced it.
      expect(oauthRecipePresets.keys, isNot(contains('Gemini')));
    },
  );

  testWidgets('presets stay draft-only and carry the recipe the daemon needs', (
    tester,
  ) async {
    var saves = 0;
    Map<String, dynamic>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOAuthRecipeDialog(
              context: context,
              recipe: DownstreamAuth.fromJson({
                'type': 'oauth',
                'flow': 'device',
              }),
              onSave: (auth, _) async {
                saves++;
                saved = auth.toJson();
              },
            ),
            child: const Text('Open recipe'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();

    Future<void> applyPreset(String name) async {
      await tester.tap(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Apply editable recipe preset',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    // Applying a preset must not save by itself.
    await applyPreset('Grok');
    expect(saves, 0);
    // Gemini subscription support was dropped: an API key needs no preset.
    expect(oauthRecipePresets.keys, isNot(contains('Gemini')));

    await tester.tap(find.text('Save recipe'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    // The x.ai recipe is unusable without its refresh policy, which this
    // dialog has no widgets for — it must survive anyway.
    expect(saved!['request_nonce'], isTrue);
    expect(saved!['require_refresh_token'], isTrue);
    expect(saved!['default_token_lifetime_secs'], 3600);
    expect(saved!['refresh_on_unknown_expiry'], isTrue);
    expect(saved!['refresh_skew_secs'], 120);
    expect(saved!['allowed_endpoint_hosts'], ['x.ai', '*.x.ai']);
    expect(saved!['persist_discovered_endpoints'], isTrue);
  });

  testWidgets('preset hints name the base URL the daemon expects', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOAuthRecipeDialog(
              context: context,
              recipe: DownstreamAuth.fromJson({'type': 'oauth'}),
              onSave: (_, _) async {},
            ),
            child: const Text('Open recipe'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();
    Future<void> pick(String name) async {
      await tester.tap(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Apply editable recipe preset',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    await pick('Grok');
    // The retired cli-chat-proxy host must not be suggested anywhere.
    expect(find.textContaining('cli-chat-proxy'), findsNothing);
    expect(find.textContaining('https://api.x.ai/v1'), findsOneWidget);

    await pick('ChatGPT / Codex');
    expect(
      find.textContaining('chatgpt.com/backend-api/codex'),
      findsOneWidget,
    );
    expect(find.textContaining('openai_responses'), findsOneWidget);
  });

  testWidgets('the Codex preset saves its declared headers', (tester) async {
    var saved = <String, dynamic>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOAuthRecipeDialog(
              context: context,
              recipe: DownstreamAuth.fromJson({'type': 'oauth'}),
              onSave: (auth, _) async => saved = auth.toJson(),
            ),
            child: const Text('Open recipe'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(
        DropdownButtonFormField<String>,
        'Apply editable recipe preset',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ChatGPT / Codex').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save recipe'));
    await tester.pumpAndSettle();
    // The headers survive the dialog's own encoding, not just the preset map.
    final headers = saved['extra_headers'] as Map<String, dynamic>;
    expect(headers['originator'], 'pi');
    expect(headers['User-Agent'], {
      'template': 'pi ({os} {os_release}; {arch})',
    });
    expect(headers['chatgpt-account-id'], {
      'from_claim': 'https://api.openai.com/auth.chatgpt_account_id',
    });
  });

  testWidgets('switching presets drops the previous provider policy block', (
    tester,
  ) async {
    // A stored Grok recipe carries allowed_endpoint_hosts: [x.ai]. Applying the
    // Codex preset must not leave that behind: the daemon enforces the list
    // against every endpoint URL, so auth.openai.com would be rejected at
    // login after the recipe looked fine.
    var saved = <String, dynamic>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOAuthRecipeDialog(
              context: context,
              recipe: DownstreamAuth.fromJson({
                'type': 'oauth',
                'flow': 'auth_code',
                'discovery_url':
                    'https://auth.x.ai/.well-known/'
                    'openid-configuration',
                'client_id': 'old',
                'request_nonce': true,
                'require_refresh_token': true,
                'refresh_on_unknown_expiry': true,
                'persist_discovered_endpoints': true,
                'allowed_endpoint_hosts': ['x.ai', '*.x.ai'],
                'wire': 'chatgpt',
              }),
              onSave: (auth, _) async => saved = auth.toJson(),
            ),
            child: const Text('Open recipe'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(
        DropdownButtonFormField<String>,
        'Apply editable recipe preset',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ChatGPT / Codex').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save recipe'));
    await tester.pumpAndSettle();

    // Nothing from the previous provider's policy survives.
    for (final key in [
      'request_nonce',
      'require_refresh_token',
      'refresh_on_unknown_expiry',
      'persist_discovered_endpoints',
      'allowed_endpoint_hosts',
    ]) {
      expect(saved.containsKey(key), isFalse, reason: '$key leaked');
    }
    // And the Codex recipe itself arrived intact.
    expect(saved['flow'], 'device');
    expect(saved['extra_headers'], isNotNull);
    // A provider's dialect is not preset-owned: it must survive verbatim.
    expect(saved['wire'], 'chatgpt');
  });

  testWidgets('the Codex preset declares the identity headers', (tester) async {
    // The daemon no longer injects them; without chatgpt-account-id the backend
    // rejects an otherwise valid token.
    final headers =
        oauthRecipePresets['ChatGPT / Codex']!['extra_headers']
            as Map<String, dynamic>;
    expect(headers['originator'], 'pi');
    expect(headers['chatgpt-account-id'], {
      'from_claim': 'https://api.openai.com/auth.chatgpt_account_id',
    });
    expect(headers['User-Agent'], {
      'template': 'pi ({os} {os_release}; {arch})',
    });
    // It must survive the editor's own validator.
    expect(validateExtraHeaders(headers), isNull);
    // Codex stays on the device flow.
    expect(oauthRecipePresets['ChatGPT / Codex']!['flow'], 'device');
  });

  test('OAuth flow validation rejects unsafe or incomplete recipes', () {
    final device = <String, dynamic>{
      'flow': 'device',
      'device_auth_url': 'https://provider.test/device',
      'device_token_url': 'https://provider.test/poll',
      'token_url': 'https://provider.test/token',
    };
    expect(validateOAuthRecipe(device), isNull);
    expect(
      validateOAuthRecipe({
        'flow': 'auth_code',
        'discovery_url':
            'https://provider.test/.well-known/openid-configuration',
      }),
      isNull,
    );
    for (final patch in [
      {'device_auth_url': ''},
      {'token_url': 'ftp://provider.test/token'},
      {'redirect_port': 65536},
      {'redirect_path': '//host/path'},
      {
        'extra_headers': {'X-Test': 'bad\r\nheader'},
      },
      {
        'extra_authorize_params': {'prompt': 2},
      },
    ]) {
      expect(validateOAuthRecipe({...device, ...patch}), isNotNull);
    }
    expect(
      validateOAuthRecipe({
        'flow': 'auth_code',
        'authorization_url': 'https://test/auth',
      }),
      isNotNull,
    );
  });

  testWidgets('invalid OAuth draft never saves and keeps token URL visible', (
    tester,
  ) async {
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOAuthRecipeDialog(
              context: context,
              recipe: DownstreamAuth.fromJson({
                'type': 'oauth',
                'flow': 'device',
              }),
              onSave: (_, _) async {
                saves++;
              },
            ),
            child: const Text('Open recipe'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open recipe'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'token_url'), findsOneWidget);
    await tester.tap(find.text('Save recipe'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    final error = find.textContaining('Device flow requires');
    await tester.ensureVisible(error);
    expect(error, findsOneWidget);
    expect(find.text('Save recipe'), findsOneWidget);
  });

  testWidgets(
    'device login shows code and stops polling on completion and disposal',
    (tester) async {
      final ds = Downstream(
        id: 'oauth',
        name: 'Provider',
        baseUrl: 'https://test',
        auth: DownstreamAuth.fromJson({'type': 'oauth'}),
        createdAt: DateTime(2026),
      );
      final notifier = _Downstreams(ds);
      final launchedUrls = <Uri>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            oauthBrowserLauncherProvider.overrideWithValue((uri) async {
              launchedUrls.add(uri);
              return true;
            }),
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(
              () => _Connected(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'oauth')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Connect'));
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(find.text('Device code: TEST-CODE'), findsOneWidget);
      expect(find.text('Copy device code'), findsOneWidget);
      expect(find.text('https://provider.test/device'), findsOneWidget);
      final before = notifier.statusCalls;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(notifier.statusCalls, before + 1);
      notifier.statusJson = {'status': 'connected', 'has_token': true};
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      final completed = notifier.statusCalls;
      await tester.pump(const Duration(seconds: 6));
      expect(notifier.statusCalls, completed);
      expect(find.text('Device code: TEST-CODE'), findsNothing);
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      final disposed = notifier.statusCalls;
      await tester.pump(const Duration(seconds: 6));
      expect(notifier.statusCalls, disposed);
    },
  );

  testWidgets(
    'OAuth reconnect follows server state, not expiry or status timeout',
    (tester) async {
      final ds = Downstream(
        id: 'oauth',
        name: 'Provider',
        baseUrl: 'https://test',
        auth: DownstreamAuth.fromJson({'type': 'oauth'}),
        createdAt: DateTime(2026),
      );
      final notifier = _Downstreams(ds)
        ..statusJson = {
          'status': 'connected',
          'connected': true,
          'has_token': true,
          'needs_login': false,
          'expires_at': '2000-01-01T00:00:00Z',
        };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(
              () => _Connected(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'oauth')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Provider login required'), findsNothing);
      notifier.failStatus = true;
      await tester.ensureVisible(find.byTooltip('Refresh OAuth status'));
      await tester.tap(find.byTooltip('Refresh OAuth status'));
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Disconnect'), findsOneWidget);
      expect(
        find.textContaining('Showing last confirmed provider state'),
        findsOneWidget,
      );
      expect(notifier.disconnectCalls, 0);
      notifier.failStatus = false;
      notifier.statusJson['needs_login'] = true;
      await tester.tap(find.byTooltip('Refresh OAuth status'));
      await tester.pumpAndSettle();
      expect(find.text('Provider login required'), findsOneWidget);
      expect(notifier.disconnectCalls, 0);
    },
  );

  testWidgets('persisted failed OAuth token remains disconnectable', (
    tester,
  ) async {
    final ds = Downstream(
      id: 'oauth',
      name: 'Provider',
      baseUrl: 'https://test',
      auth: DownstreamAuth.fromJson({'type': 'oauth'}),
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(ds);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(
            () => _Connected(),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'oauth')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(notifier.statusCalls, 1);
    expect(find.text('Provider OAuth status: failed'), findsOneWidget);
    expect(find.text('Provider login required'), findsOneWidget);
    await tester.ensureVisible(find.text('Disconnect'));
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    expect(notifier.disconnectCalls, 0);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Disconnect'),
      ),
    );
    await tester.pumpAndSettle();
    expect(notifier.disconnectCalls, 1);
    expect(find.text('Flow'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OAuth detail shows inline fields without additional settings', (
    tester,
  ) async {
    final ds = Downstream(
      id: 'oauth',
      name: 'OAuth Provider',
      baseUrl: 'https://provider.test',
      auth: DownstreamAuth.fromJson({'type': 'oauth', 'flow': 'auth_code'}),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => _Downstreams(ds)),
          connection.connectionNotifierProvider.overrideWith(
            () => _Connected(),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'oauth')),
        ),
      ),
    );
    await expandOAuthAdvanced(tester);
    expect(find.text('Additional OAuth settings'), findsNothing);
    expect(find.text('Flow'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'request path editor saves intentionally and preserves unknown keys',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ds = Downstream(
        id: 'ds',
        name: 'Provider',
        baseUrl: 'https://test',
        apiFormats: const ['anthropic', 'openai_responses'],
        formatPaths: {'future': '/custom'},
        createdAt: DateTime(2026),
      );
      final notifier = _Downstreams(ds);
      final launchedUrls = <Uri>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            oauthBrowserLauncherProvider.overrideWithValue((uri) async {
              launchedUrls.add(uri);
              return true;
            }),
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(
              () => _Connected(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.ensureVisible(find.text('ADVANCED REQUEST'));
      await tester.tap(find.text('ADVANCED REQUEST'));
      await tester.pumpAndSettle();
      expect(find.text('Edit request paths'), findsNothing);
      expect(notifier.pathSaves, isEmpty);
      final path = find.byKey(const ValueKey('path-ds-openai_responses'));
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: path, matching: find.byType(TextField)),
            )
            .decoration!
            .hintText,
        '/v1/responses',
      );
      for (final invalid in [
        'https://evil.test/path',
        '//evil.test/path',
        'responses',
        '/bad%escape',
      ]) {
        await tester.ensureVisible(path);
        await tester.enterText(path, invalid);
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
        expect(notifier.pathSaves, isEmpty);
      }
      await tester.enterText(path, '/responses');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(notifier.pathSaves, [
        {'future': '/custom', 'openai_responses': '/responses'},
      ]);
      final future = find.byKey(const ValueKey('path-ds-future'));
      await tester.ensureVisible(future);
      await tester.enterText(future, '');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(notifier.pathSaves.last, {'openai_responses': '/responses'});
      expect(tester.takeException(), isNull);
    },
  );

  for (final newerFirst in [false, true]) {
    for (final fails in [false, true]) {
      testWidgets(
        'session replacement preserves newer discovery fails=$fails newerFirst=$newerFirst',
        (tester) async {
          final ds = Downstream(
            id: 'ds',
            name: 'Provider',
            baseUrl: 'https://test',
            createdAt: DateTime(2026),
          );
          final notifier = _Downstreams(ds);
          final session = _Connected();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                downstreamsProvider.overrideWith(() => notifier),
                connection.connectionNotifierProvider.overrideWith(
                  () => session,
                ),
              ],
              child: const MaterialApp(
                home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Fetch Models'));
          await tester.tap(find.text('Fetch Models'));
          await tester.pump();
          session.replaceForTest(
            session.currentForTest.copyWith(
              config: ConnectionConfig(host: 'replacement', port: 11510),
            ),
          );
          notifier.replaceForTest(ds.copyWith(name: 'Replacement provider'));
          final currentGate = Completer<List<String>>();
          notifier.discoveryGatesById['ds'] = currentGate;
          await tester.pump();
          await tester.ensureVisible(find.text('Fetch Models'));
          await tester.tap(find.text('Fetch Models'));
          await tester.pump();
          expect(notifier.discoveryCalls, ['ds', 'ds']);
          expect(find.text('Fetching…'), findsOneWidget);
          if (newerFirst) {
            currentGate.complete(['current-session-model']);
            await tester.pumpAndSettle();
            expect(find.byType(Dialog), findsOneWidget);
            expect(find.text('current-session-model'), findsOneWidget);
          }
          if (fails) {
            notifier.discoveryGate.completeError(
              Exception('old-session error'),
            );
          } else {
            notifier.discoveryGate.complete(['old-session-model']);
          }
          await tester.pump();
          expect(find.byType(SnackBar), findsNothing);
          expect(find.text('old-session-model'), findsNothing);
          if (newerFirst) {
            expect(find.byType(Dialog), findsOneWidget);
            expect(find.text('current-session-model'), findsOneWidget);
            expect(find.text('Fetching…'), findsNothing);
          } else {
            expect(find.byType(Dialog), findsNothing);
            expect(find.text('Fetching…'), findsOneWidget);
            currentGate.complete(['current-session-model']);
          }
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.text('current-session-model'), findsOneWidget);
          expect(find.text('old-session-model'), findsNothing);
          expect(find.byType(SnackBar), findsNothing);
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
          expect(find.text('Fetch Models'), findsOneWidget);
          expect(find.text('Fetching…'), findsNothing);
          expect(notifier.discoveryCalls, ['ds', 'ds']);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('disconnected discovery disables UI and retained callback', (
    tester,
  ) async {
    final ds = Downstream(
      id: 'ds',
      name: 'Provider',
      baseUrl: 'https://test',
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(ds);
    final session = _Connected();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(() => session),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Fetch Models'));
    final button = find.widgetWithText(OutlinedButton, 'Fetch Models');
    final retained = tester.widget<OutlinedButton>(button).onPressed!;
    final original = session.currentForTest;
    session.replaceForTest(original.copyWith(isConnected: false));
    await tester.pump();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    retained();
    await tester.pump();
    expect(notifier.discoveryCalls, isEmpty);
    expect(find.text('Fetching…'), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    session.replaceForTest(original);
    await tester.pump();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  for (final change in ['disconnect', 'token', 'config', 'round-trip']) {
    for (final fails in [false, true]) {
      testWidgets('discovery ignores session change $change fails=$fails', (
        tester,
      ) async {
        final ds = Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        );
        final notifier = _Downstreams(ds);
        final session = _Connected();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(() => session),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Fetch Models'));
        await tester.tap(find.text('Fetch Models'));
        await tester.pump();
        final original = session.currentForTest;
        session.replaceForTest(switch (change) {
          'token' => original.copyWith(token: 'replacement'),
          'config' => original.copyWith(
            config: ConnectionConfig(host: 'replacement', port: 11510),
          ),
          _ => original.copyWith(isConnected: false),
        });
        await tester.pump();
        if (change == 'round-trip') {
          session.replaceForTest(original);
          await tester.pump();
        }
        notifier.replaceForTest(ds.copyWith(name: 'Replacement provider'));
        await tester.pump();
        expect(find.text('Fetching…'), findsNothing);
        if (fails) {
          notifier.discoveryGate.completeError(Exception('old-session error'));
        } else {
          notifier.discoveryGate.complete(['old-session-model']);
        }
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text('Fetch Models'), findsOneWidget);
        expect(notifier.discoveryCalls, ['ds']);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final unavailable in ['removed', 'loading', 'error', 'available']) {
    testWidgets(
      'discovery failure feedback requires current resource: $unavailable',
      (tester) async {
        final ds = Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        );
        final notifier = _Downstreams(ds);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Fetch Models'));
        await tester.tap(find.text('Fetch Models'));
        await tester.pump();
        final previous = AsyncData<List<Downstream>>([ds]);
        notifier.catalogForTest(switch (unavailable) {
          'removed' => const AsyncData<List<Downstream>>([]),
          'loading' => const AsyncLoading<List<Downstream>>().copyWithPrevious(
            previous,
          ),
          'error' => AsyncError<List<Downstream>>(
            Exception('catalog unavailable'),
            StackTrace.current,
          ).copyWithPrevious(previous),
          _ => previous,
        });
        await tester.pump();
        notifier.discoveryGate.completeError(Exception('discovery rejected'));
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(
          find.textContaining('Fetch failed: Exception: discovery rejected'),
          unavailable == 'available' ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(SnackBar),
          unavailable == 'available' ? findsOneWidget : findsNothing,
        );
        notifier.replaceForTest(ds);
        await tester.pumpAndSettle();
        expect(find.text('Fetch Models'), findsOneWidget);
        expect(find.text('Fetching…'), findsNothing);
        expect(notifier.discoveryCalls, ['ds']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final unavailable in ['removed', 'loading', 'error']) {
    testWidgets(
      'discovery does not use stale resource when catalog is $unavailable',
      (tester) async {
        final ds = Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        );
        final notifier = _Downstreams(ds);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Fetch Models'));
        await tester.tap(find.text('Fetch Models'));
        await tester.pump();
        final previous = AsyncData<List<Downstream>>([ds]);
        notifier.catalogForTest(switch (unavailable) {
          'removed' => const AsyncData<List<Downstream>>([]),
          'loading' => const AsyncLoading<List<Downstream>>().copyWithPrevious(
            previous,
          ),
          _ => AsyncError<List<Downstream>>(
            Exception('catalog unavailable'),
            StackTrace.current,
          ).copyWithPrevious(previous),
        });
        await tester.pump();
        notifier.discoveryGate.complete(['obsolete-model']);
        await tester.pump();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        notifier.replaceForTest(ds);
        await tester.pumpAndSettle();
        expect(find.text('Fetch Models'), findsOneWidget);
        expect(find.text('Fetching…'), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(notifier.discoveryCalls, ['ds']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final newerFirst in [false, true]) {
    for (final fails in [false, true]) {
      testWidgets(
        'obsolete discovery cannot settle a newer fetch fails=$fails newerFirst=$newerFirst',
        (tester) async {
          final ds = Downstream(
            id: 'ds',
            name: 'Provider',
            baseUrl: 'https://test',
            createdAt: DateTime(2026),
          );
          final notifier = _Downstreams(ds);
          final next = Completer<List<String>>();
          notifier.discoveryGatesById['other'] = next;
          final selection = ValueNotifier<String>('ds');
          addTearDown(selection.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                downstreamsProvider.overrideWith(() => notifier),
                connection.connectionNotifierProvider.overrideWith(
                  _Connected.new,
                ),
              ],
              child: MaterialApp(
                home: Scaffold(
                  body: ValueListenableBuilder<String>(
                    valueListenable: selection,
                    builder: (_, id, _) => DownstreamDetail(downstreamId: id),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Fetch Models'));
          await tester.tap(find.text('Fetch Models'));
          await tester.pump();
          notifier.replaceForTest(ds.copyWith(id: 'other', name: 'Other'));
          selection.value = 'other';
          await tester.pump();
          await tester.ensureVisible(find.text('Fetch Models'));
          await tester.tap(find.text('Fetch Models'));
          await tester.pump();
          expect(notifier.discoveryCalls, ['ds', 'other']);
          if (newerFirst) {
            next.complete(['current-model']);
            await tester.pumpAndSettle();
            expect(find.byType(Dialog), findsOneWidget);
            expect(find.text('current-model'), findsOneWidget);
          }
          if (fails) {
            notifier.discoveryGate.completeError(
              Exception('obsolete discovery'),
            );
          } else {
            notifier.discoveryGate.complete(['obsolete-model']);
          }
          await tester.pump();
          expect(find.byType(SnackBar), findsNothing);
          if (!newerFirst) {
            expect(find.text('Fetching…'), findsOneWidget);
            expect(find.byType(Dialog), findsNothing);
            next.complete(['current-model']);
          }
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.text('current-model'), findsOneWidget);
          expect(find.text('obsolete-model'), findsNothing);
          expect(find.text('Fetching…'), findsNothing);
          expect(notifier.discoveryCalls, ['ds', 'other']);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final fails in [false, true]) {
    testWidgets(
      'selection round trip ignores obsolete discovery fails=$fails',
      (tester) async {
        final ds = Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        );
        final notifier = _Downstreams(ds);
        final selection = ValueNotifier<String>('ds');
        addTearDown(selection.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ValueListenableBuilder<String>(
                  valueListenable: selection,
                  builder: (_, id, _) => DownstreamDetail(downstreamId: id),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final originalState = tester.state(find.byType(DownstreamDetail));
        await tester.ensureVisible(find.text('Fetch Models'));
        await tester.tap(find.text('Fetch Models'));
        await tester.pump();
        expect(notifier.discoveryCalls, ['ds']);
        notifier.replaceForTest(ds.copyWith(id: 'other', name: 'Other'));
        selection.value = 'other';
        await tester.pump();
        expect(
          tester.state(find.byType(DownstreamDetail)),
          same(originalState),
        );
        expect(find.text('Fetching…'), findsNothing);
        notifier.replaceForTest(ds);
        selection.value = 'ds';
        await tester.pump();
        if (fails) {
          notifier.discoveryGate.completeError(Exception('obsolete discovery'));
        } else {
          notifier.discoveryGate.complete(['obsolete-model']);
        }
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text('Fetching…'), findsNothing);
        expect(notifier.discoveryCalls, ['ds']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final fails in [false, true]) {
    testWidgets('disposed detail ignores late discovery fails=$fails', (
      tester,
    ) async {
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://test',
          createdAt: DateTime(2026),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: DownstreamDetail(downstreamId: 'ds'),
                      ),
                    ),
                  ),
                  child: const Text('Open detail'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open detail'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Fetch Models'));
      await tester.tap(find.text('Fetch Models'));
      await tester.pump();
      expect(notifier.discoveryCalls, ['ds']);
      expect(find.text('Fetching…'), findsOneWidget);
      Navigator.of(tester.element(find.byType(DownstreamDetail))).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DownstreamDetail), findsNothing);
      if (fails) {
        notifier.discoveryGate.completeError(
          Exception('late discovery rejection'),
        );
      } else {
        notifier.discoveryGate.complete(['late-model']);
      }
      await tester.pumpAndSettle();
      expect(find.text('Open detail'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(notifier.discoveryCalls, ['ds']);
      expect(notifier.saves, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('request-path section follows empty added and cleared catalogs', (
    tester,
  ) async {
    final downstream = Downstream(
      id: 'ds',
      name: 'Provider',
      baseUrl: 'https://test',
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(downstream);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const help =
        "Per-format URL + Path will determine the request's destination. Leave blank to use each API format's default path.";
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsNothing);
    await tester.ensureVisible(find.text('ADVANCED REQUEST'));
    await tester.tap(find.text('ADVANCED REQUEST'));
    await tester.pumpAndSettle();
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsOneWidget);
    expect(find.byTooltip(help), findsOneWidget);
    notifier.replaceForTest(
      downstream.copyWith(formatPaths: {'future': '/custom'}),
    );
    await tester.pumpAndSettle();
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsOneWidget);
    expect(find.text('/custom'), findsOneWidget);
    expect(find.byTooltip(help), findsOneWidget);
    notifier.replaceForTest(downstream.copyWith(formatPaths: {}));
    await tester.pumpAndSettle();
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsOneWidget);
    expect(find.text('/custom'), findsNothing);
    expect(find.byTooltip(help), findsOneWidget);
    expect(notifier.saves, isEmpty);
    expect(notifier.toggleCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('detail displays saved request paths including unknown formats', (
    tester,
  ) async {
    final downstream = Downstream(
      id: 'ds',
      name: 'Provider',
      baseUrl: 'https://test',
      apiFormats: const ['openai_responses'],
      formatPaths: const {
        'openai_responses': '/responses',
        'future': '/custom',
      },
      createdAt: DateTime(2026),
    );
    final notifier = _Downstreams(downstream);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => notifier),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsNothing);
    await tester.ensureVisible(find.text('ADVANCED REQUEST'));
    await tester.tap(find.text('ADVANCED REQUEST'));
    await tester.pumpAndSettle();
    expect(find.text('PER-FORMAT REQUEST PATHS'), findsOneWidget);
    expect(find.text('/responses'), findsOneWidget);
    expect(find.text('/custom'), findsOneWidget);
    expect(
      find.byTooltip(
        "Per-format URL + Path will determine the request's destination. Leave blank to use each API format's default path.",
      ),
      findsOneWidget,
    );
    expect(notifier.saves, isEmpty);
    expect(notifier.toggleCalls, 0);
    expect(tester.takeException(), isNull);
  });

  for (final fails in [false, true]) {
    testWidgets(
      'pending availability write blocks repeats and restores control: $fails',
      (tester) async {
        final notifier = _Downstreams(
          Downstream(
            id: 'ds',
            name: 'Unknown provider',
            baseUrl: 'https://example.test',
            createdAt: DateTime(2026),
          ),
        );
        notifier.toggleGate = Completer<void>();
        notifier.failSave = fails;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final callback = tester.widget<Switch>(find.byType(Switch)).onChanged!;
        callback(false);
        await tester.pump();
        final pending = tester.widget<Switch>(find.byType(Switch));
        expect(pending.onChanged, isNull);
        expect(pending.value, isTrue);
        callback(
          false,
        ); // A retained callback must also hit the re-entry guard.
        expect(notifier.toggleCalls, 1);
        notifier.toggleGate!.complete();
        await tester.pumpAndSettle();
        final completed = tester.widget<Switch>(find.byType(Switch));
        expect(completed.onChanged, isNotNull);
        expect(completed.value, fails);
        expect(notifier.toggleCalls, 1);
        if (fails) {
          expect(find.textContaining('Toggle failed:'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final scenario in ['v0.12.0', 'future', 'missing', 'disconnected']) {
    testWidgets('availability switch supports $scenario', (tester) async {
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Unknown provider',
          baseUrl: 'https://example.test',
          isEnabled: false,
          createdAt: DateTime(2026),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(
              () => _CapabilityConnection(
                scenario == 'v0.12.0'
                    ? 'v0.12.0'
                    : scenario == 'future'
                    ? 'v99.0.0'
                    : scenario == 'disconnected'
                    ? null
                    : null,
                scenario != 'disconnected',
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tile = tester.widget<Switch>(find.byType(Switch));
      expect(tile.value, isFalse);
      expect(tile.onChanged, scenario == 'disconnected' ? isNull : isNotNull);
      if (scenario != 'disconnected') {
        final keyField = tester.widget<TextField>(
          find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        );
        expect(keyField.readOnly, isFalse);
        expect(find.textContaining('Key editing unavailable'), findsNothing);
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final fails in [false, true]) {
    testWidgets('availability switch reflects confirmed state failure=$fails', (
      tester,
    ) async {
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Unknown provider',
          baseUrl: 'https://example.test',
          createdAt: DateTime(2026),
        ),
      );
      notifier.failSave = fails;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, fails);
      expect(
        find.textContaining(
          'This provider is disabled and unavailable for gateway routing.',
        ),
        fails ? findsNothing : findsOneWidget,
      );
      if (!fails) {
        final tile = tester.widget<Switch>(find.byType(Switch));
        expect(tile.onChanged, isNotNull);
        tile.onChanged!(true);
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'This provider is disabled and unavailable for gateway routing.',
          ),
          findsNothing,
        );
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      }
      if (fails) expect(find.textContaining('Toggle failed:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('device OAuth recipe uses readable compact detail presentation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ds = Downstream(
      id: 'oauth-device',
      name: 'Device Provider',
      baseUrl: 'https://provider.test',
      auth: DownstreamAuth.fromJson({
        'type': 'oauth',
        'flow': 'device',
        'device_auth_url': 'https://provider.test/device',
        'device_token_url': 'https://provider.test/device/token',
        'verification_url': 'https://provider.test/verify',
        'token_url': 'https://provider.test/token',
        'client_id': 'device-client',
        'scopes': ['openid', 'profile'],
      }),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => _Downstreams(ds)),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'oauth-device')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expandOAuthAdvanced(tester);

    for (final label in [
      'Device Auth URL',
      'Device Token URL',
      'Verify URL',
      'Token URL (code exchange)',
      'Client ID',
      'Scopes',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Edit OAuth recipe'), findsNothing);
    expect(find.textContaining('OAuth recipe'), findsNothing);

    final authSegment = find.descendant(
      of: find.byType(SegmentedButton<String>),
      matching: find.text('OAuth'),
    );
    final segment = tester.widget<SegmentedButton<String>>(
      find.byType(SegmentedButton<String>),
    );
    expect(segment.selected, contains('oauth'));
    expect(segment.style!.shape!.resolve({}), isA<RoundedRectangleBorder>());
    final shape = segment.style!.shape!.resolve({}) as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(8));
    expect(authSegment, findsOneWidget);

    for (final label in ['Fetch Models', 'Add Model']) {
      final button = find.widgetWithText(OutlinedButton, label);
      expect(button, findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(button)
            .style!
            .minimumSize!
            .resolve({})!
            .height,
        32,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone detail model actions wrap without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ds = Downstream(
      id: 'ds',
      apiFormats: const ['openai', 'anthropic'],
      formatPaths: const {'openai': '/custom'},
      name: 'Unknown provider',
      baseUrl: 'https://example.test',
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downstreamsProvider.overrideWith(() => _Downstreams(ds)),
          connection.connectionNotifierProvider.overrideWith(_Connected.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('AUTHENTICATION'), findsOneWidget);
    expect(find.byType(SegmentedButton<String>), findsOneWidget);
    expect(
      tester.getCenter(find.byType(Switch)).dx,
      lessThan(tester.getCenter(find.byTooltip('Delete')).dx),
    );
    await tester.ensureVisible(find.text('ADVANCED REQUEST'));
    await tester.tap(find.text('ADVANCED REQUEST'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Add Model'));
    await tester.tap(find.text('Add Model'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final enabled in [false, true]) {
    testWidgets(
      'provider list reports enabled state and remains selectable: $enabled',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final ds = Downstream(
          id: 'ds',
          name: 'Unknown provider',
          baseUrl: 'https://example.test',
          isEnabled: enabled,
          createdAt: DateTime(2026),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => _Downstreams(ds)),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(home: DownstreamScreen()),
          ),
        );
        await tester.pump();
        expect(find.text(enabled ? 'ON' : 'OFF'), findsOneWidget);
        expect(find.text(enabled ? 'OFF' : 'ON'), findsNothing);
        expect(
          find.byTooltip(
            enabled
                ? 'Provider enabled'
                : 'Provider disabled — select to manage',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is Text && w.data == 'Unknown provider',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DownstreamDetail), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final confirm in [false, true]) {
    for (final fails in [false, true]) {
      testWidgets('clear key requires confirmation $confirm failure $fails', (
        tester,
      ) async {
        final notifier = _Downstreams(
          Downstream(
            id: 'ds',
            name: 'Unknown provider',
            baseUrl: 'https://example.test',
            auth: DownstreamAuth.apiKey('***'),
            createdAt: DateTime(2026),
          ),
        );
        notifier.failSave = fails;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              downstreamsProvider.overrideWith(() => notifier),
              connection.connectionNotifierProvider.overrideWith(
                _Connected.new,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is IconButton && w.tooltip == 'Clear saved key',
          ),
        );
        await tester.pumpAndSettle();
        expect(notifier.saves, isEmpty);
        await tester.tap(find.text(confirm ? 'Clear key' : 'Cancel'));
        await tester.pumpAndSettle();
        expect(notifier.saves, confirm && !fails ? [''] : isEmpty);
        if (confirm && !fails)
          expect(find.text('API key cleared'), findsOneWidget);
        if (confirm && fails)
          expect(find.textContaining('Clear failed:'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final oauth in [false, true]) {
    testWidgets('detail separates OAuth from static keys: $oauth', (
      tester,
    ) async {
      final ds = Downstream(
        id: 'ds',
        name: 'Unknown provider',
        baseUrl: 'https://example.test',
        auth: oauth
            ? DownstreamAuth.fromJson({
                'type': 'oauth',
                'client_secret': 'do-not-render',
              })
            : DownstreamAuth.apiKey('***'),
        createdAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [downstreamsProvider.overrideWith(() => _Downstreams(ds))],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pump();
      if (oauth) await expandOAuthAdvanced(tester);
      expect(find.text('Flow'), oauth ? findsOneWidget : findsNothing);
      expect(find.text('API KEY'), oauth ? findsNothing : findsOneWidget);
      expect(find.text('do-not-render'), findsNothing);
      if (oauth)
        expect(
          find.byWidgetPredicate(
            (w) => w is IconButton && w.tooltip == 'Clear saved key',
          ),
          findsNothing,
        );
      if (!oauth) {
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Clear saved key',
                ),
              )
              .onPressed,
          isNull,
        );
        expect(find.text('Connect to edit this key.'), findsOneWidget);
        final keyField = tester.widget<TextField>(
          find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        );
        expect(keyField.readOnly, isTrue);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('saving a recipe re-sends the live stored headers, not a snapshot', (
    tester,
  ) async {
    // The recipe PUT replaces the whole auth block. If the editor echoed the
    // headers it captured at initState, a header edit made in ADVANCED REQUEST
    // would be reverted by the next recipe save.
    final writes = <Map<String, dynamic>>[];
    final stored = ValueNotifier<Map<String, Object?>?>({'X-Start': 'first'});
    addTearDown(stored.dispose);

    Widget host(Map<String, Object?>? headers) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OAuthRecipeEditor(
            recipe: DownstreamAuth.fromJson({
              'type': 'oauth',
              'flow': 'device',
              'device_auth_url': 'https://provider.test/device',
              'device_token_url': 'https://provider.test/token',
            }),
            storedHeaders: headers,
            onSave: (recipe, secret) async => writes.add(recipe.toJson()),
          ),
        ),
      ),
    );

    await tester.pumpWidget(host(stored.value));
    await tester.pumpAndSettle();
    await expandOAuthAdvanced(tester);

    // The user edits headers in the other block; this pane rebuilds with the new
    // stored value.
    stored.value = {'X-Start': 'first', 'X-Added': 'later'};
    await tester.pumpWidget(host(stored.value));
    await tester.pumpAndSettle();

    final scopes = find.byKey(const ValueKey('oauth-scopes'));
    await tester.ensureVisible(scopes);
    await tester.enterText(scopes, 'openid');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(writes, isNotEmpty);
    expect(writes.last['extra_headers'], {
      'X-Start': 'first',
      'X-Added': 'later',
    });
  });

  /// The Custom Headers editor is the only one now — it sits last in ADVANCED
  /// REQUEST on BOTH auth paths, and it is the sole owner of `extra_headers`.
  group('custom headers', () {
    Future<_Downstreams> pumpDetail(
      WidgetTester tester,
      DownstreamAuth auth,
    ) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://example.test',
          auth: auth,
          createdAt: DateTime(2026),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return notifier;
    }

    Future<void> openAdvancedRequest(WidgetTester tester) async {
      final header = find.text('ADVANCED REQUEST');
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'an OAuth row also offers the editor, inside ADVANCED REQUEST',
      (tester) async {
        await pumpDetail(
          tester,
          DownstreamAuth.fromJson({
            'type': 'oauth',
            'flow': 'device',
            'device_auth_url': 'https://provider.test/device',
            'device_token_url': 'https://provider.test/token',
          }),
        );
        // Hidden while the block is collapsed, like the other two sections.
        expect(find.text('CUSTOM HEADERS'), findsNothing);
        await openAdvancedRequest(tester);
        expect(find.text('CUSTOM HEADERS'), findsOneWidget);
        expect(find.text('Add custom headers'), findsOneWidget);
        // It is the last section, after the per-format request paths.
        expect(
          tester.getTopLeft(find.text('CUSTOM HEADERS')).dy,
          greaterThan(
            tester.getTopLeft(find.text('PER-FORMAT REQUEST PATHS')).dy,
          ),
        );
      },
    );

    testWidgets('an api_key row keeps the same editor', (tester) async {
      await pumpDetail(
        tester,
        DownstreamAuth.fromJson({'type': 'api_key', 'api_key': '***'}),
      );
      await openAdvancedRequest(tester);
      expect(find.text('CUSTOM HEADERS'), findsOneWidget);
    });

    testWidgets('switching to a row with identical headers still loads them', (
      tester,
    ) async {
      // Regression: the drafts cache was keyed on the encoded stored block, so a
      // switch between two rows with equal headers skipped the reload, showed
      // "Add custom headers", and a save then wrote only the newly added row.
      final first = Downstream(
        id: 'a',
        name: 'A',
        baseUrl: 'https://a.test',
        auth: DownstreamAuth.fromJson({
          'type': 'api_key',
          'api_key': '***',
          'extra_headers': {'X-Same': 'v'},
        }),
        createdAt: DateTime(2026),
      );
      final second = first.copyWith(id: 'b', name: 'B');
      final notifier = _Downstreams(first);
      final selected = ValueNotifier('a');
      addTearDown(selected.dispose);
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<String>(
                valueListenable: selected,
                builder: (context, id, _) => DownstreamDetail(downstreamId: id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      notifier.catalogForTest(AsyncData([first, second]));
      await openAdvancedRequest(tester);
      expect(find.text('Edit 1 custom header'), findsOneWidget);

      selected.value = 'b';
      await tester.pumpAndSettle();
      await openAdvancedRequest(tester);
      // Same stored value, different row: the draft must still be loaded.
      expect(find.text('Edit 1 custom header'), findsOneWidget);
    });
  });

  group('inline edits commit on blur and Enter', () {
    Future<_Downstreams> pumpDetail(
      WidgetTester tester, {
      String baseUrl = 'https://example.test',
      List<String> apiFormats = const [],
      Map<String, String> formatUrls = const {},
      String? apiKey = 'saved-key',
    }) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: baseUrl,
          apiKey: apiKey,
          apiFormats: apiFormats,
          formatUrls: formatUrls,
          createdAt: DateTime(2026),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return notifier;
    }

    const hostKey = ValueKey('downstream-host-field');
    const apiKeyKey = ValueKey('downstream-api-key-field');

    Future<void> blur(WidgetTester tester) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    testWidgets('API HOST saves when focus leaves the field', (tester) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(hostKey), 'https://new.example.test');
      await tester.pump();
      await blur(tester);
      expect(notifier.patches, [
        {'base_url': 'https://new.example.test'},
      ]);
      expect(find.text('Base URL updated'), findsOneWidget);
    });

    testWidgets('API HOST saves once on Enter and not again on blur', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(hostKey), 'https://new.example.test');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await blur(tester);
      expect(notifier.patches.length, 1);
      expect(notifier.patches.single['base_url'], 'https://new.example.test');
    });

    testWidgets('an invalid API HOST is rejected without a request', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(hostKey), 'not-a-url');
      await tester.pump();
      await blur(tester);
      expect(notifier.patches, isEmpty);
      expect(find.textContaining('Must be a valid URL'), findsOneWidget);
    });

    testWidgets('a provider refresh mid-typing does not wipe the API HOST', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(hostKey), 'https://typing.example');
      await tester.pump();
      // Simulates the dashboard's 60s auto-refresh (and every CRUD refresh).
      notifier.catalogForTest(AsyncData([notifier.downstream]));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byKey(hostKey)).controller!.text,
        'https://typing.example',
      );
      await blur(tester);
      expect(notifier.patches.single['base_url'], 'https://typing.example');
    });

    testWidgets('API KEY saves when focus leaves the field', (tester) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(apiKeyKey), 'typed-key');
      await tester.pump();
      await blur(tester);
      expect(notifier.saves, ['typed-key']);
      expect(find.text('API key saved'), findsOneWidget);
    });

    testWidgets('API KEY saves once on Enter and not again on blur', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(apiKeyKey), 'typed-key');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await blur(tester);
      expect(notifier.saves, ['typed-key']);
    });

    testWidgets('a provider refresh mid-typing does not wipe the API KEY', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      await tester.enterText(find.byKey(apiKeyKey), 'typed-key');
      await tester.pump();
      notifier.catalogForTest(AsyncData([notifier.downstream]));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byKey(apiKeyKey)).controller!.text,
        'typed-key',
      );
      await blur(tester);
      expect(notifier.saves, ['typed-key']);
    });

    testWidgets('blurring right after reveal does not re-save the key', (
      tester,
    ) async {
      final notifier = await pumpDetail(tester);
      notifier.revealedApiKey = 'saved-key';
      await tester.ensureVisible(find.byTooltip('Reveal saved key'));
      await tester.tap(find.byTooltip('Reveal saved key'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byKey(apiKeyKey)).controller!.text,
        'saved-key',
      );
      // Focusing and leaving the revealed value must not echo it back.
      await tester.tap(find.byKey(apiKeyKey));
      await tester.pump();
      await blur(tester);
      expect(notifier.saves, isEmpty);
    });

    testWidgets('per-format URL override saves on blur', (tester) async {
      final notifier = await pumpDetail(tester, apiFormats: ['openai']);
      await tester.ensureVisible(find.text('ADVANCED REQUEST'));
      await tester.tap(find.text('ADVANCED REQUEST'));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('downstream-format-url-openai'));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'https://openai.example');
      await tester.pump();
      await blur(tester);
      expect(notifier.patches.single, {
        'format_urls': {'openai': 'https://openai.example'},
      });
    });

    testWidgets('renaming commits once on Enter', (tester) async {
      final notifier = await pumpDetail(tester);
      final nameField = find.widgetWithText(TextFormField, 'Provider');
      await tester.enterText(nameField, 'Renamed');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(notifier.patches, [
        {'name': 'Renamed'},
      ]);
    });

    testWidgets('switching rows drops an in-progress edit', (tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final first = Downstream(
        id: 'a',
        name: 'A',
        baseUrl: 'https://a.test',
        createdAt: DateTime(2026),
      );
      final second = first.copyWith(
        id: 'b',
        name: 'B',
        baseUrl: 'https://b.test',
      );
      final notifier = _Downstreams(first);
      final selected = ValueNotifier('a');
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<String>(
                valueListenable: selected,
                builder: (context, id, _) => DownstreamDetail(downstreamId: id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      notifier.catalogForTest(AsyncData([first, second]));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(hostKey), 'https://typed.test');
      await tester.pump();
      selected.value = 'b';
      await tester.pumpAndSettle();
      // The half-typed host of row "a" must not be written onto row "b".
      expect(notifier.patches, isEmpty);
      expect(
        tester.widget<TextFormField>(find.byKey(hostKey)).controller!.text,
        'https://b.test',
      );
    });
  });

  group('allowance reads follow credential changes', () {
    testWidgets('saving an API key re-reads that provider immediately', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notifier = _Downstreams(
        Downstream(
          id: 'ds',
          name: 'Provider',
          baseUrl: 'https://example.test',
          apiKey: 'saved-key',
          createdAt: DateTime(2026),
        ),
      );
      final quotas = _QuotaSpy();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            downstreamsProvider.overrideWith(() => notifier),
            connection.connectionNotifierProvider.overrideWith(_Connected.new),
            quotasProvider.overrideWith(() => quotas),
          ],
          child: const MaterialApp(
            home: Scaffold(body: DownstreamDetail(downstreamId: 'ds')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('downstream-api-key-field')),
        'rotated-key',
      );
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(notifier.saves, ['rotated-key']);
      // The per-provider read is deliberate: a read-all could skip this
      // provider while it sits in the daemon's failed-read retry hold.
      expect(quotas.refreshOneCalls, ['ds']);
      expect(quotas.readNowCalls, 0);
    });
  });
}

/// Records the pane's allowance-read calls without touching a daemon.
class _QuotaSpy extends Quotas {
  final refreshOneCalls = <String>[];
  int readNowCalls = 0;

  @override
  Map<String, QuotaReading> build() => const {};

  @override
  Future<void> load({bool readNow = false}) async {
    if (readNow) readNowCalls++;
  }

  @override
  Future<void> refreshOne(String downstreamId) async {
    refreshOneCalls.add(downstreamId);
  }
}

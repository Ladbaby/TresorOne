import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/alias_group_ensure.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/models/log_inspect.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/models/plugin_package.dart';
import 'package:tresor_one/models/runtime_config.dart';
import 'package:tresor_one/models/connection_config.dart';

void main() {
  group('Model JSON serialization round-trips', () {
    test('ChatGPT Codex recipe preserves base URL paths and device OAuth', () {
      // Tresor config.example.yaml ChatGPT subscription recipe (v0.11.0).
      final recipe = <String, dynamic>{
        'id': 'chatgpt',
        'name': 'ChatGPT subscription',
        'api_formats': ['openai_responses'],
        'base_url': 'https://chatgpt.com/backend-api/codex',
        'format_paths': {'openai_responses': '/responses'},
        'auth': {
          'type': 'oauth',
          'flow': 'device',
          'device_auth_url':
              'https://auth.openai.com/api/accounts/deviceauth/usercode',
          'device_token_url':
              'https://auth.openai.com/api/accounts/deviceauth/token',
          'device_verify_url': 'https://auth.openai.com/codex/device',
          'token_url': 'https://auth.openai.com/oauth/token',
          'client_id': 'app_EMoamEEZ73f0CkXaXp7hrann',
          'device_redirect_uri': 'https://auth.openai.com/deviceauth/callback',
        },
        'output_model_ids': ['gpt-6-astra'],
        'created_at': '2026-01-01T00:00:00Z',
      };
      final ds = Downstream.fromJson(recipe);
      expect(ds.baseUrl, recipe['base_url']);
      expect(ds.apiFormats, ['openai_responses']);
      expect(ds.formatPaths, {'openai_responses': '/responses'});
      expect(ds.formatUrls, isEmpty);
      expect(ds.auth!.isOAuth, isTrue);
      expect(ds.apiKey, isNull);
      expect(ds.auth!.toJson(), recipe['auth']);
      final renamed = ds.copyWith(name: 'Renamed subscription');
      expect(renamed.baseUrl, ds.baseUrl);
      expect(renamed.apiFormats, ds.apiFormats);
      expect(renamed.formatPaths, ds.formatPaths);
      expect(renamed.auth, ds.auth);
      final wire = renamed.toJson();
      expect(wire['format_paths'], recipe['format_paths']);
      expect(wire['auth'], recipe['auth']);
      expect(wire.containsKey('format_urls'), isFalse);
      expect(Downstream.fromJson(jsonDecode(jsonEncode(wire))), renamed);
    });

    test('Downstream format paths decode defensively and round trip', () {
      for (final raw in [null, 'invalid', <String, dynamic>{}]) {
        expect(Downstream.fromJson({'format_paths': raw}).formatPaths, isEmpty);
      }
      final ds = Downstream.fromJson({
        'format_paths': {
          'openai_responses': '/responses',
          'future': '/custom',
          'bad': null,
        },
      });
      expect(ds.formatPaths, {
        'openai_responses': '/responses',
        'future': '/custom',
      });
      expect(Downstream.fromJson(ds.toJson()), ds);
      expect(ds.copyWith(name: 'renamed').formatPaths, ds.formatPaths);
      expect(ds.copyWith(formatPaths: {}).formatPaths, isEmpty);
      expect(
        ds.copyWith(formatPaths: {}).toJson().containsKey('format_paths'),
        isFalse,
      );
    });

    test('Downstream path equality and hash are order independent', () {
      final ds = Downstream.fromJson({
        'format_paths': {'a': '/a', 'b': '/b'},
      });
      final reordered = ds.copyWith(formatPaths: {'b': '/b', 'a': '/a'});
      expect(reordered, ds);
      expect(reordered.hashCode, ds.hashCode);
      expect(ds.copyWith(formatPaths: {'a': '/other'}), isNot(ds));
      expect(ds.copyWith(formatPaths: {}), isNot(ds));
    });
    test(
      'Downstream legacy enabled defaults and explicit state round trips',
      () {
        expect(Downstream.fromJson({}).isEnabled, isTrue);
        expect(Downstream.fromJson({'is_enabled': null}).isEnabled, isTrue);
        for (final enabled in [false, true]) {
          final ds = Downstream.fromJson({'is_enabled': enabled});
          expect(ds.isEnabled, enabled);
          expect(ds.toJson()['is_enabled'], enabled);
          expect(Downstream.fromJson(ds.toJson()).isEnabled, enabled);
          expect(ds.copyWith(name: 'renamed').isEnabled, enabled);
        }
      },
    );

    test('Downstream enabled changes participate in equality and hashing', () {
      final enabled = Downstream.fromJson({});
      final disabled = enabled.copyWith(isEnabled: false);
      expect(disabled, isNot(enabled));
      expect(disabled.copyWith(isEnabled: true), enabled);
      expect(disabled.copyWith(isEnabled: false).hashCode, disabled.hashCode);
      expect({enabled, disabled}, hasLength(2));
      expect(disabled.copyWith(name: 'renamed').isEnabled, isFalse);
    });
    test('legacy key decoding never masks malformed nested authentication', () {
      for (final response in [
        {'api_key': 'legacy'},
        {'auth': null, 'api_key': 'legacy'},
      ]) {
        final ds = Downstream.fromJson(response);
        expect(ds.apiKey, isNull);
        expect(ds.auth, isNull);
        expect(Downstream.fromJson(ds.toJson()).apiKey, isNull);
      }
      for (final malformed in [false, 'oauth', 1, <dynamic>[]]) {
        expect(
          () => Downstream.fromJson({'auth': malformed, 'api_key': 'stale'}),
          throwsFormatException,
        );
      }
      final nested = Downstream.fromJson({
        'auth': <String, dynamic>{},
        'api_key': 'stale',
      });
      expect(nested.apiKey, isNull);
      expect(nested.toJson().containsKey('api_key'), isFalse);
    });

    test('Downstream nested auth wins over legacy key and round trips', () {
      final d = Downstream.fromJson({
        'auth': {'type': 'api_key', 'api_key': '***'},
        'api_key': 'stale',
      });
      expect(d.apiKey, '***');
      expect(d.toJson()['auth'], {'type': 'api_key', 'api_key': '***'});
      expect(d.toJson().containsKey('api_key'), isFalse);
      expect(d.copyWith(name: 'renamed').auth, d.auth);
      expect(d.copyWith(apiKey: '').auth!.apiKey, '');
      expect(d.copyWith(clearAuth: true).auth, isNull);
      expect(d.copyWith(clearAuth: true).apiKey, isNull);
      expect(d.copyWith(apiFormats: ['gemini']), isNot(d));
      expect(d.copyWith(outputModelIds: ['model']), isNot(d));
    });

    test(
      'OAuth recipes preserve unknown fields and do not expose static keys',
      () {
        final recipe = <String, dynamic>{
          'type': 'oauth',
          'flow': 'device',
          'client_secret': '***',
          'scopes': ['openid', 'email'],
          'future_field': {'nested': true},
        };
        final d = Downstream.fromJson({'auth': recipe, 'api_key': 'stale'});
        expect(d.apiKey, isNull);
        expect(d.auth!.isOAuth, isTrue);
        expect(d.copyWith(name: 'renamed').toJson()['auth'], recipe);
        recipe['client_secret'] = 'changed';
        final exposed = d.auth!.toJson();
        exposed['scopes'] = [];
        expect(d.auth!.toJson()['client_secret'], '***');
        expect(d.auth!.toJson()['scopes'], ['openid', 'email']);
        expect(d.copyWith(auth: DownstreamAuth.apiKey('new')).apiKey, 'new');
      },
    );

    test(
      'Authentication changes affect equality with order independent hashes',
      () {
        final a = Downstream.fromJson({
          'created_at': '2026-01-01T00:00:00Z',
          'auth': {
            'type': 'oauth',
            'extra_headers': {'b': '2', 'a': '1'},
          },
        });
        final b = a.copyWith(
          auth: DownstreamAuth.fromJson({
            'extra_headers': {'a': '1', 'b': '2'},
            'type': 'oauth',
          }),
        );
        expect(a, b);
        expect(a.hashCode, b.hashCode);
        expect(a.copyWith(auth: DownstreamAuth.apiKey('')), isNot(a));
      },
    );

    test('Downstream serializes and deserializes correctly', () {
      final original = Downstream(
        id: 'ds-1',
        name: 'Anthropic',
        baseUrl: 'https://api.anthropic.com',
        apiKey: 'sk-ant-123',
        apiFormats: ['anthropic'],
        outputModelIds: ['claude-sonnet-4'],
        createdAt: DateTime(2026, 1, 1),
      );

      final json = original.toJson();
      final copied = Downstream.fromJson(json);

      expect(copied.id, original.id);
      expect(copied.name, original.name);
      expect(copied.baseUrl, original.baseUrl);
      expect(copied.apiKey, original.apiKey);
      expect(copied.apiFormats, original.apiFormats);
      expect(copied.outputModelIds, original.outputModelIds);
      // No format_urls specified: the field defaults to an empty map.
      expect(copied.formatUrls, isEmpty);
    });

    test('Downstream decodes provider plugin bindings leniently', () {
      final ds = Downstream.fromJson({
        'id': 'ds-1',
        'name': 'Provider',
        'base_url': 'https://api.example.com',
        'created_at': '2026-01-01T00:00:00Z',
        'plugins': [
          {
            'id': 'step-1',
            'plugin_id': 'dialect',
            'config': {'mode': 'x'},
            'failure_policy': 'fail_closed',
          },
          // A binding without a plugin_id cannot be represented.
          {'id': 'step-2', 'config': {}},
          // Non-object entries are dropped, not fatal.
          'nonsense',
          {'plugin_id': 'second', 'failure_policy': 'ignore'},
        ],
      });
      expect(ds.plugins, hasLength(2));
      expect(ds.plugins.first.pluginId, 'dialect');
      expect(ds.plugins.first.id, 'step-1');
      expect(ds.plugins.first.config, {'mode': 'x'});
      expect(ds.plugins.first.failurePolicy, 'fail_closed');
      // The daemon clears anything that is not fail_closed.
      expect(ds.plugins.last.failurePolicy, isNull);
      expect(ds.plugins.last.id, isNull);
    });

    test('Downstream treats a missing or null plugins key as empty', () {
      for (final raw in [null, <Object?>[]]) {
        final ds = Downstream.fromJson({
          'id': 'ds-1',
          'name': 'Provider',
          'base_url': 'https://api.example.com',
          'created_at': '2026-01-01T00:00:00Z',
          'plugins': raw,
        });
        expect(ds.plugins, isEmpty);
      }
    });

    test('Downstream.toJson omits plugins so a PUT cannot clear bindings', () {
      // The daemon treats `plugins: []` as "clear" and an absent key as "keep".
      // Serializing the model wholesale must therefore never emit the field.
      final ds = Downstream(
        id: 'ds-1',
        name: 'Provider',
        baseUrl: 'https://api.example.com',
        apiFormats: const ['openai'],
        plugins: const [DownstreamPlugin(id: 'step-1', pluginId: 'dialect')],
        createdAt: DateTime(2026, 1, 1),
      );
      expect(ds.toJson().containsKey('plugins'), isFalse);
      // And a round-trip through toJson loses them, by design.
      expect(Downstream.fromJson(ds.toJson()).plugins, isEmpty);
      // The explicit wire form is available when a caller means to write it.
      expect(ds.plugins.single.toJson(), {
        'id': 'step-1',
        'plugin_id': 'dialect',
        'config': <String, dynamic>{},
      });
    });

    test(
      'Downstream equality covers plugin bindings key-order-insensitively',
      () {
        final base = Downstream(
          id: 'ds-1',
          name: 'Provider',
          baseUrl: 'https://api.example.com',
          createdAt: DateTime(2026, 1, 1),
        );
        final withPlugins = base.copyWith(
          plugins: const [
            DownstreamPlugin(
              id: 'step-1',
              pluginId: 'dialect',
              config: {'b': 2, 'a': 1},
            ),
          ],
        );
        final reordered = base.copyWith(
          plugins: [
            DownstreamPlugin.fromJson({
              'id': 'step-1',
              'plugin_id': 'dialect',
              'config': {'a': 1, 'b': 2},
            })!,
          ],
        );
        expect(withPlugins, reordered);
        expect(withPlugins.hashCode, reordered.hashCode);
        expect(base, isNot(withPlugins));
        expect(
          base.copyWith(plugins: const [DownstreamPlugin(pluginId: 'other')]),
          isNot(withPlugins),
        );
      },
    );

    test('Downstream round-trips format_urls through toJson and fromJson', () {
      // Mirrors the DeepSeek example from config.example.yaml: an
      // anthropic override against a root base URL. Verifies the
      // snake_case wire key is honored by both directions.
      final original = Downstream(
        id: 'ds-ds',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        apiKey: 'sk-ds-123',
        apiFormats: ['openai', 'anthropic'],
        outputModelIds: ['deepseek-chat'],
        formatUrls: const {'anthropic': 'https://api.deepseek.com/anthropic'},
        createdAt: DateTime(2026, 1, 1),
      );

      final json = original.toJson();
      // The custom toJson always emits the key when non-empty; verify
      // the wire-format key is snake_case and the value is preserved.
      expect(
        json['format_urls'],
        equals({'anthropic': 'https://api.deepseek.com/anthropic'}),
      );

      final copied = Downstream.fromJson(json);

      expect(copied.formatUrls, original.formatUrls);
      expect(
        copied.formatUrls['anthropic'],
        'https://api.deepseek.com/anthropic',
      );
      expect(copied.formatUrls.containsKey('openai'), isFalse);
    });

    test(
      'Downstream.fromJson defaults formatUrls to empty map when omitted',
      () {
        // Pre-feature daemons (Go omitempty) never emit the field. The
        // lenient decoder must coerce a missing field to an empty map
        // instead of crashing on the dynamic cast.
        final json = <String, dynamic>{
          'id': 'ds-1',
          'name': 'Test',
          'base_url': 'https://test.com',
          'api_key': null,
          'api_formats': <String>[],
          'output_model_ids': <String>[],
          'created_at': '2026-01-01T00:00:00Z',
          // Intentionally no format_urls key.
        };
        final d = Downstream.fromJson(json);
        expect(d.formatUrls, isEmpty);
      },
    );

    test('Downstream.fromJson drops null / non-string / empty entries', () {
      // Defensive decoding: a malformed server response (mid-migration
      // daemon, accidental nulls, wrong types) must not crash. Only
      // entries whose key is a String and whose value is a non-empty
      // String survive; everything else is dropped silently so a single
      // bad row doesn't poison the rest of the downstream list.
      // Cast the literal to Map<dynamic, dynamic> so heterogeneous keys
      // (e.g. the int 42 below) can coexist with String keys without
      // confusing static type inference.
      final Map<dynamic, dynamic> formatUrlsRaw = <dynamic, dynamic>{
        'anthropic': null, // null value — drop
        'openai': 123, // non-string value — drop
        'gemini': '', // empty string value — drop
        42: 'https://non-string-key.com', // non-string key — drop
        'valid_key': 'https://valid.example.com', // keep
      };
      final Map<String, dynamic> json = <String, dynamic>{
        'id': 'ds-1',
        'name': 'Test',
        'base_url': 'https://test.com',
        'api_key': null,
        'api_formats': <String>[],
        'output_model_ids': <String>[],
        'format_urls': formatUrlsRaw,
        'created_at': '2026-01-01T00:00:00Z',
      };
      final d = Downstream.fromJson(json);
      expect(d.formatUrls, equals({'valid_key': 'https://valid.example.com'}));
      expect(d.formatUrls.containsKey('anthropic'), isFalse);
      expect(d.formatUrls.containsKey('openai'), isFalse);
      expect(d.formatUrls.containsKey('gemini'), isFalse);
    });

    test('Downstream.toJson omits format_urls when empty (omitempty)', () {
      // The Go daemon uses `omitempty` on the wire format: when there
      // are no overrides, the field is absent. The custom toJson must
      // match that contract so a pre-feature daemon doesn't try to
      // coerce an empty map and accidentally clobber server state.
      final d = Downstream(
        id: 'ds-1',
        name: 'Test',
        baseUrl: 'https://test.com',
        apiFormats: const [],
        outputModelIds: const [],
        formatUrls: const {},
        createdAt: DateTime(2026, 1, 1),
      );
      final json = d.toJson();
      expect(json.containsKey('format_urls'), isFalse);
    });

    test('Downstream.toJson includes format_urls when non-empty', () {
      final d = Downstream(
        id: 'ds-1',
        name: 'Test',
        baseUrl: 'https://test.com',
        apiFormats: const [],
        outputModelIds: const [],
        formatUrls: const {'anthropic': 'https://anthropic.example.com'},
        createdAt: DateTime(2026, 1, 1),
      );
      final json = d.toJson();
      expect(
        json['format_urls'],
        equals({'anthropic': 'https://anthropic.example.com'}),
      );
    });

    test('Alias serializes and deserializes correctly', () {
      final original = Alias(
        id: 'al-1',
        inputModelId: 'gpt-4',
        downstreamId: 'anthropic',
        downstreamName: 'Anthropic',
        outputModelId: 'claude-sonnet',
        apiFormats: ['anthropic', 'openai-responses'],
        isActive: true,
        isRegex: false,
        groupOrder: 0,
        createdAt: DateTime(2026, 1, 1),
      );

      final json = original.toJson();
      final copied = Alias.fromJson(json);

      expect(copied.id, original.id);
      expect(copied.inputModelId, original.inputModelId);
      expect(copied.isActive, original.isActive);
      expect(copied.apiFormats, original.apiFormats);
    });

    test('Alias parses api_formats with backward-compat default', () {
      final json = <String, dynamic>{
        'id': 'al-2',
        'input_model_id': 'gpt-4',
        'downstream_id': 'anthropic',
        'output_model_id': 'claude-sonnet',
        'is_active': true,
        'is_regex': false,
        'group_order': 0,
        'created_at': DateTime(2026, 1, 1).toIso8601String(),
      };
      final alias = Alias.fromJson(json);
      expect(alias.apiFormats, isEmpty);
    });

    test('AliasGroup round-trips announced_names', () {
      // Server returns a group with announced_names (the field is
      // group-level in the upstream Tresor schema). After round-tripping
      // through toJson/fromJson, the list must match exactly.
      final original = AliasGroup(
        inputModelId: 'claude-opus.*',
        activeId: 'al-1',
        options: [
          Alias(
            id: 'al-1',
            inputModelId: 'claude-opus.*',
            downstreamId: 'anthropic',
            downstreamName: 'Anthropic',
            outputModelId: 'claude-opus-4',
            isActive: true,
            isRegex: true,
            groupOrder: 0,
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
        announcedNames: const ['claude-opus-5', 'claude-opus-2026'],
      );

      // Full JSON round-trip: encode to a wire-format string, then
      // decode it back. This is what the HTTP client does in
      // production, so it exercises the lenient decoder's behavior
      // against the JSON value types real clients see.
      final wire = jsonEncode(original.toJson());
      final decoded = jsonDecode(wire) as Map<String, dynamic>;

      expect(
        decoded['announced_names'],
        equals(['claude-opus-5', 'claude-opus-2026']),
      );

      final copied = AliasGroup.fromJson(decoded);
      expect(copied.inputModelId, original.inputModelId);
      expect(copied.activeId, original.activeId);
      expect(copied.options, hasLength(1));
      expect(copied.options.first.id, 'al-1');
      expect(copied.announcedNames, original.announcedNames);
    });

    test('AliasGroup defaults announced_names to empty list when missing', () {
      // Pre-feature daemons (or non-regex groups) won't return the field.
      // The deserializer must still succeed and treat the missing field
      // as an empty list.
      final json = {
        'input_model_id': 'gpt-4',
        'active_id': null,
        'options': <Map<String, dynamic>>[],
      };
      final group = AliasGroup.fromJson(json);
      expect(group.announcedNames, isEmpty);
    });

    test(
      'AliasGroup copyWith clears announcedNames when empty list provided',
      () {
        final group = AliasGroup(
          inputModelId: 'claude-opus.*',
          options: const [],
          announcedNames: const ['claude-opus-5'],
        );
        final cleared = group.copyWith(announcedNames: const []);
        expect(cleared.announcedNames, isEmpty);
      },
    );

    test('AliasGroup equality considers announcedNames', () {
      final a = AliasGroup(
        inputModelId: 'claude-opus.*',
        options: const [],
        announcedNames: const ['x'],
      );
      final b = AliasGroup(
        inputModelId: 'claude-opus.*',
        options: const [],
        announcedNames: const ['x'],
      );
      final c = AliasGroup(
        inputModelId: 'claude-opus.*',
        options: const [],
        announcedNames: const ['y'],
      );
      expect(a, equals(b));
      expect(a, isNot(equals(c)));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('Rule equality includes all routing and pipeline state', () {
      final original = Rule(
        id: 'r-1',
        name: 'Rule',
        patternPath: '*',
        patternModels: const ['model'],
        matchFormat: const ['openai'],
        matchDownstreamFormat: const ['anthropic'],
        matchDownstreams: const ['disabled', 'missing'],
        pipelineConfig: '[]',
        isEnabled: false,
        createdAt: DateTime.utc(2026),
      );
      final copied = Rule.fromJson(original.toJson());
      expect(copied, original);
      expect(copied.hashCode, original.hashCode);
      expect({original, copied}, hasLength(1));
      for (final changed in [
        original.copyWith(id: 'other'),
        original.copyWith(name: 'Renamed'),
        original.copyWith(patternPath: '/v1/*'),
        original.copyWith(patternModels: ['other-model']),
        original.copyWith(matchFormat: ['gemini']),
        original.copyWith(matchDownstreamFormat: ['openai']),
        original.copyWith(matchDownstreams: ['disabled']),
        original.copyWith(matchDownstreams: []),
        original.copyWith(matchDownstreams: ['missing', 'disabled']),
        original.copyWith(pipelineConfig: '[{"plugin_id":"test"}]'),
        original.copyWith(isEnabled: true),
        original.copyWith(createdAt: DateTime.utc(2026, 2)),
      ]) {
        expect(changed, isNot(original));
        expect({original, changed}, hasLength(2));
      }
    });

    test('Rule serializes and deserializes correctly', () {
      final original = Rule(
        id: 'r-1',
        name: 'Chat Rule',
        patternPath: '/v1/chat',
        patternModels: ['gpt-4'],
        matchFormat: ['openai'],
        matchDownstreamFormat: ['anthropic'],
        matchDownstreams: ['anthropic'],
        pipelineConfig: '[]',
        isEnabled: true,
        createdAt: DateTime(2026, 1, 1),
      );

      final json = original.toJson();
      final copied = Rule.fromJson(json);

      expect(copied.id, original.id);
      expect(copied.name, original.name);
      expect(copied.isEnabled, original.isEnabled);
      expect(copied.patternModels, original.patternModels);
      // Verify the deprecated singular key is not emitted.
      expect(json.containsKey('pattern_model'), isFalse);
      expect(json['pattern_models'], ['gpt-4']);
    });

    test('LogEntry serializes and deserializes correctly', () {
      final original = LogEntry(
        id: 42,
        timestamp: DateTime(2026, 1, 1),
        method: 'POST',
        path: '/v1/chat/completions',
        model: 'gpt-4',
        resolvedModel: 'claude-sonnet',
        downstreamId: 'anthropic',
        downstreamName: 'Anthropic',
        aliasGroup: 'gpt-4',
        ruleIds: ['r-1'],
        status: 200,
        duration: 1234.5,
        error: null,
        level: 'info',
        message: 'Request processed',
      );

      final json = original.toJson();
      final copied = LogEntry.fromJson(json);

      expect(copied.id, original.id);
      expect(copied.method, original.method);
      expect(copied.status, original.status);
      expect(copied.level, original.level);
      expect(copied.message, original.message);
    });

    test('LogEntry parses server Z-suffixed UTC timestamps', () {
      // The Tresor daemon serializes time.Time as RFC3339 UTC, e.g.
      // "2026-06-23T14:00:00.123Z". `DateTime.parse` returns a UTC DateTime
      // — its `.toLocal()` must reflect the system timezone offset.
      final json = {
        'id': 1,
        'timestamp': '2026-06-23T14:00:00.123Z',
        'method': 'POST',
        'path': '/v1/chat/completions',
        'model': 'gpt-4',
        'status': 200,
        'duration': 12.5,
      };

      final entry = LogEntry.fromJson(json);

      expect(entry.timestamp.isUtc, isTrue);
      // The local representation of 14:00 UTC is 14:00 + offset.
      // The wall-clock fields must equal the local view of that instant.
      final utc = DateTime.utc(2026, 6, 23, 14, 0, 0, 123);
      expect(
        entry.timestamp.toUtc(),
        equals(utc),
        reason: 'Round-trip must preserve the exact instant',
      );
      expect(
        entry.timestamp.toLocal().timeZoneOffset,
        equals(DateTime.now().timeZoneOffset),
        reason: '.toLocal() must apply the system timezone offset',
      );
      expect(entry.timestamp.toLocal().hour, equals(utc.toLocal().hour));
      expect(entry.timestamp.toLocal().minute, 0);
      expect(entry.timestamp.toLocal().second, 0);
      expect(entry.timestamp.toLocal().millisecond, 123);
    });

    test('Plugin serializes and deserializes correctly', () {
      final original = Plugin(
        id: 'rate_limiter',
        description: 'Limits request rate',
      );

      final json = original.toJson();
      final copied = Plugin.fromJson(json);

      expect(copied.id, original.id);
      expect(copied.description, original.description);
    });

    test('ConnectionConfig serializes and deserializes correctly', () {
      final original = ConnectionConfig(
        host: '127.0.0.1',
        port: 11510,
        useTls: false,
        adminPassword: 'secret',
        isLocalMode: false,
        endpoint: 'http://127.0.0.1:11510',
      );

      final json = original.toJson();
      final copied = ConnectionConfig.fromJson(json);

      expect(copied.host, original.host);
      expect(copied.port, original.port);
      expect(copied.endpoint, original.endpoint);
      expect(copied.baseUrl, 'http://127.0.0.1:11510');
    });

    test('RuntimeConfig serializes and deserializes correctly', () {
      final original = RuntimeConfig(
        proxyMode: 'auto',
        proxyApiKeys: ['sk-ant-123'],
        adminPasswordSet: true,
        defaultTab: 'Aliases',
        logLevel: 'info',
        capturePayloads: true,
        retryOnEmpty: true,
      );

      final json = original.toJson();
      final copied = RuntimeConfig.fromJson(json);

      expect(copied.proxyMode, original.proxyMode);
      expect(copied.proxyApiKeys, original.proxyApiKeys);
      expect(copied.adminPasswordSet, original.adminPasswordSet);
      expect(copied.logLevel, original.logLevel);
      expect(copied.capturePayloads, true);
      expect(copied.retryOnEmpty, true);
    });

    test('RuntimeConfig defaults capturePayloads to false when missing', () {
      // Old daemons (pre-v0.6.0) don't return capture_payloads. The
      // deserializer should still succeed and treat the missing field
      // as the documented default (off).
      final json = {'proxy_mode': 'auto', 'admin_password_set': false};
      final cfg = RuntimeConfig.fromJson(json);
      expect(cfg.capturePayloads, false);
    });

    test('RuntimeConfig round-trips dashboardIncludeCacheTokens', () {
      final original = RuntimeConfig(
        proxyMode: 'auto',
        dashboardIncludeCacheTokens: false,
      );
      final json = original.toJson();
      final copied = RuntimeConfig.fromJson(json);
      expect(copied.dashboardIncludeCacheTokens, false);

      // An absent field must read as the default (on) rather than false:
      // older daemons always counted cache hits, and a config response that
      // omits the key should not silently switch the dashboard to exclusive.
      expect(
        RuntimeConfig.fromJson({
          'proxy_mode': 'auto',
        }).dashboardIncludeCacheTokens,
        true,
      );
    });

    test('RuntimeConfig defaults retryOnEmpty to false when missing', () {
      // Old daemons (pre-retry-on-empty) don't return retry_on_empty.
      // The deserializer should still succeed and treat the missing
      // field as off.
      final json = {'proxy_mode': 'auto', 'admin_password_set': false};
      final cfg = RuntimeConfig.fromJson(json);
      expect(cfg.retryOnEmpty, false);
    });
    test('LogInspect deserializes the v0.6.0+ schema', () {
      final json = {
        'id': 42,
        'timestamp': '2026-07-08T13:00:36Z',
        'path': '/v1/chat/completions',
        'method': 'POST',
        'model': 'gpt-4o',
        'resolved_model': 'gpt-4o-2024-08-06',
        'downstream_id': 'openai',
        'downstream_name': 'OpenAI',
        'client_ip': '203.0.113.42',
        'status': 200,
        'request': {
          'content_type': 'application/json',
          'body': '{"model":"gpt-4o"}',
        },
        'response': {
          'content_type': 'application/json',
          'body': '{"choices":[]}',
          'truncated': false,
        },
      };
      final inspect = LogInspect.fromJson(json);
      expect(inspect.id, 42);
      expect(inspect.clientIp, '203.0.113.42');
      expect(inspect.request.contentType, 'application/json');
      expect(inspect.request.body, '{"model":"gpt-4o"}');
      expect(inspect.response.truncated, false);
      // The pre-v0.13 shape omits every new field; nothing may be invented.
      expect(inspect.usage, isNull);
      expect(inspect.usageScope, isNull);
      expect(inspect.flow, isNull);
      expect(inspect.flowTruncated, isNull);
      expect(inspect.taskId, isNull);
      expect(inspect.executionId, isNull);
      expect(inspect.inferenceId, isNull);
      expect(inspect.isIntegration, isFalse);
    });

    test('LogInspect decodes integration usage, flow and ids', () {
      final inspect = LogInspect.fromJson({
        'id': 7,
        'timestamp': '2026-08-01T00:00:00Z',
        'path': '/v1/messages',
        'method': 'POST',
        'status': 200,
        'usage_scope': 'task',
        'usage': {'input_tokens': 10, 'output_tokens': 20, 'cached_tokens': 5},
        'flow_truncated': true,
        'task_id': 'task-1',
        'execution_id': 'exec-1',
        'inference_id': 'inf-1',
        'request': {'content_type': 'application/json', 'body': '{}'},
        'response': {'content_type': 'text/event-stream', 'body': ''},
        'flow': [
          {
            'kind': 'generation_request',
            'generation': 1,
            'content_type': 'application/json',
            'body': '{"model":"gpt-4o"}',
          },
          {'kind': 'tool_call', 'generation': 1, 'tool_name': 'search'},
          {
            'kind': 'tool_result',
            'generation': 1,
            'tool_name': 'search',
            'call_id': 'call-1',
            'body': 'result text',
          },
          {'kind': 'recovery', 'generation': 1, 'replayed': true},
          {'kind': 'error', 'generation': 2, 'error': 'upstream 500'},
        ],
      });
      expect(inspect.isIntegration, isTrue);
      expect(inspect.usageScope, 'task');
      expect(inspect.usage!.inputTokens, 10);
      expect(inspect.usage!.cachedTokens, 5);
      expect(inspect.flowTruncated, isTrue);
      expect(inspect.taskId, 'task-1');
      expect(inspect.executionId, 'exec-1');
      expect(inspect.inferenceId, 'inf-1');
      expect(inspect.flow, hasLength(5));
      final request = inspect.flow!.first;
      expect(request.kind, LogFlowEvent.generationRequest);
      expect(request.contentType, 'application/json');
      expect(request.body, '{"model":"gpt-4o"}');
      expect(inspect.flow![2].callId, 'call-1');
      expect(inspect.flow![3].replayed, isTrue);
      expect(inspect.flow![4].error, 'upstream 500');
      // Only the three round kinds survive the renderer's gate; `tool_call` and
      // `recovery` are omitted, and `error` gets its own block rather than a
      // round.
      expect(
        inspect.flow!
            .where((e) => LogFlowEvent.renderedKinds.contains(e.kind))
            .map((e) => e.kind),
        [LogFlowEvent.generationRequest, LogFlowEvent.toolResult],
      );
      expect(LogFlowEvent.renderedKinds, hasLength(3));
      expect(
        LogFlowEvent.renderedKinds,
        isNot(contains(LogFlowEvent.errorKind)),
      );
    });

    test('LogInspect tolerates malformed usage and flow entries', () {
      // A partial capture can carry shapes the typed model does not expect.
      final inspect = LogInspect.fromJson({
        'id': 1,
        'timestamp': '2026-08-01T00:00:00Z',
        'path': '/v1/messages',
        'method': 'POST',
        'status': 200,
        'usage': 'not a map',
        'flow': [
          'nonsense',
          {'kind': 'generation_request', 'generation': '2'},
        ],
        'request': {'content_type': 'application/json', 'body': '{}'},
        'response': {'content_type': 'application/json', 'body': '{}'},
      });
      expect(inspect.usage, isNull);
      // The non-object entry is dropped, the object one is kept.
      expect(inspect.flow, hasLength(1));
      // A stringified generation is coerced rather than thrown.
      expect(inspect.flow!.single.generation, 2);
    });

    test('LogEntry decodes diagnostic and usage_scope', () {
      final entry = LogEntry.fromJson({
        'id': 3,
        'timestamp': '2026-08-01T00:00:00Z',
        'method': 'POST',
        'path': '/v1/messages',
        'model': 'claude',
        'status': 400,
        'duration': 12.5,
        'diagnostic': 'request:empty_body',
        'usage_scope': 'task',
        'usage': {'input_tokens': 1},
      });
      expect(entry.diagnostic, 'request:empty_body');
      expect(entry.usageScope, 'task');
      // A normal entry carries neither.
      final plain = LogEntry.fromJson({
        'id': 4,
        'timestamp': '2026-08-01T00:00:00Z',
        'method': 'POST',
        'path': '/v1/messages',
        'model': 'claude',
        'status': 200,
        'duration': 1,
      });
      expect(plain.diagnostic, isNull);
      expect(plain.usageScope, isNull);
    });
  });

  group('LogEntry.fromJson defensive parsing', () {
    test('tolerates null id, status, and duration (placeholder '
        'system-message entries)', () {
      // Tresor occasionally emits debug / system-message entries
      // that lack the usual request fields. The decoder must not
      // throw on these — a single malformed frame would otherwise
      // crash the SSE stream and freeze the Logs tab. See
      // `_idFromJson`, `_intFromJson`, `_durationFromJson` in
      // lib/models/log_entry.dart and the matching try/catch in
      // lib/core/sse_client.dart.
      final json = {
        'id': null,
        'timestamp': '2026-08-03T12:00:00Z',
        'method': 'INFO',
        'path': 'system',
        'model': 'debug',
        'status': null,
        'duration': null,
        'level': 'debug',
        'message': 'alias match: model → downstream',
      };

      final entry = LogEntry.fromJson(json);

      expect(entry.id, 0);
      expect(entry.status, 0);
      expect(entry.duration, 0.0);
      expect(entry.level, 'debug');
      expect(entry.message, 'alias match: model → downstream');
    });

    test('tolerates missing id / status / duration keys entirely', () {
      final json = {
        'timestamp': '2026-08-03T12:00:00Z',
        'method': 'INFO',
        'path': 'system',
        'model': 'debug',
        'level': 'debug',
        'message': 'something happened',
      };

      final entry = LogEntry.fromJson(json);

      expect(entry.id, 0);
      expect(entry.status, 0);
      expect(entry.duration, 0.0);
    });

    test('parses stringified numeric fields defensively', () {
      // The server returns numeric fields today; if a future
      // refactor changes them to strings, the tolerant converters
      // should not throw. We don't make assumptions about the
      // unit for stringified `duration` (the wire format numbers
      // are milliseconds; a stringified one is ambiguous), so we
      // only assert it parses to a finite number.
      final json = {
        'id': '42',
        'timestamp': '2026-08-03T12:00:00Z',
        'method': 'POST',
        'path': '/v1/chat/completions',
        'model': 'gpt-4',
        'status': '200',
        'duration': '1234',
      };

      final entry = LogEntry.fromJson(json);

      expect(entry.id, 42);
      expect(entry.status, 200);
      expect(entry.duration.isFinite, isTrue);
      expect(entry.duration, greaterThan(0));
    });
  });

  test('managed_by decodes leniently and is omitted when empty', () {
    // Absence is the norm: the daemon omits the key for user-installed packages.
    final plain = PluginPackage.fromJson({
      'id': 'mine',
      'version': '1',
      'description': 'd',
      'active': true,
      'compatible': true,
      'executable': true,
    });
    expect(plain.managedBy, isEmpty);
    expect(plain.isManaged, isFalse);
    expect(plain.toJson().containsKey('managed_by'), isFalse);

    final owned = PluginPackage.fromJson({
      'id': 'wire',
      'version': '1',
      'description': 'd',
      'active': true,
      'compatible': true,
      'executable': true,
      'managed_by': ['openai', 'openai-2'],
    });
    expect(owned.managedBy, ['openai', 'openai-2']);
    expect(owned.isManaged, isTrue);
    expect(owned.toJson()['managed_by'], ['openai', 'openai-2']);

    // A malformed or empty list must not create a phantom owner.
    final junk = PluginPackage.fromJson({
      'id': 'x',
      'version': '1',
      'description': 'd',
      'active': true,
      'compatible': true,
      'executable': true,
      'managed_by': [1, '', null],
    });
    expect(junk.managedBy, isEmpty);
    expect(junk.isManaged, isFalse);
  });

  group('EnsureAliasGroupResult defensive parsing', () {
    test('missing optional fields fall back to empty values', () {
      final result = EnsureAliasGroupResult.fromJson({'status': 'single'});

      expect(result.status, 'single');
      expect(result.group, '');
      expect(result.activeOptionId, isNull);
      expect(result.addedDownstreamIds, isEmpty);
      expect(result.didCreate, isFalse);
      expect(result.didExtend, isFalse);
    });

    test('a non-string entry in the added list is dropped, not fatal', () {
      final result = EnsureAliasGroupResult.fromJson({
        'status': 'extended',
        'group': 'gpt-x',
        'added_downstream_ids': ['ds-2', 7, null, '', 'ds-3'],
      });

      expect(result.addedDownstreamIds, ['ds-2', '', 'ds-3']);
      expect(result.didExtend, isTrue);
    });

    test('an unknown status is preserved verbatim', () {
      final result = EnsureAliasGroupResult.fromJson({
        'status': 'healed-in-some-future-daemon',
        'group': 'gpt-x',
      });

      expect(result.status, 'healed-in-some-future-daemon');
      expect(result.didCreate, isFalse);
      expect(result.didExtend, isFalse);
    });
  });
}

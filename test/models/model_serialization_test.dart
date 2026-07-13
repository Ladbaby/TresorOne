import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/models/log_inspect.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/models/runtime_config.dart';
import 'package:tresor_one/models/connection_config.dart';

void main() {
  group('Model JSON serialization round-trips', () {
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

    test('Rule serializes and deserializes correctly', () {
      final original = Rule(
        id: 'r-1',
        name: 'Chat Rule',
        patternPath: '/v1/chat',
        patternModel: 'gpt-4',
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
      );

      final json = original.toJson();
      final copied = RuntimeConfig.fromJson(json);

      expect(copied.proxyMode, original.proxyMode);
      expect(copied.proxyApiKeys, original.proxyApiKeys);
      expect(copied.adminPasswordSet, original.adminPasswordSet);
      expect(copied.logLevel, original.logLevel);
      expect(copied.capturePayloads, true);
    });

    test('RuntimeConfig defaults capturePayloads to false when missing', () {
      // Old daemons (pre-v0.6.0) don't return capture_payloads. The
      // deserializer should still succeed and treat the missing field
      // as the documented default (off).
      final json = {
        'proxy_mode': 'auto',
        'admin_password_set': false,
      };
      final cfg = RuntimeConfig.fromJson(json);
      expect(cfg.capturePayloads, false);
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
    });
  });
}

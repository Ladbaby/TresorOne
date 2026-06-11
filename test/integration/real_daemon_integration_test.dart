/// Integration test that starts a mock Tresor daemon server using the real API
/// response format, then exercises the client's service layer to verify
/// serialization, deserialization, and API contracts.
///
/// This tests the full round-trip: service -> http -> server -> http -> model.
///
/// Run from the project root:
///   dart test/integration/real_daemon_integration_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/services/auth_service.dart';
import 'package:tresor_one/services/downstream_service.dart';
import 'package:tresor_one/services/alias_service.dart';
import 'package:tresor_one/services/rule_service.dart';
import 'package:tresor_one/services/plugin_service.dart';
import 'package:tresor_one/services/config_service.dart';
import 'package:tresor_one/services/log_service.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:http/http.dart' as http;

int _port = 0;

void main() {
  late HttpServer server;
  late ApiClient apiClient;
  late http.Client httpClient;

  setUpAll(() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    _port = server.port;
    server.listen(_handleRequest);
    httpClient = http.Client();
    apiClient = ApiClient(client: httpClient, baseUrl: 'http://127.0.0.1:$_port');
  });

  tearDownAll(() async {
    await server.close();
    httpClient.close();
  });

  group('Real Daemon Integration', () {
    test('health check succeeds', () async {
      final resp = await httpClient.get(Uri.parse('http://127.0.0.1:$_port/api/health'));
      expect(resp.statusCode, equals(200));
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      expect(body['status'], equals('ok'));
    });

    test('AuthService login returns token', () async {
      final service = AuthService(apiClient);
      final token = await service.login('test-password');
      expect(token, isNotNull);
      expect(token, isNotEmpty);
    });

    test('AuthService refreshToken returns new token', () async {
      final service = AuthService(apiClient);
      final token = await service.refreshToken();
      expect(token, isNotNull);
    });

    test('AuthService checkAuthStatus returns correct state', () async {
      final service = AuthService(apiClient);
      // Auth disabled in mock server
      expect(await service.checkAuthStatus(), isFalse);
    });

    test('DownstreamService list returns downstreams', () async {
      final service = DownstreamService(apiClient);
      final list = await service.list();
      expect(list, isNotEmpty);
      expect(list.first.name, equals('OpenAI'));
    });

    test('DownstreamService create round-trips', () async {
      final service = DownstreamService(apiClient);
      final downstream = Downstream(
        id: 'ds-e2e-test',
        name: 'Anthropic',
        baseUrl: 'https://api.anthropic.com',
        apiKey: 'sk-ant-test',
        apiFormats: ['anthropic'],
        outputModelIds: ['claude-sonnet-4'],
        createdAt: DateTime.now(),
      );
      final created = await service.create(downstream);
      expect(created.name, equals('Anthropic'));
      expect(created.apiFormats, equals(['anthropic']));
    });

    test('DownstreamService get by ID', () async {
      final service = DownstreamService(apiClient);
      final ds = await service.get('ds-1');
      expect(ds.id, equals('ds-1'));
      expect(ds.name, equals('OpenAI'));
    });

    test('DownstreamService update', () async {
      final service = DownstreamService(apiClient);
      final ds = await service.get('ds-1');
      final updated = await service.update(ds.copyWith(name: 'Updated OpenAI'));
      expect(updated.name, equals('Updated OpenAI'));
    });

    test('DownstreamService delete', () async {
      final service = DownstreamService(apiClient);
      await service.delete('ds-1');
    });

    test('AliasService listGroups returns grouped aliases', () async {
      final service = AliasService(apiClient);
      final groups = await service.listGroups();
      expect(groups, isNotEmpty);
      expect(groups.first.inputModelId, equals('gpt-4o'));
      expect(groups.first.options, isNotEmpty);
      expect(groups.first.options.first.isActive, isTrue);
    });

    test('AliasService create round-trips', () async {
      final service = AliasService(apiClient);
      final alias = Alias(
        id: 'al-e2e',
        inputModelId: 'gpt-4',
        downstreamId: 'ds-1',
        downstreamName: 'OpenAI',
        outputModelId: 'gpt-4',
        isActive: false,
        isRegex: false,
        groupOrder: 0,
        createdAt: DateTime.now(),
      );
      final created = await service.create(alias);
      expect(created.inputModelId, equals('gpt-4'));
      expect(created.outputModelId, equals('gpt-4'));
    });

    test('AliasService get by ID', () async {
      final service = AliasService(apiClient);
      final alias = await service.get('al-1');
      expect(alias.id, equals('al-1'));
      expect(alias.inputModelId, equals('gpt-4o'));
    });

    test('AliasService activate', () async {
      final service = AliasService(apiClient);
      final activated = await service.activate('al-1');
      expect(activated.isActive, isTrue);
    });

    test('AliasService reorderGroups', () async {
      final service = AliasService(apiClient);
      await service.reorderGroups(['gpt-4o', 'gpt-4']);
    });

    test('AliasService deleteGroup', () async {
      final service = AliasService(apiClient);
      await service.deleteGroup('gpt-4o');
    });

    test('AliasService delete', () async {
      final service = AliasService(apiClient);
      await service.delete('al-1');
    });

    test('RuleService list returns rules', () async {
      final service = RuleService(apiClient);
      final list = await service.list();
      expect(list, isNotEmpty);
      expect(list.first.name, equals('Chat Rule'));
    });

    test('RuleService create round-trips', () async {
      final service = RuleService(apiClient);
      final rule = Rule(
        id: 'rule-e2e',
        name: 'Test Rule',
        patternPath: '/v1/chat/*',
        patternModel: 'gpt-4',
        matchFormat: ['openai'],
        matchDownstreamFormat: ['anthropic'],
        matchDownstreams: [],
        pipelineConfig: '[]',
        isEnabled: true,
        createdAt: DateTime.now(),
      );
      final created = await service.create(rule);
      expect(created.name, equals('Test Rule'));
      expect(created.isEnabled, isTrue);
    });

    test('RuleService get by ID', () async {
      final service = RuleService(apiClient);
      final rule = await service.get('rule-1');
      expect(rule.id, equals('rule-1'));
    });

    test('RuleService update', () async {
      final service = RuleService(apiClient);
      final rule = await service.get('rule-1');
      final updated = await service.update(rule.copyWith(name: 'Updated Rule'));
      expect(updated.name, equals('Updated Rule'));
    });

    test('RuleService setEnabled', () async {
      final service = RuleService(apiClient);
      final rule = await service.setEnabled('rule-1', false);
      expect(rule.isEnabled, isFalse);
    });

    test('RuleService delete', () async {
      final service = RuleService(apiClient);
      await service.delete('rule-1');
    });

    test('PluginService list returns plugins', () async {
      final service = PluginService(apiClient);
      final list = await service.list();
      expect(list, isNotEmpty);
      expect(list.first.id, equals('rate_limiter'));
      expect(list.first.description, equals('Limits request rate'));
    });

    test('ConfigService get returns runtime config', () async {
      final service = ConfigService(apiClient);
      final config = await service.get();
      expect(config.proxyMode, equals('auto'));
      expect(config.adminPasswordSet, isFalse);
      expect(config.logLevel, equals('info'));
    });

    test('ConfigService update round-trips', () async {
      final service = ConfigService(apiClient);
      final config = await service.get();
      final updated = await service.update(
          config.copyWith(proxyMode: 'passthrough'));
      expect(updated.proxyMode, equals('passthrough'));
    });

    test('ConfigService setLogLevel', () async {
      final service = ConfigService(apiClient);
      final level = await service.setLogLevel('debug');
      expect(level, equals('debug'));
    });

    test('ConfigService getLogLevel', () async {
      final service = ConfigService(apiClient);
      final level = await service.getLogLevel();
      expect(level, equals('debug'));
    });

    test('LogService getRecent returns logs', () async {
      final service = LogService(apiClient);
      final list = await service.getRecent();
      expect(list, isNotEmpty);
      expect(list.first.method, equals('POST'));
      expect(list.first.status, equals(200));
    });

    test('LogService getRecent with limit', () async {
      final service = LogService(apiClient);
      final list = await service.getRecent(limit: 10);
      expect(list, isNotEmpty);
    });
  });
}

/// Handles HTTP requests with real Tresor API response format.
Future<void> _handleRequest(HttpRequest req) async {
  final path = req.uri.path;
  final method = req.method;

  Future<String> readBody() async {
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  void sendResponse(int status, Map<String, dynamic> body) {
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body))
      ..close();
  }

  void sendListResponse(int status, List<dynamic> list) {
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(list))
      ..close();
  }

  void sendNoContent() {
    req.response
      ..statusCode = 204
      ..close();
  }

   // Health
  if (path == '/api/health') {
    sendResponse(200, {'status': 'ok'});
    return;
  }

  // Auth
  if (path == '/api/auth/status') {
    sendResponse(200, {'auth_enabled': false});
    return;
  }

  if (path == '/api/auth/login' && method == 'POST') {
    sendResponse(200, {'token': 'e2e-token'});
    return;
  }

  if (path == '/api/auth/refresh' && method == 'POST') {
    sendResponse(200, {'token': 'e2e-refreshed'});
    return;
  }

  // Downstreams
  if (path == '/api/downstreams' && method == 'GET') {
    sendListResponse(200, [
      {
        'id': 'ds-1',
        'name': 'OpenAI',
        'base_url': 'https://api.openai.com',
        'api_key': 'sk-...abc',
        'api_formats': ['openai'],
        'output_model_ids': ['gpt-4o', 'gpt-4'],
        'created_at': '2025-01-01T00:00:00Z',
      },
    ]);
    return;
  }

  if (path == '/api/downstreams' && method == 'POST') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(201, {
      'id': body['id'] ?? 'ds-new',
      'name': body['name'],
      'base_url': body['base_url'],
      'api_key': body['api_key'] ?? 'sk-...abc',
      'api_formats': body['api_formats'],
      'output_model_ids': body['output_model_ids'],
      'created_at': DateTime.now().toIso8601String(),
    });
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'GET') {
    final id = path.split('/').last;
    sendResponse(200, {
      'id': id,
      'name': 'OpenAI',
      'base_url': 'https://api.openai.com',
      'api_key': 'sk-...abc',
      'api_formats': ['openai'],
      'output_model_ids': ['gpt-4o'],
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'PUT') {
    final id = path.split('/').last;
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(200, {
      'id': id,
      'name': body['name'],
      'base_url': body['base_url'] ?? 'https://api.openai.com',
      'api_key': body['api_key'] ?? 'sk-...abc',
      'api_formats': body['api_formats'] ?? ['openai'],
      'output_model_ids': body['output_model_ids'] ?? ['gpt-4o'],
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'DELETE') {
    sendNoContent();
    return;
  }

  // Aliases (grouped format)
  if (path == '/api/aliases' && method == 'GET') {
    sendListResponse(200, [
      {
        'input_model_id': 'gpt-4o',
        'active_id': 'al-1',
        'options': [
          {
            'id': 'al-1',
            'input_model_id': 'gpt-4o',
            'downstream_id': 'ds-1',
            'downstream_name': 'OpenAI',
            'output_model_id': 'gpt-4o',
            'is_active': true,
            'is_regex': false,
            'group_order': 0,
            'created_at': '2025-01-01T00:00:00Z',
          },
        ],
      },
    ]);
    return;
  }

  if (path == '/api/aliases' && method == 'POST') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(201, {
      'id': body['id'] ?? 'al-new',
      'input_model_id': body['input_model_id'],
      'downstream_id': body['downstream_id'],
      'downstream_name': body['downstream_name'] ?? 'OpenAI',
      'output_model_id': body['output_model_id'],
      'is_active': body['is_active'] ?? false,
      'is_regex': body['is_regex'] ?? false,
      'group_order': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
    return;
  }

  if (path.startsWith('/api/aliases/') && path.endsWith('/activate')) {
    final id = path.split('/').firstWhere((s) => s.contains('-'));
    sendResponse(200, {
      'id': id,
      'input_model_id': 'gpt-4o',
      'downstream_id': 'ds-1',
      'downstream_name': 'OpenAI',
      'output_model_id': 'gpt-4o',
      'is_active': true,
      'is_regex': false,
      'group_order': 0,
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'GET') {
    final id = path.split('/').last;
    sendResponse(200, {
      'id': id,
      'input_model_id': 'gpt-4o',
      'downstream_id': 'ds-1',
      'downstream_name': 'OpenAI',
      'output_model_id': 'gpt-4o',
      'is_active': true,
      'is_regex': false,
      'group_order': 0,
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'PUT') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(200, {
      'id': body['id'] ?? path.split('/').firstWhere((s) => s.contains('-')),
      'input_model_id': body['input_model_id'] ?? 'gpt-4o',
      'downstream_id': body['downstream_id'] ?? 'ds-1',
      'downstream_name': body['downstream_name'] ?? 'OpenAI',
      'output_model_id': body['output_model_id'] ?? 'gpt-4o',
      'is_active': body['is_active'] ?? false,
      'is_regex': body['is_regex'] ?? false,
      'group_order': 0,
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'DELETE') {
    sendNoContent();
    return;
  }

  if (path == '/api/aliases/reorder' && method == 'POST') {
    sendResponse(200, {'ok': true});
    return;
  }

  if (path.startsWith('/api/aliases/group/') && method == 'DELETE') {
    sendNoContent();
    return;
  }

  // Rules
  if (path == '/api/rules' && method == 'GET') {
    sendListResponse(200, [
      {
        'id': 'rule-1',
        'name': 'Chat Rule',
        'pattern_path': '/v1/chat/*',
        'pattern_model': null,
        'match_format': [],
        'match_downstream_format': [],
        'match_downstreams': [],
        'pipeline_config': '[]',
        'is_enabled': true,
        'created_at': '2025-01-01T00:00:00Z',
      },
    ]);
    return;
  }

  if (path == '/api/rules' && method == 'POST') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(201, {
      'id': body['id'] ?? 'rule-new',
      'name': body['name'],
      'pattern_path': body['pattern_path'],
      'pattern_model': body['pattern_model'],
      'match_format': body['match_format'] ?? [],
      'match_downstream_format': body['match_downstream_format'] ?? [],
      'match_downstreams': body['match_downstreams'] ?? [],
      'pipeline_config': body['pipeline_config'] ?? '[]',
      'is_enabled': body['is_enabled'] ?? true,
      'created_at': DateTime.now().toIso8601String(),
    });
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'GET') {
    final id = path.split('/').last;
    sendResponse(200, {
      'id': id,
      'name': 'Chat Rule',
      'pattern_path': '/v1/chat/*',
      'pattern_model': null,
      'match_format': [],
      'match_downstream_format': [],
      'match_downstreams': [],
      'pipeline_config': '[]',
      'is_enabled': true,
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'PUT') {
    final id = path.split('/').firstWhere((s) => s.contains('-') || s.contains('_'));
    if (path.contains('/enable')) {
      final body = jsonDecode(await readBody()) as Map<String, dynamic>;
      sendResponse(200, {
        'id': id,
        'is_enabled': body['is_enabled'],
        'name': 'Chat Rule',
        'pattern_path': '/v1/chat/*',
        'pattern_model': null,
        'match_format': [],
        'match_downstream_format': [],
        'match_downstreams': [],
        'pipeline_config': '[]',
        'created_at': '2025-01-01T00:00:00Z',
      });
      return;
    }
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(200, {
      'id': id,
      'name': body['name'] ?? 'Chat Rule',
      'pattern_path': body['pattern_path'] ?? '/v1/chat/*',
      'pattern_model': body['pattern_model'],
      'match_format': body['match_format'] ?? [],
      'match_downstream_format': body['match_downstream_format'] ?? [],
      'match_downstreams': body['match_downstreams'] ?? [],
      'pipeline_config': body['pipeline_config'] ?? '[]',
      'is_enabled': body['is_enabled'] ?? true,
      'created_at': '2025-01-01T00:00:00Z',
    });
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'DELETE') {
    sendNoContent();
    return;
  }

  // Plugins
  if (path == '/api/plugins' && method == 'GET') {
    sendListResponse(200, [
      {
        'id': 'rate_limiter',
        'description': 'Limits request rate',
        'config_schema': null,
      },
    ]);
    return;
  }

  // Config
  if (path == '/api/config' && method == 'GET') {
    sendResponse(200, {
      'proxy_mode': 'auto',
      'proxy_api_keys': [],
      'admin_password_set': false,
      'default_tab': 'Downstreams',
      'log_level': 'info',
    });
    return;
  }

  if (path == '/api/config' && method == 'PUT') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(200, {
      'proxy_mode': body['proxy_mode'] ?? 'auto',
      'proxy_api_keys': body['proxy_api_keys'] ?? [],
      'admin_password_set': false,
      'default_tab': body['default_tab'] ?? 'Downstreams',
      'log_level': body['log_level'] ?? 'info',
    });
    return;
  }

  // Log Level
  if (path == '/api/log_level' && method == 'GET') {
    sendResponse(200, {'level': 'debug'});
    return;
  }

  if (path == '/api/log_level' && method == 'PUT') {
    final body = jsonDecode(await readBody()) as Map<String, dynamic>;
    sendResponse(200, {'level': body['level']});
    return;
  }

  // Logs
  if (path == '/api/logs' && method == 'GET') {
    sendListResponse(200, [
      {
        'id': 1,
        'timestamp': '2025-06-09T12:34:56Z',
        'method': 'POST',
        'path': '/v1/chat/completions',
        'model': 'gpt-4o',
        'resolved_model': 'gpt-4o',
        'downstream_id': 'ds-1',
        'downstream_name': 'OpenAI',
        'alias_group': 'gpt-4o',
        'rule_ids': ['rule-1'],
        'status': 200,
        'duration': 1234.5,
        'error': '',
      },
    ]);
    return;
  }

  // Version
  if (path == '/api/version') {
    sendResponse(200, {
      'version': '1.0.0',
      'build_time': '2025-01-01T00:00:00Z',
      'go_version': 'go1.21',
    });
    return;
  }

  req.response
    ..statusCode = 404
    ..headers.contentType = ContentType.json
    ..write(jsonEncode({'error': 'not found'}))
    ..close();
}

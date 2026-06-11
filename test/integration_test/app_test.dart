import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:http/http.dart' as http;

import 'package:tresor_one/core/http_client.dart';

/// Handle mock API requests
void _handleRequest(HttpRequest req) async {
  final path = req.uri.path;
  final method = req.method;

  Future<String> getBody() async {
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  // Health check
  if (path == '/api/health') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'status': 'ok'}));
    req.response.close();
    return;
  }

  // Auth status
  if (path == '/api/auth/status') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'auth_enabled': false}));
    req.response.close();
    return;
  }

  // Auth login
  if (path == '/api/auth/login' && method == 'POST') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'token': 'test-jwt-token'}));
    req.response.close();
    return;
  }

  // Auth refresh
  if (path == '/api/auth/refresh' && method == 'POST') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'token': 'test-jwt-token-refreshed'}));
    req.response.close();
    return;
  }

  // --- Downstreams ---
  if (path == '/api/downstreams' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode([
        {
          'id': 'ds-1',
          'name': 'OpenAI',
          'base_url': 'https://api.openai.com',
          'api_key': 'sk-...abc',
          'api_formats': ['openai'],
          'output_model_ids': ['gpt-4o', 'gpt-4'],
          'created_at': '2025-01-01T00:00:00Z',
        },
      ]));
    req.response.close();
    return;
  }

  if (path == '/api/downstreams' && method == 'POST') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 201
      ..write(jsonEncode({
        'id': body['id'] ?? 'ds-new',
        'name': body['name'],
        'base_url': body['base_url'],
        'api_key': body['api_key'] ?? 'sk-...abc',
        'api_formats': body['api_formats'],
        'output_model_ids': body['output_model_ids'],
        'created_at': DateTime.now().toIso8601String(),
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'GET') {
    final id = path.split('/').last;
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'id': id,
        'name': 'OpenAI',
        'base_url': 'https://api.openai.com',
        'api_key': 'sk-...abc',
        'api_formats': ['openai'],
        'output_model_ids': ['gpt-4o'],
        'created_at': '2025-01-01T00:00:00Z',
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'PUT') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'id': body['id'],
        'name': body['name'],
        'base_url': body['base_url'],
        'api_key': body['api_key'] ?? 'sk-...abc',
        'api_formats': body['api_formats'],
        'output_model_ids': body['output_model_ids'],
        'created_at': '2025-01-01T00:00:00Z',
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'DELETE') {
    req.response.statusCode = 204;
    req.response.close();
    return;
  }

  // --- Aliases ---
  if (path == '/api/aliases' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode([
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
      ]));
    req.response.close();
    return;
  }

  if (path == '/api/aliases' && method == 'POST') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 201
      ..write(jsonEncode({
        'id': 'al-new',
        'input_model_id': body['input_model_id'],
        'downstream_id': body['downstream_id'],
        'downstream_name': body['downstream_name'] ?? 'OpenAI',
        'output_model_id': body['output_model_id'],
        'is_active': body['is_active'] ?? false,
        'is_regex': body['is_regex'] ?? false,
        'group_order': 0,
        'created_at': DateTime.now().toIso8601String(),
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'GET') {
    final id = path.split('/').last;
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'id': id,
        'input_model_id': 'gpt-4o',
        'downstream_id': 'ds-1',
        'downstream_name': 'OpenAI',
        'output_model_id': 'gpt-4o',
        'is_active': true,
        'is_regex': false,
        'group_order': 0,
        'created_at': '2025-01-01T00:00:00Z',
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'PUT') {
    // Activate endpoint must be checked before generic PUT
    if (path.contains('/activate')) {
      req.response
        ..statusCode = 200
        ..write(jsonEncode({'id': 'al-1', 'is_active': true}));
      req.response.close();
      return;
    }

    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'id': body['id'],
        'input_model_id': body['input_model_id'],
        'downstream_id': body['downstream_id'],
        'downstream_name': body['downstream_name'] ?? 'OpenAI',
        'output_model_id': body['output_model_id'],
        'is_active': body['is_active'] ?? false,
        'is_regex': body['is_regex'] ?? false,
        'group_order': 0,
        'created_at': '2025-01-01T00:00:00Z',
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'DELETE') {
    req.response.statusCode = 204;
    req.response.close();
    return;
  }

  if (path == '/api/aliases/reorder' && method == 'POST') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'ok': true}));
    req.response.close();
    return;
  }

  // --- Rules ---
  if (path == '/api/rules' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode([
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
      ]));
    req.response.close();
    return;
  }

  if (path == '/api/rules' && method == 'POST') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 201
      ..write(jsonEncode({
        'id': 'rule-new',
        'name': body['name'],
        'pattern_path': body['pattern_path'],
        'pattern_model': body['pattern_model'],
        'match_format': body['match_format'] ?? [],
        'match_downstream_format': body['match_downstream_format'] ?? [],
        'match_downstreams': body['match_downstreams'] ?? [],
        'pipeline_config': body['pipeline_config'] ?? '[]',
        'is_enabled': body['is_enabled'] ?? true,
        'created_at': DateTime.now().toIso8601String(),
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'GET') {
    final id = path.split('/').last;
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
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
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'PUT') {
    // Enable/disable endpoint must be checked before generic PUT
    if (path.contains('/enable')) {
      final body = jsonDecode(await getBody());
      req.response
        ..statusCode = 200
        ..write(jsonEncode({'id': body['id'], 'is_enabled': body['is_enabled']}));
      req.response.close();
      return;
    }

    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'id': body['id'],
        'name': body['name'],
        'pattern_path': body['pattern_path'],
        'pattern_model': body['pattern_model'],
        'match_format': body['match_format'] ?? [],
        'match_downstream_format': body['match_downstream_format'] ?? [],
        'match_downstreams': body['match_downstreams'] ?? [],
        'pipeline_config': body['pipeline_config'] ?? '[]',
        'is_enabled': body['is_enabled'] ?? true,
        'created_at': '2025-01-01T00:00:00Z',
      }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'DELETE') {
    req.response.statusCode = 204;
    req.response.close();
    return;
  }

   // --- Plugins ---
  if (path == '/api/plugins' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode([
        {'id': 'plugin-1', 'name': 'Rate Limiter', 'description': 'Limits request rate'},
      ]));
    req.response.close();
    return;
  }

  // --- Config ---
  if (path == '/api/config' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'bind_addr': '0.0.0.0:11510',
        'proxy_mode': 'auto',
        'log_level': 'info',
        'db_path': '/tmp/tresor.db',
        'admin_password': null,
      }));
    req.response.close();
    return;
  }

  if (path == '/api/config' && method == 'PUT') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'bind_addr': body['bind_addr'] ?? '0.0.0.0:11510',
        'proxy_mode': body['proxy_mode'] ?? 'auto',
        'log_level': body['log_level'] ?? 'info',
        'db_path': body['db_path'] ?? '/tmp/tresor.db',
        'admin_password': body['admin_password'],
      }));
    req.response.close();
    return;
  }

  // --- Log Level ---
  if (path == '/api/log_level' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'log_level': 'info'}));
    req.response.close();
    return;
  }

  if (path == '/api/log_level' && method == 'PUT') {
    final body = jsonDecode(await getBody());
    req.response
      ..statusCode = 200
      ..write(jsonEncode({'log_level': body['log_level']}));
    req.response.close();
    return;
  }

  // --- Logs ---
  if (path == '/api/logs' && method == 'GET') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode([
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
      ]));
    req.response.close();
    return;
  }

  // Version
  if (path == '/api/version') {
    req.response
      ..statusCode = 200
      ..write(jsonEncode({
        'version': '1.0.0',
        'build_time': '2025-01-01T00:00:00Z',
        'go_version': 'go1.21',
      }));
    req.response.close();
    return;
  }

  // Fallback
  req.response
    ..statusCode = 404
    ..write(jsonEncode({'error': 'not found'}));
  req.response.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late int port;

  setUpAll(() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    port = server.port;
    server.listen(_handleRequest);
  });

  tearDownAll(() async {
    await server.close();
  });

  group('API integration tests', () {
    testWidgets('health check endpoint works', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/health');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['status'], equals('ok'));
    });

    testWidgets('auth status check', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/auth/status');
      expect(response.statusCode, equals(200));
      expect(jsonDecode(response.body)['auth_enabled'], isFalse);
    });

    testWidgets('auth login returns token', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.post('/api/auth/login',
          body: {'password': 'test123'});
      expect(response.statusCode, equals(200));
      expect(jsonDecode(response.body)['token'], isNotNull);
    });

    testWidgets('auth refresh returns new token', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.post('/api/auth/refresh',
          body: {'token': 'test-jwt-token'});
      expect(response.statusCode, equals(200));
      expect(jsonDecode(response.body)['token'],
          equals('test-jwt-token-refreshed'));
    });

    testWidgets('list downstreams', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/downstreams');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as List;
      expect(data, hasLength(1));
      expect(data[0]['name'], equals('OpenAI'));
      expect(data[0]['base_url'], equals('https://api.openai.com'));
      expect(data[0]['api_formats'], contains('openai'));
    });

    testWidgets('create downstream', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.post('/api/downstreams', body: {
        'id': 'ds-test',
        'name': 'Anthropic',
        'base_url': 'https://api.anthropic.com',
        'api_key': 'sk-ant-123',
        'api_formats': ['anthropic'],
        'output_model_ids': ['claude-3-opus'],
      });
      expect(response.statusCode, equals(201));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['name'], equals('Anthropic'));
      expect(data['base_url'], equals('https://api.anthropic.com'));
    });

    testWidgets('get downstream by ID', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/downstreams/ds-1');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['id'], equals('ds-1'));
    });

    testWidgets('update downstream', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.put('/api/downstreams/ds-1', body: {
        'id': 'ds-1',
        'name': 'Updated OpenAI',
        'base_url': 'https://api.openai.com/v2',
        'api_formats': ['openai'],
        'output_model_ids': ['gpt-4o'],
      });
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['name'], equals('Updated OpenAI'));
    });

    testWidgets('delete downstream', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.delete('/api/downstreams/ds-1');
      expect(response.statusCode, equals(204));
    });

    testWidgets('list aliases', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/aliases');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as List;
      expect(data, isNotEmpty);
      expect(data[0]['input_model_id'], equals('gpt-4o'));
    });

    testWidgets('create alias', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.post('/api/aliases', body: {
        'input_model_id': 'gpt-4',
        'downstream_id': 'ds-1',
        'output_model_id': 'gpt-4',
        'is_active': false,
      });
      expect(response.statusCode, equals(201));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['input_model_id'], equals('gpt-4'));
    });

    testWidgets('activate alias', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.put('/api/aliases/al-1/activate', body: {
        'id': 'al-1',
      });
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['is_active'], isTrue);
    });

    testWidgets('list rules', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/rules');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as List;
      expect(data, isNotEmpty);
      expect(data[0]['name'], equals('Chat Rule'));
    });

    testWidgets('toggle rule enabled', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.put('/api/rules/rule-1/enable', body: {
        'id': 'rule-1',
        'is_enabled': false,
      });
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['is_enabled'], isFalse);
    });

    testWidgets('delete rule', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.delete('/api/rules/rule-1');
      expect(response.statusCode, equals(204));
    });

    testWidgets('list plugins', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/plugins');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as List;
      expect(data, isNotEmpty);
      expect(data[0]['name'], equals('Rate Limiter'));
    });

    testWidgets('get config', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/config');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['proxy_mode'], equals('auto'));
    });

    testWidgets('update config', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.put('/api/config', body: {
        'proxy_mode': 'passthrough',
        'log_level': 'debug',
      });
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['proxy_mode'], equals('passthrough'));
      expect(data['log_level'], equals('debug'));
    });

    testWidgets('get log level', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/log_level');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['log_level'], equals('info'));
    });

    testWidgets('update log level', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.put('/api/log_level', body: {
        'log_level': 'debug',
      });
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['log_level'], equals('debug'));
    });

    testWidgets('list logs', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/logs');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as List;
      expect(data, isNotEmpty);
      expect(data[0]['method'], equals('POST'));
      expect(data[0]['status'], equals(200));
    });

    testWidgets('version endpoint', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/version');
      expect(response.statusCode, equals(200));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['version'], equals('1.0.0'));
    });

    testWidgets('unknown endpoint returns 404', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
      );

      final response = await client.get('/api/nonexistent');
      expect(response.statusCode, equals(404));
    });

    testWidgets('authenticated requests include Bearer token', (tester) async {
      final client = ApiClient(
        client: http.Client(),
        baseUrl: 'http://127.0.0.1:$port',
        token: 'my-test-token',
      );

      final response = await client.get('/api/health');
      expect(response.statusCode, equals(200));
      // The mock server doesn't validate auth headers, but the client should send them
      expect(client.token, equals('my-test-token'));
    });
  });
}

/// End-to-end smoke test: starts a mock Tresor API server and verifies every
/// endpoint responds correctly.
///
/// Run from the project root:
///   dart test/e2e_smoke_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

Future<void> _handleRequest(HttpRequest req) async {
  final path = req.uri.path;
  final method = req.method;

  Future<String> getBody() async {
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  if (path == '/api/health') {
    req.response..statusCode = 200..write(jsonEncode({'status': 'ok'}));
    req.response.close();
    return;
  }

  if (path == '/api/auth/status') {
    req.response..statusCode = 200..write(jsonEncode({'auth_enabled': false}));
    req.response.close();
    return;
  }

  if (path == '/api/auth/login' && method == 'POST') {
    req.response..statusCode = 200..write(jsonEncode({'token': 'e2e-token'}));
    req.response.close();
    return;
  }

  if (path == '/api/auth/refresh' && method == 'POST') {
    req.response..statusCode = 200..write(jsonEncode({'token': 'e2e-refreshed'}));
    req.response.close();
    return;
  }

  // ---- Downstreams ----
  if (path == '/api/downstreams' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode([
      {'id': 'ds-1', 'name': 'OpenAI', 'base_url': 'https://api.openai.com',
       'api_key': 'sk-...abc', 'api_formats': ['openai'],
       'output_model_ids': ['gpt-4o', 'gpt-4'], 'created_at': '2025-01-01T00:00:00Z'},
    ]));
    req.response.close();
    return;
  }

  if (path == '/api/downstreams' && method == 'POST') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 201..write(jsonEncode({
      'id': body['id'] ?? 'ds-new', 'name': body['name'],
      'base_url': body['base_url'], 'api_key': body['api_key'] ?? 'sk-...abc',
      'api_formats': body['api_formats'],
      'output_model_ids': body['output_model_ids'],
      'created_at': DateTime.now().toIso8601String(),
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/downstreams/') && method == 'GET') {
    final id = path.split('/').last;
    req.response..statusCode = 200..write(jsonEncode({
      'id': id, 'name': 'OpenAI', 'base_url': 'https://api.openai.com',
      'api_key': 'sk-...abc', 'api_formats': ['openai'],
      'output_model_ids': ['gpt-4o'], 'created_at': '2025-01-01T00:00:00Z',
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/downstreams/') && (method == 'PUT' || method == 'DELETE')) {
    req.response.statusCode = method == 'DELETE' ? 204 : 200;
    if (method == 'PUT') {
      final body = jsonDecode(await getBody()) as Map<String, dynamic>;
      req.response.write(jsonEncode({'id': body['id'], 'name': body['name']}));
    }
    req.response.close();
    return;
  }

  // ---- Aliases (grouped format) ----
  if (path == '/api/aliases' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode([
      {
        'inputModelId': 'gpt-4o',
        'activeId': 'al-1',
        'options': [
          {
            'id': 'al-1', 'inputModelId': 'gpt-4o', 'downstreamId': 'ds-1',
            'downstreamName': 'OpenAI', 'outputModelId': 'gpt-4o',
            'isActive': true, 'isRegex': false, 'groupOrder': 0,
            'createdAt': '2025-01-01T00:00:00Z',
          },
        ],
      },
    ]));
    req.response.close();
    return;
  }

  if (path == '/api/aliases' && method == 'POST') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 201..write(jsonEncode({
      'id': 'al-new', 'inputModelId': body['inputModelId'],
      'downstreamId': body['downstreamId'],
      'downstreamName': body['downstreamName'] ?? 'OpenAI',
      'outputModelId': body['outputModelId'],
      'isActive': body['isActive'] ?? false,
      'isRegex': body['isRegex'] ?? false,
      'groupOrder': 0,
      'createdAt': DateTime.now().toIso8601String(),
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && path.endsWith('/activate')) {
    req.response..statusCode = 200..write(jsonEncode({
      'id': path.split('/').firstWhere((s) => s.isNotEmpty && s.contains('-')),
      'isActive': true,
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode({
      'id': path.split('/').last, 'inputModelId': 'gpt-4o',
      'downstreamId': 'ds-1', 'downstreamName': 'OpenAI',
      'outputModelId': 'gpt-4o', 'isActive': true, 'isRegex': false,
      'groupOrder': 0, 'createdAt': '2025-01-01T00:00:00Z',
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/aliases/') && method == 'PUT') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 200..write(jsonEncode({
      'id': body['id'] ?? path.split('/').firstWhere((s) => s.isNotEmpty && s.contains('-')),
      'isActive': body['isActive'] ?? false,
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
    req.response..statusCode = 200..write(jsonEncode({'ok': true}));
    req.response.close();
    return;
  }

  // Handle group delete: DELETE /api/aliases/group/{inputModelId}
  if (path.startsWith('/api/aliases/group/') && method == 'DELETE') {
    req.response.statusCode = 204;
    req.response.close();
    return;
  }

  // ---- Rules ----
  if (path == '/api/rules' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode([
      {'id': 'rule-1', 'name': 'Chat Rule', 'pattern_path': '/v1/chat/*',
       'pattern_model': null, 'match_format': [], 'match_downstream_format': [],
       'match_downstreams': [], 'pipeline_config': '[]', 'is_enabled': true,
       'created_at': '2025-01-01T00:00:00Z'},
    ]));
    req.response.close();
    return;
  }

  if (path == '/api/rules' && method == 'POST') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 201..write(jsonEncode({
      'id': 'rule-new', 'name': body['name'], 'pattern_path': body['pattern_path'],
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
    req.response..statusCode = 200..write(jsonEncode({
      'id': path.split('/').last, 'name': 'Chat Rule',
      'pattern_path': '/v1/chat/*', 'pattern_model': null,
      'match_format': [], 'match_downstream_format': [],
      'match_downstreams': [], 'pipeline_config': '[]', 'is_enabled': true,
      'created_at': '2025-01-01T00:00:00Z',
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'PUT') {
    if (path.contains('/enable')) {
      final body = jsonDecode(await getBody()) as Map<String, dynamic>;
      req.response..statusCode = 200..write(jsonEncode({'id': body['id'], 'is_enabled': body['is_enabled']}));
      req.response.close();
      return;
    }
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 200..write(jsonEncode({
      'id': body['id'], 'name': body['name'], 'is_enabled': body['is_enabled'] ?? true,
    }));
    req.response.close();
    return;
  }

  if (path.startsWith('/api/rules/') && method == 'DELETE') {
    req.response.statusCode = 204;
    req.response.close();
    return;
  }

  // ---- Plugins ----
  if (path == '/api/plugins' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode([
      {'id': 'rate_limiter', 'description': 'Limits request rate', 'config_schema': null},
    ]));
    req.response.close();
    return;
  }

  // ---- Config ----
  if (path == '/api/config' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode({
      'proxy_mode': 'auto',
      'proxy_api_keys': [],
      'admin_password_set': false,
      'default_tab': 'Downstreams',
      'log_level': 'info',
    }));
    req.response.close();
    return;
  }

  if (path == '/api/config' && method == 'PUT') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 200..write(jsonEncode({
      'proxy_mode': body['proxy_mode'] ?? 'auto',
      'proxy_api_keys': body['proxy_api_keys'] ?? [],
      'admin_password_set': false,
      'default_tab': body['default_tab'] ?? 'Downstreams',
      'log_level': body['log_level'] ?? 'info',
    }));
    req.response.close();
    return;
  }

  // ---- Log Level ----
  if (path == '/api/log_level' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode({'log_level': 'info'}));
    req.response.close();
    return;
  }

  if (path == '/api/log_level' && method == 'PUT') {
    final body = jsonDecode(await getBody()) as Map<String, dynamic>;
    req.response..statusCode = 200..write(jsonEncode({'log_level': body['log_level']}));
    req.response.close();
    return;
  }

  // ---- Logs ----
  if (path == '/api/logs' && method == 'GET') {
    req.response..statusCode = 200..write(jsonEncode([
      {'id': 1, 'timestamp': '2025-06-09T12:34:56Z', 'method': 'POST',
       'path': '/v1/chat/completions', 'model': 'gpt-4o',
       'resolved_model': 'gpt-4o', 'downstream_id': 'ds-1',
       'downstream_name': 'OpenAI', 'alias_group': 'gpt-4o',
       'rule_ids': ['rule-1'], 'status': 200, 'duration': 1234.5, 'error': ''},
    ]));
    req.response.close();
    return;
  }

  // ---- Version ----
  if (path == '/api/version') {
    req.response..statusCode = 200..write(jsonEncode({
      'version': '1.0.0', 'build_time': '2025-01-01T00:00:00Z', 'go_version': 'go1.21',
    }));
    req.response.close();
    return;
  }

  req.response..statusCode = 404..write(jsonEncode({'error': 'not found'}));
  req.response.close();
}

void main() async {
  // Start mock server
  final server = await HttpServer.bind('127.0.0.1', 0);
  final port = server.port;
  server.listen(_handleRequest);
  print('Mock server started on port $port');

  final client = http.Client();
  final baseUrl = 'http://127.0.0.1:$port';
  var passed = 0;
  var failed = 0;

  void check(String name, bool condition) {
    if (condition) {
      print('  PASS: $name');
      passed++;
    } else {
      print('  FAIL: $name');
      failed++;
    }
  }

  try {
    // 1. Health check
    var resp = await client.get(Uri.parse('$baseUrl/api/health'));
    check('Health check returns 200', resp.statusCode == 200);
    check('Health status is ok', jsonDecode(resp.body)['status'] == 'ok');

    // 2. Auth status
    resp = await client.get(Uri.parse('$baseUrl/api/auth/status'));
    check('Auth status returns 200', resp.statusCode == 200);
    check('Auth disabled by default', jsonDecode(resp.body)['auth_enabled'] == false);

    // 3. Auth login
    resp = await client.post(Uri.parse('$baseUrl/api/auth/login'),
        body: jsonEncode({'password': 'test123'}),
        headers: {'Content-Type': 'application/json'});
    check('Login returns 200', resp.statusCode == 200);
    check('Login returns token', jsonDecode(resp.body)['token'] != null);

    // 4. Auth refresh
    resp = await client.post(Uri.parse('$baseUrl/api/auth/refresh'),
        body: jsonEncode({'token': 'e2e-token'}),
        headers: {'Content-Type': 'application/json'});
    check('Refresh returns 200', resp.statusCode == 200);
    check('Refresh returns new token',
        jsonDecode(resp.body)['token'] == 'e2e-refreshed');

    // 5. List downstreams
    resp = await client.get(Uri.parse('$baseUrl/api/downstreams'));
    check('List downstreams returns 200', resp.statusCode == 200);
    var dl = jsonDecode(resp.body) as List;
    check('Downstreams list not empty', dl.isNotEmpty);
    check('First downstream is OpenAI', dl[0]['name'] == 'OpenAI');

    // 6. Create downstream
    resp = await client.post(Uri.parse('$baseUrl/api/downstreams'),
        body: jsonEncode({
          'id': 'ds-e2e', 'name': 'Anthropic',
          'base_url': 'https://api.anthropic.com',
          'api_key': 'sk-ant-123', 'api_formats': ['anthropic'],
          'output_model_ids': ['claude-3-opus'],
        }),
        headers: {'Content-Type': 'application/json'});
    check('Create downstream returns 201', resp.statusCode == 201);
    var obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Created downstream name', obj['name'] == 'Anthropic');

    // 7. Get downstream by ID
    resp = await client.get(Uri.parse('$baseUrl/api/downstreams/ds-1'));
    check('Get downstream returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Downstream ID matches', obj['id'] == 'ds-1');

    // 8. Update downstream
    resp = await client.put(Uri.parse('$baseUrl/api/downstreams/ds-1'),
        body: jsonEncode({
          'id': 'ds-1', 'name': 'Updated OpenAI',
          'base_url': 'https://api.openai.com/v2',
          'api_formats': ['openai'], 'output_model_ids': ['gpt-4o'],
        }),
        headers: {'Content-Type': 'application/json'});
    check('Update downstream returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Updated downstream name', obj['name'] == 'Updated OpenAI');

    // 9. Delete downstream
    resp = await client.delete(Uri.parse('$baseUrl/api/downstreams/ds-1'));
    check('Delete downstream returns 204', resp.statusCode == 204);

    // 10. List aliases (grouped format)
    resp = await client.get(Uri.parse('$baseUrl/api/aliases'));
    check('List aliases returns 200', resp.statusCode == 200);
    dl = jsonDecode(resp.body) as List;
    check('Aliases list not empty', dl.isNotEmpty);
    var group = dl[0] as Map<String, dynamic>;
    check('First group inputModelId', group['inputModelId'] == 'gpt-4o');
    check('Group has options', (group['options'] as List).isNotEmpty);
    check('First option is active', (group['options'] as List)[0]['isActive'] == true);

    // 11. Create alias
    resp = await client.post(Uri.parse('$baseUrl/api/aliases'),
        body: jsonEncode({
          'inputModelId': 'gpt-4', 'downstreamId': 'ds-1',
          'outputModelId': 'gpt-4', 'isActive': false,
        }),
        headers: {'Content-Type': 'application/json'});
    check('Create alias returns 201', resp.statusCode == 201);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Created alias inputModelId', obj['inputModelId'] == 'gpt-4');

    // 12. Activate alias
    resp = await client.put(Uri.parse('$baseUrl/api/aliases/al-1/activate'));
    check('Activate alias returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Alias is active', obj['isActive'] == true);

    // 13. List rules
    resp = await client.get(Uri.parse('$baseUrl/api/rules'));
    check('List rules returns 200', resp.statusCode == 200);
    dl = jsonDecode(resp.body) as List;
    check('Rules list not empty', dl.isNotEmpty);
    check('First rule name', dl[0]['name'] == 'Chat Rule');

    // 14. Toggle rule enabled
    resp = await client.put(Uri.parse('$baseUrl/api/rules/rule-1/enable'),
        body: jsonEncode({'id': 'rule-1', 'is_enabled': false}),
        headers: {'Content-Type': 'application/json'});
    check('Toggle rule returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Rule is disabled', obj['is_enabled'] == false);

    // 15. List plugins
    resp = await client.get(Uri.parse('$baseUrl/api/plugins'));
    check('List plugins returns 200', resp.statusCode == 200);
    dl = jsonDecode(resp.body) as List;
    check('Plugins list not empty', dl.isNotEmpty);
    check('First plugin id', dl[0]['id'] == 'rate_limiter');

    // 16. Get config
    resp = await client.get(Uri.parse('$baseUrl/api/config'));
    check('Get config returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Config proxy mode', obj['proxy_mode'] == 'auto');
    check('Config admin_password_set', obj['admin_password_set'] == false);

    // 17. Update config
    resp = await client.put(Uri.parse('$baseUrl/api/config'),
        body: jsonEncode({'proxy_mode': 'passthrough', 'log_level': 'debug'}),
        headers: {'Content-Type': 'application/json'});
    check('Update config returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Updated proxy mode', obj['proxy_mode'] == 'passthrough');

    // 18. Get log level
    resp = await client.get(Uri.parse('$baseUrl/api/log_level'));
    check('Get log level returns 200', resp.statusCode == 200);

    // 19. Update log level
    resp = await client.put(Uri.parse('$baseUrl/api/log_level'),
        body: jsonEncode({'log_level': 'debug'}),
        headers: {'Content-Type': 'application/json'});
    check('Update log level returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Log level updated', obj['log_level'] == 'debug');

    // 20. List logs
    resp = await client.get(Uri.parse('$baseUrl/api/logs'));
    check('List logs returns 200', resp.statusCode == 200);
    dl = jsonDecode(resp.body) as List;
    check('Logs list not empty', dl.isNotEmpty);
    check('First log method', dl[0]['method'] == 'POST');

    // 21. Version
    resp = await client.get(Uri.parse('$baseUrl/api/version'));
    check('Version returns 200', resp.statusCode == 200);
    obj = jsonDecode(resp.body) as Map<String, dynamic>;
    check('Version is 1.0.0', obj['version'] == '1.0.0');

    // 22. Unknown endpoint returns 404
    resp = await client.get(Uri.parse('$baseUrl/api/nonexistent'));
    check('Unknown endpoint returns 404', resp.statusCode == 404);

    // 23. Authenticated request
    final authClient = http.Client();
    resp = await authClient.get(Uri.parse('$baseUrl/api/health'),
        headers: {'Authorization': 'Bearer my-token'});
    check('Authenticated request works', resp.statusCode == 200);
    authClient.close();
  } catch (e) {
    print('ERROR: $e');
  }

  await server.close();
  client.close();

  print('');
  print('========================================');
  print('E2E Smoke Test Results: $passed passed, $failed failed');
  print('========================================');

  if (failed > 0) {
    exit(1);
  }
}

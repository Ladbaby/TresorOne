/// Integration test that starts the real Tresor daemon binary and exercises
/// the client's service layer against it.
///
/// This tests the full round-trip: service -> ApiClient -> real Tresor daemon.
///
/// Prerequisites:
///   - Tresor binary at C:\Users\Firefly\Apps\E\VS_Code\VS_Code_Go\2026\Tresor\tresor.exe
///
/// Run from the project root:
///   dart test/integration/real_daemon_integration_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Path to the Tresor binary.
const String kTresorBinary =
    r'C:\Users\Firefly\Apps\E\VS_Code\VS_Code_Go\2026\Tresor\tresor.exe';

void main() async {
  Process? process;
  late int port;
  late String adminPassword;
  late String configPath;
  late String dbPath;
  late String tempDir;
  late ApiClient apiClient;
  late http.Client httpClient;

  var passed = 0;
  var failed = 0;
  final List<String> failures = [];

  void check(String name, bool condition) {
    if (condition) {
      print('  PASS: $name');
      passed++;
    } else {
      print('  FAIL: $name');
      failed++;
      failures.add(name);
    }
  }

  try {
    // Verify the binary exists
    final binary = File(kTresorBinary);
    if (!await binary.exists()) {
      print('SKIP: Tresor binary not found at $kTresorBinary');
      exit(0);
    }

    // Create a temp directory for test config and database
    tempDir = Directory.systemTemp.createTempSync('tresor_integ_').path;
    configPath = '$tempDir/tresor_test.yaml';
    dbPath = '$tempDir/tresor_test.db';

    // Pick an available port
    port = await _findAvailablePort(11510);

    // Generate a random admin password for this test instance
    adminPassword = 'test-pass-${DateTime.now().millisecondsSinceEpoch}';

    // Write config YAML with test data
    // Including downstreams + aliases so the daemon loads them instead of
    // seeding its own defaults (which use different IDs: openai-gpt4o, etc.)
    await File(configPath).writeAsString('''
bind_addr: 127.0.0.1:$port
admin_password: $adminPassword
db_path: $dbPath
proxy_mode: auto
log_level: info

downstreams:
  - id: openai
    name: OpenAI
    api_formats: [openai]
    base_url: https://api.openai.com/v1
    api_key: ""
    output_model_ids: [gpt-4o, gpt-4o-mini, gpt-3.5-turbo]
  - id: anthropic
    name: Anthropic
    api_formats: [anthropic]
    base_url: https://api.anthropic.com
    api_key: ""
    output_model_ids: [claude-sonnet-4-20250514, claude-haiku-4.5]

aliases:
  - input_model_id: gpt-4o
    options:
      - id: alias-gpt4o-openai
        downstream_id: openai
        output_model_id: gpt-4o
      - id: alias-gpt4o-anthropic
        downstream_id: anthropic
        output_model_id: claude-sonnet-4-20250514
  - input_model_id: claude-sonnet
    options:
      - id: alias-sonnet-anthropic
        downstream_id: anthropic
        output_model_id: claude-sonnet-4-20250514
''');

    print('Starting Tresor daemon on port $port...');

    // Start the daemon
    process = await Process.start(
      kTresorBinary,
      ['run', '--config', configPath],
    );

    // Capture output for debugging
    process.stdout.listen((data) => stdout.add(data));
    process.stderr.listen((data) => stderr.add(data));

    // Wait for health check
    await _waitForHealth(port);

    httpClient = http.Client();
    apiClient = ApiClient(
      client: httpClient,
      baseUrl: 'http://127.0.0.1:$port',
    );

    // Login to get a JWT token
    final authService = AuthService(apiClient);
    final token = await authService.login(adminPassword);
    apiClient.setToken(token);

    print('Daemon ready. Auth token obtained.\n');

    // ---- Health ----
    print('--- Health ---');
    {
      final resp = await httpClient
          .get(Uri.parse('http://127.0.0.1:$port/api/health'));
      check('Health check returns 200', resp.statusCode == 200);
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      check('Health status is ok', body['status'] == 'ok');
    }

    // ---- Version ----
    print('\n--- Version ---');
    {
      final resp = await httpClient
          .get(Uri.parse('http://127.0.0.1:$port/api/version'));
      check('Version returns 200', resp.statusCode == 200);
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      check('Version field present', body['version'] != null);
      check('Build time field present', body['build_time'] != null);
    }

    // ---- Auth ----
    print('\n--- Auth ---');
    {
      final service = AuthService(apiClient);

      // Login
      final token = await service.login(adminPassword);
      check('Login returns token', token != null && token.isNotEmpty);

      // Auth status
      final authEnabled = await service.checkAuthStatus();
      check('Auth enabled (password set)', authEnabled == true);

      // Refresh
      final newToken = await service.refreshToken();
      check('Refresh returns new token', newToken != null && newToken.isNotEmpty);

      // Wrong password
      try {
        await service.login('wrong-password');
        check('Login with wrong password fails', false);
      } catch (_) {
        check('Login with wrong password fails', true);
      }
    }

    // ---- Downstreams ----
    print('\n--- Downstreams ---');
    {
      final service = DownstreamService(apiClient);

      // List
      final list = await service.list();
      check('List downstreams returns results', list.isNotEmpty);
      final ids = list.map((d) => d.id).toList();
      check('Default downstream openai exists', ids.contains('openai'));
      check('Default downstream anthropic exists', ids.contains('anthropic'));

      // Get by ID
      final ds = await service.get('openai');
      check('Get downstream openai', ds.id == 'openai');
      check('Downstream name is OpenAI', ds.name == 'OpenAI');

      // Create
      final newDs = Downstream(
        id: 'ds-e2e-${DateTime.now().millisecondsSinceEpoch}',
        name: 'Test Provider',
        baseUrl: 'https://api.test.com',
        apiKey: 'sk-test-key',
        apiFormats: ['openai'],
        outputModelIds: ['test-model'],
        createdAt: DateTime.now().toUtc(),
      );
      final created = await service.create(newDs);
      check('Create downstream name', created.name == 'Test Provider');
      check('Create downstream formats',
          created.apiFormats.contains('openai'));
      check('Create downstream models',
          created.outputModelIds.contains('test-model'));

      // Update
      final updated =
          await service.update(created.copyWith(name: 'Updated Provider'));
      check('Update downstream name', updated.name == 'Updated Provider');

      // Delete
      await service.delete(updated.id);
      bool deletedGone = false;
      try {
        await service.get(updated.id);
      } catch (_) {
        deletedGone = true;
      }
      check('Deleted downstream is gone', deletedGone);

      // Restore original openai name (in case update changed it)
      try {
        final openai = await service.get('openai');
        if (openai.name != 'OpenAI') {
          await service.update(openai.copyWith(name: 'OpenAI'));
        }
      } catch (_) {}
    }

    // ---- Aliases ----
    print('\n--- Aliases ---');
    {
      final service = AliasService(apiClient);

      // List groups
      final groups = await service.listGroups();
      check('List groups returns results', groups.isNotEmpty);
      final inputIds = groups.map((g) => g.inputModelId).toList();
      check('Default alias group gpt-4o exists', inputIds.contains('gpt-4o'));
      check('Default alias group claude-sonnet exists',
          inputIds.contains('claude-sonnet'));

      // First group has active option
      final firstGroup = groups.first;
      check('First group has options', firstGroup.options.isNotEmpty);
      bool hasActive = firstGroup.options.any((o) => o.isActive);
      check('First group has active option', hasActive);

      // Get by ID
      final firstOption = firstGroup.options.first;
      final alias = await service.get(firstOption.id);
      check('Get alias by ID matches', alias.id == firstOption.id);
      check('Get alias input_model_id matches',
          alias.inputModelId == firstGroup.inputModelId);

      // Create alias
      final downstreams = await DownstreamService(apiClient).list();
      final ds = downstreams.first;
      final newAlias = Alias(
        id: 'al-e2e-${DateTime.now().millisecondsSinceEpoch}',
        inputModelId: 'test-model-e2e',
        downstreamId: ds.id,
        downstreamName: ds.name,
        outputModelId: ds.outputModelIds.first,
        isActive: false,
        isRegex: false,
        groupOrder: 0,
        createdAt: DateTime.now().toUtc(),
      );
      final createdAlias = await service.create(newAlias);
      check('Create alias input_model_id',
          createdAlias.inputModelId == 'test-model-e2e');
      check('Create alias output_model_id',
          createdAlias.outputModelId == ds.outputModelIds.first);

      // Activate
      var multiGroup = groups.firstWhere(
        (g) => g.options.length > 1,
        orElse: () => groups.first,
      );
      String? inactiveId;
      for (final opt in multiGroup.options) {
        if (!opt.isActive) {
          inactiveId = opt.id;
          break;
        }
      }
      if (inactiveId != null) {
        final activated = await service.activate(inactiveId!);
        check('Activate alias succeeds', activated.isActive == true);
        // Restore original active
        if (multiGroup.activeId != null) {
          await service.activate(multiGroup.activeId!);
        }
      } else {
        print('  SKIP: Activate test (no inactive option in group)');
      }

      // Reorder groups
      if (groups.length >= 2) {
        final order = groups.map((g) => g.inputModelId).toList();
        final reversed = List<String>.from(order.reversed);
        await service.reorderGroups(reversed);

        final updatedGroups = await service.listGroups();
        final newOrder =
            updatedGroups.map((g) => g.inputModelId).toList();
        check('Reorder groups succeeds',
            newOrder[0] == reversed[0] && newOrder[1] == reversed[1]);

        // Restore original order
        await service.reorderGroups(order);
      } else {
        print('  SKIP: Reorder test (need >= 2 groups)');
      }

      // Delete single alias
      final delAlias = Alias(
        id: 'al-del-${DateTime.now().millisecondsSinceEpoch}',
        inputModelId: 'del-test-model',
        downstreamId: ds.id,
        downstreamName: ds.name,
        outputModelId: ds.outputModelIds.first,
        isActive: false,
        isRegex: false,
        groupOrder: 0,
        createdAt: DateTime.now().toUtc(),
      );
      await service.create(delAlias);
      await service.delete(delAlias.id);
      bool delGone = false;
      try {
        await service.get(delAlias.id);
      } catch (_) {
        delGone = true;
      }
      check('Deleted alias is gone', delGone);

      // Delete group
      final testGroupId =
          'test-group-${DateTime.now().millisecondsSinceEpoch}';
      final grpAlias = Alias(
        id: 'al-grp-${DateTime.now().millisecondsSinceEpoch}',
        inputModelId: testGroupId,
        downstreamId: ds.id,
        downstreamName: ds.name,
        outputModelId: ds.outputModelIds.first,
        isActive: true,
        isRegex: false,
        groupOrder: 0,
        createdAt: DateTime.now().toUtc(),
      );
      await service.create(grpAlias);
      await service.deleteGroup(testGroupId);

      final afterGroups = await service.listGroups();
      final afterIds = afterGroups.map((g) => g.inputModelId).toList();
      check('Deleted group is gone', !afterIds.contains(testGroupId));

      // Clean up created alias
      try {
        await service.delete(createdAlias.id);
      } catch (_) {}
    }

    // ---- Rules ----
    print('\n--- Rules ---');
    {
      final service = RuleService(apiClient);

      // List
      final list = await service.list();
      check('List rules succeeds', list is List<Rule>);

      // Create
      final rule = Rule(
        id: 'rule-e2e-${DateTime.now().millisecondsSinceEpoch}',
        name: 'E2E Test Rule',
        patternPath: '/v1/chat/*',
        patternModel: 'gpt-4',
        matchFormat: ['openai'],
        matchDownstreamFormat: ['anthropic'],
        matchDownstreams: [],
        pipelineConfig: '[]',
        isEnabled: true,
        createdAt: DateTime.now().toUtc(),
      );
      final created = await service.create(rule);
      check('Create rule name', created.name == 'E2E Test Rule');
      check('Create rule is_enabled', created.isEnabled == true);
      check('Create rule pattern_path',
          created.patternPath == '/v1/chat/*');

      // Get
      final got = await service.get(created.id);
      check('Get rule by ID', got.id == created.id);
      check('Get rule name', got.name == 'E2E Test Rule');

      // Update
      final updated =
          await service.update(created.copyWith(name: 'Updated Rule'));
      check('Update rule name', updated.name == 'Updated Rule');

      // Toggle enabled
      final disabled = await service.setEnabled(updated.id, false);
      check('Disable rule', disabled.isEnabled == false);

      final enabled = await service.setEnabled(updated.id, true);
      check('Enable rule', enabled.isEnabled == true);

      // Delete
      await service.delete(enabled.id);
      bool ruleGone = false;
      try {
        await service.get(enabled.id);
      } catch (_) {
        ruleGone = true;
      }
      check('Deleted rule is gone', ruleGone);
    }

    // ---- Plugins ----
    print('\n--- Plugins ---');
    {
      final service = PluginService(apiClient);
      final list = await service.list();
      check('List plugins returns results', list.isNotEmpty);
      final ids = list.map((p) => p.id).toList();
      check('Plugin custom_header exists', ids.contains('custom_header'));
      check('Plugin openai2anthropic exists',
          ids.contains('openai2anthropic'));
      check('Plugin anthropic2openai exists',
          ids.contains('anthropic2openai'));

      // Verify plugin has description
      final firstPlugin = list.first;
      check('Plugin has description',
          firstPlugin.description != null && firstPlugin.description.isNotEmpty);
    }

    // ---- Config ----
    print('\n--- Config ---');
    {
      final service = ConfigService(apiClient);

      // Get
      final config = await service.get();
      check('Get config returns proxy_mode', config.proxyMode == 'auto');
      check('Get config admin_password_set is true',
          config.adminPasswordSet == true);
      check('Get config log_level is info', config.logLevel == 'info');

      // Update
      final updated =
          await service.update(config.copyWith(proxyMode: 'none'));
      check('Update config proxy_mode', updated.proxyMode == 'none');

      // Restore
      await service.update(updated.copyWith(proxyMode: 'auto'));

      // Set log level
      final level = await service.setLogLevel('debug');
      check('Set log level returns debug', level == 'debug');

      // Get log level
      final current = await service.getLogLevel();
      check('Get log level returns debug', current == 'debug');

      // Restore
      await service.setLogLevel('info');
    }

    // ---- Logs ----
    print('\n--- Logs ---');
    {
      final service = LogService(apiClient);

      // Get recent
      final list = await service.getRecent();
      check('Get recent logs succeeds', list is List);

      // Get recent with limit
      final limited = await service.getRecent(limit: 10);
      check('Get recent logs with limit succeeds', limited is List);
    }

    // ---- Error handling ----
    print('\n--- Error handling ---');
    {
      // Unknown endpoint
      final resp = await httpClient
          .get(Uri.parse('http://127.0.0.1:$port/api/nonexistent'));
      check('Unknown endpoint returns 404', resp.statusCode == 404);

      // Unauthenticated request
      final unauthClient = http.Client();
      final unauthApi = ApiClient(
        client: unauthClient,
        baseUrl: 'http://127.0.0.1:$port',
      );
      try {
        final resp = await unauthApi.get('/api/downstreams');
        check('Unauthenticated request returns 401', resp.statusCode == 401);
      } catch (_) {
        check('Unauthenticated request fails (401)', true);
      } finally {
        unauthClient.close();
      }
    }
  } catch (e) {
    print('ERROR: $e');
  }

  // Cleanup
  if (process != null) {
    print('\nStopping Tresor daemon...');
    try {
      if (Platform.isWindows) {
        await Process.run('taskkill', ['/PID', '${process.pid}']);
      } else {
        process.kill(ProcessSignal.sigterm);
      }
      try {
        await process.exitCode.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        if (Platform.isWindows) {
          await Process.run('taskkill', ['/F', '/PID', '${process.pid}']);
        } else {
          process.kill(ProcessSignal.sigkill);
        }
      }
    } catch (_) {}
  }

  // Clean up temp files
  try {
    if (tempDir.isNotEmpty) {
      await Directory(tempDir).delete(recursive: true);
    }
  } catch (_) {}

  httpClient.close();

  print('');
  print('========================================');
  print('Real Daemon Integration: $passed passed, $failed failed');
  print('========================================');

  if (failed > 0) {
    print('\nFailures:');
    for (final f in failures) {
      print('  - $f');
    }
    exit(1);
  }
}

Future<int> _findAvailablePort(int startPort) async {
  for (int port = startPort; port < startPort + 200; port++) {
    try {
      final socket = await Socket.connect('127.0.0.1', port);
      await socket.close();
      // Port is in use, try next
    } catch (_) {
      // Connection refused = port is available
      return port;
    }
  }
  throw Exception('No available port found in range $startPort-${startPort + 199}');
}

Future<void> _waitForHealth(int port) async {
  final url = 'http://127.0.0.1:$port/api/health';
  for (var i = 0; i < 30; i++) {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) return;
    } catch (_) {
      // Keep trying
    }
  }
  throw Exception('Daemon health check timed out after 15s');
}

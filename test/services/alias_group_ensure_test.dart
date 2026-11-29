import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tresor_one/core/http_client.dart';
import 'package:tresor_one/models/alias.dart';
import 'package:tresor_one/models/downstream.dart';
import 'package:tresor_one/services/alias_service.dart';
import 'package:tresor_one/services/downstream_service.dart';

/// Opt-in against a real binary: `TRESOR_TEST_BINARY=/path/to/tresor flutter
/// test test/services/alias_group_ensure_test.dart`.
///
/// Contract for `POST /api/downstreams/{id}/models/alias-group`, the endpoint
/// that makes routing explicit for a model several providers list (Tresor
/// commit 1f696d3, "fix:resolve name conflict"). Every `EnsureResult` status
/// is exercised against the daemon, plus the deterministic
/// (created_at, id) winner ordering and the guarantee that a model literally
/// named "alias-group" stays deletable.
void main() {
  final binary = Platform.environment['TRESOR_TEST_BINARY'];

  test(
    'ensure alias-group: created, covered, single, extended, no-enabled, '
    'inert heal, regex untouched, validation and ordering',
    () async {
      final directory = await Directory.systemTemp.createTemp('tresor-ensure-');
      addTearDown(() => directory.delete(recursive: true));
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      final address = '127.0.0.1:$port';
      // Unpredictable test-only password: a port race must never let this test
      // mutate an unrelated listener.
      final password = List.generate(
        32,
        (_) => Random.secure().nextInt(256),
      ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
      final config = File('${directory.path}/config.yaml');
      // A config with no downstreams/rules/aliases triggers SeedDefaults,
      // which would pollute the store with sample providers and alias groups.
      // Seed one throwaway provider instead and delete it once ready.
      await config.writeAsString(
        'bind_addr: $address\nproxy_mode: none\nadmin_password: $password\n'
        'log_level: warn\ndb_path: ${jsonEncode('${directory.path}/test.db')}\n'
        'downstreams:\n'
        '  - id: seed-guard\n'
        '    name: SeedGuard\n'
        '    base_url: https://seed-guard.test\n'
        '    api_formats: [openai]\n',
      );
      final process = await Process.start(binary!, [
        'run',
        '--config',
        config.path,
      ], workingDirectory: directory.path);
      addTearDown(() => process.kill(ProcessSignal.sigterm));
      final output = <String>[];
      process.stdout.transform(utf8.decoder).listen(output.add);
      process.stderr.transform(utf8.decoder).listen(output.add);

      final transport = http.Client();
      addTearDown(transport.close);
      final probe = Uri.parse('http://$address/api/config');
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (true) {
        try {
          final response = await transport
              .get(probe)
              .timeout(const Duration(seconds: 1));
          if (response.statusCode == 401 || response.statusCode == 200) break;
        } catch (_) {
          // Not listening yet.
        }
        if (DateTime.now().isAfter(deadline)) {
          fail('Daemon startup failed: $output');
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final api = ApiClient(
        client: transport,
        baseUrl: 'http://$address',
        token: password,
      );
      final service = DownstreamService(api);
      final aliases = AliasService(api);
      await service.delete('seed-guard');
      expect(await service.list(), isEmpty);
      expect(await aliases.listGroups(), isEmpty);

      Future<Downstream> provider(
        String id,
        String name,
        List<String> models,
      ) async {
        final created = await service.create(
          Downstream(
            id: id,
            name: name,
            baseUrl: 'https://$id.test',
            apiFormats: const ['openai'],
            outputModelIds: models,
            createdAt: DateTime.now(),
          ),
        );
        addTearDown(() => service.delete(created.id));
        return created;
      }

      AliasGroup groupNamed(List<AliasGroup> groups, String name) =>
          groups.singleWhere((g) => g.inputModelId == name);

      // --- single: fewer than two claimants, nothing to disambiguate ---
      final a = await provider('ens-a', 'A', ['shared-model', 'solo-model']);
      final single = await service.ensureModelAliasGroup(a.id, 'solo-model');
      expect(single.status, 'single');
      expect(single.group, 'solo-model');
      expect(single.activeOptionId, isNull);
      expect(single.addedDownstreamIds, isEmpty);
      expect(single.didCreate, isFalse);
      expect(single.didExtend, isFalse);
      expect(await aliases.listGroups(), isEmpty);

      // --- created: the provider that answers today is left active ---
      final b = await provider('ens-b', 'B', ['shared-model']);
      final created = await service.ensureModelAliasGroup(a.id, 'shared-model');
      expect(created.status, 'created');
      expect(created.group, 'shared-model');
      expect(created.activeOptionId, isNotNull);
      expect(created.didCreate, isTrue);

      var groups = await aliases.listGroups();
      var group = groupNamed(groups, 'shared-model');
      expect(group.activeId, created.activeOptionId);
      expect(group.options.map((o) => o.downstreamId).toSet(), {a.id, b.id});
      final activeOption = group.options.singleWhere((o) => o.isActive);
      expect(activeOption.id, created.activeOptionId);
      // Winner ordering matches FindDownstreamByOutputModel: created_at, then
      // id. The providers were created in the same second, so the id breaks
      // the tie — "ens-a" < "ens-b", regardless of insertion order.
      expect(activeOption.downstreamId, 'ens-a');
      expect(
        group.options.first.downstreamId,
        'ens-a',
        reason: 'winner is option_order 0',
      );

      // The winner must be stable across repeated reads, never flipping.
      for (var i = 0; i < 3; i++) {
        final rows = await service.list();
        final claimants =
            rows
                .where((d) => d.outputModelIds.contains('shared-model'))
                .toList()
              ..sort((x, y) {
                final byTime = x.createdAt.compareTo(y.createdAt);
                return byTime != 0 ? byTime : x.id.compareTo(y.id);
              });
        expect(claimants.first.id, 'ens-a');
      }

      // --- covered: idempotent, changes nothing ---
      final covered = await service.ensureModelAliasGroup(b.id, 'shared-model');
      expect(covered.status, 'covered');
      expect(covered.activeOptionId, isNull);
      expect(covered.addedDownstreamIds, isEmpty);
      group = groupNamed(await aliases.listGroups(), 'shared-model');
      expect(group.activeId, created.activeOptionId);
      expect(group.options, hasLength(2));

      // --- extended: a late claimant is appended inactive, winner unmoved ---
      final c = await provider('ens-c', 'C', []);
      await service.addModelId(c.id, 'shared-model');
      final extended = await service.ensureModelAliasGroup(
        c.id,
        'shared-model',
      );
      expect(extended.status, 'extended');
      expect(extended.didExtend, isTrue);
      expect(extended.addedDownstreamIds, [c.id]);
      expect(extended.activeOptionId, isNull);
      group = groupNamed(await aliases.listGroups(), 'shared-model');
      expect(group.activeId, created.activeOptionId);
      expect(group.options.map((o) => o.downstreamId).toSet(), {
        a.id,
        b.id,
        c.id,
      });
      expect(
        group.options.singleWhere((o) => o.downstreamId == c.id).isActive,
        isFalse,
      );
      // Re-running is harmless.
      expect(
        (await service.ensureModelAliasGroup(c.id, 'shared-model')).status,
        'covered',
      );

      // --- validation: missing model_id, unclaimed model, unknown provider ---
      final missing = await api.post(
        '/api/downstreams/${a.id}/models/alias-group',
        body: <String, dynamic>{},
      );
      expect(missing.statusCode, 400);
      expect(missing.body, contains('model_id is required'));
      final unclaimed = await api.post(
        '/api/downstreams/${b.id}/models/alias-group',
        body: {'model_id': 'solo-model'},
      );
      expect(unclaimed.statusCode, 400);
      expect(unclaimed.body, contains('does not list model'));
      final unknown = await api.post(
        '/api/downstreams/no-such-provider/models/alias-group',
        body: {'model_id': 'shared-model'},
      );
      expect(unknown.statusCode, 404);

      // --- a model literally named "alias-group" stays deletable ---
      // The POST route must not shadow DELETE /models/{model_id}.
      await service.addModelId(c.id, 'alias-group');
      final afterDelete = await service.removeModelId(c.id, 'alias-group');
      expect(afterDelete.outputModelIds, isNot(contains('alias-group')));
      // And ensure still works on such a model when several providers list it.
      await service.addModelId(a.id, 'alias-group');
      await service.addModelId(c.id, 'alias-group');
      final literal = await service.ensureModelAliasGroup(a.id, 'alias-group');
      expect(literal.status, 'created');
      expect(literal.group, 'alias-group');

      // --- no-enabled: only disabled claimants, no winner to keep ---
      final d = await provider('ens-d', 'D', ['dark-model']);
      final e = await provider('ens-e', 'E', ['dark-model']);
      await service.setEnabled(d.id, false);
      await service.setEnabled(e.id, false);
      final noEnabled = await service.ensureModelAliasGroup(d.id, 'dark-model');
      expect(noEnabled.status, 'no-enabled');
      expect(noEnabled.activeOptionId, isNull);
      expect(
        (await aliases.listGroups()).map((g) => g.inputModelId),
        isNot(contains('dark-model')),
      );

      // --- inert group heal: default mode with no active option ---
      final f = await provider('ens-f', 'F', ['inert-model']);
      await provider('ens-g', 'G', ['inert-model']);
      final inertCreated = await service.ensureModelAliasGroup(
        f.id,
        'inert-model',
      );
      expect(inertCreated.status, 'created');
      // Deactivate the sole active option through the per-option PUT; the
      // group is now skipped by routing entirely.
      final deactivating = await api.put(
        '/api/aliases/${inertCreated.activeOptionId}',
        body: {'is_active': false},
      );
      expect(deactivating.statusCode, 200);
      group = groupNamed(await aliases.listGroups(), 'inert-model');
      expect(group.activeId, isNull);
      final healed = await service.ensureModelAliasGroup(f.id, 'inert-model');
      expect(healed.status, 'extended');
      expect(healed.activeOptionId, isNotNull);
      expect(healed.addedDownstreamIds, isEmpty);
      group = groupNamed(await aliases.listGroups(), 'inert-model');
      expect(group.activeId, healed.activeOptionId);
      expect(
        group.options.singleWhere((o) => o.isActive).downstreamId,
        'ens-f',
        reason: 'healed at the provider that answers today',
      );

      // --- regex groups are deliberate user structure: left untouched ---
      // The endpoint requires the provider to literally list the model ID,
      // so the pattern itself must be a claimed model for the call to reach
      // the regex short-circuit. A pattern no provider claims is rejected
      // with 400 before any group lookup — asserted further down.
      const pattern = r'^gpt-regex-.*$';
      final h = await provider('ens-h', 'H', ['gpt-regex-a', pattern]);
      await provider('ens-i', 'I', ['gpt-regex-a', pattern]);
      final regexOption = await aliases.create(
        Alias(
          id: '',
          inputModelId: pattern,
          downstreamId: h.id,
          outputModelId: 'gpt-regex-a',
          isActive: true,
          isRegex: true,
          groupOrder: 0,
          createdAt: DateTime.now(),
        ),
      );
      addTearDown(() => aliases.delete(regexOption.id));
      final regexResult = await service.ensureModelAliasGroup(h.id, pattern);
      expect(regexResult.status, 'covered');
      expect(regexResult.activeOptionId, isNull);
      expect(regexResult.addedDownstreamIds, isEmpty);
      final regexGroup = groupNamed(await aliases.listGroups(), pattern);
      expect(regexGroup.options, hasLength(1));

      // A regex pattern that is not itself a claimed model never reaches the
      // group: the claim check rejects it, so the group stays untouched.
      final unclaimedPattern = await api.post(
        '/api/downstreams/${h.id}/models/alias-group',
        body: {'model_id': r'^gpt-never-claimed-.*$'},
      );
      expect(unclaimedPattern.statusCode, 400);
      expect(unclaimedPattern.body, contains('does not list model'));
    },
    skip: binary == null
        ? 'Set TRESOR_TEST_BINARY to a Tresor daemon binary to run this.'
        : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yaml/yaml.dart';
import 'package:tresor_one/services/local_mode_service.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late LocalModeService service;
  late Directory tempDir;

  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  setUp(() async {
    mockClient = MockHttpClient();
    tempDir = await Directory.systemTemp.createTemp('tresor_test_');
    service = LocalModeService(mockClient, installationDirectory: tempDir.path);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('initial config quotes YAML scalars without seeding routing data', () {
    const path = r'C:\Users\Test #1\Tresor\local.db';
    const password = 'secret: # "quoted"';
    final config =
        loadYaml(
              LocalModeService.initialConfig(
                port: 11510,
                adminPassword: password,
                databasePath: path,
              ),
            )
            as YamlMap;
    expect(config, {
      'bind_addr': '127.0.0.1:11510',
      'admin_password': password,
      'db_path': path,
    });
    verifyZeroInteractions(mockClient);
  });

  test('local execution platform policy accepts desktop only', () {
    for (final platform in ['windows', 'macos', 'linux']) {
      expect(
        () => LocalModeService.requireSupportedLocalPlatform(platform),
        returnsNormally,
      );
    }
    for (final platform in ['android', 'ios', 'fuchsia', 'unknown']) {
      expect(
        () => LocalModeService.requireSupportedLocalPlatform(platform),
        throwsA(
          isA<UnsupportedError>().having(
            (e) => e.message,
            'explanation',
            'Local mode is not supported on $platform.',
          ),
        ),
      );
    }
    verifyZeroInteractions(mockClient);
  });

  test(
    'pending startup excludes installs and other starts then releases guard',
    () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response('{"tag_name":"v0.11.0","assets":[]}', 200);
      });
      addTearDown(client.close);
      final binary = File(
        '${tempDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
      );
      await binary.writeAsBytes([7, 8, 9]);
      final svc = LocalModeService(client, installationDirectory: tempDir.path);
      final starting = expectLater(svc.start(), throwsException);
      try {
        final port = svc.port;
        final password = svc.adminPassword;
        await expectLater(
          svc.start(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'diagnostic',
              'Tresor startup is already in progress.',
            ),
          ),
        );
        final progress = <double>[];
        await expectLater(
          svc.download(
            onProgress: (v) {
              progress.add(v);
              return v;
            },
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'diagnostic',
              'Tresor is starting or running. Stop local mode before installing a release.',
            ),
          ),
        );
        for (var attempt = 0; attempt < 2; attempt++) {
          await expectLater(
            svc.stop(),
            throwsA(
              isA<StateError>().having(
                (e) => e.message,
                'stop diagnostic',
                'Tresor startup is in progress. Wait for it to finish before stopping local mode.',
              ),
            ),
          );
        }
        expect(svc.isRunning, isFalse);
        expect(svc.port, port);
        expect(svc.adminPassword, password);
        expect(await binary.readAsBytes(), [7, 8, 9]);
        expect(progress, isEmpty);
        expect(requests, isEmpty);
      } finally {
        await starting;
      }
      final config =
          loadYaml(
                await File('${tempDir.path}/tresor_local.yaml').readAsString(),
              )
              as YamlMap;
      expect(config.keys.toSet(), {'bind_addr', 'admin_password', 'db_path'});
      expect(config['bind_addr'], '127.0.0.1:${svc.port}');
      expect(config['admin_password'], svc.adminPassword);
      expect(config['db_path'], '${tempDir.path}/tresor_local.db');
      await svc.stop();
      await svc.stop();
      expect(svc.isRunning, isFalse);
      expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
        binary.uri,
        File('${tempDir.path}/tresor_local.yaml').uri,
      });
      await expectLater(svc.download(onProgress: (v) => v), throwsException);
      expect(requests, hasLength(1));
      expect(requests.last.path, '/repos/Ladbaby/Tresor/releases/latest');
      await binary.delete();
      await expectLater(
        svc.start(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'start guard recovered',
            contains('binary is not installed'),
          ),
        ),
      );
      expect(svc.isRunning, isFalse);
      expect(await tempDir.list().toList(), hasLength(1));
    },
  );

  test('start rejects pending install without mutating local state', () async {
    final gate = Completer<http.Response>();
    final entered = Completer<void>();
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      entered.complete();
      return gate.future;
    });
    addTearDown(client.close);
    final config = File('${tempDir.path}/tresor_local.yaml');
    await config.writeAsString('admin_password: preserve\n');
    final svc = LocalModeService(client, installationDirectory: tempDir.path);
    final install = svc.download(onProgress: (v) => v);
    final installFailure = expectLater(install, throwsException);
    try {
      await entered.future;
      await expectLater(
        svc.start(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'diagnostic',
            'A Tresor installation is in progress. Wait for it to finish before starting local mode.',
          ),
        ),
      );
      expect(svc.port, isNull);
      expect(svc.adminPassword, isNull);
      expect(svc.isRunning, isFalse);
      expect(await config.readAsString(), 'admin_password: preserve\n');
      expect(requests, hasLength(1));
    } finally {
      gate.complete(http.Response('failed', 503));
      await installFailure;
    }
    await expectLater(
      svc.start(),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'guard recovered',
          contains('binary is not installed'),
        ),
      ),
    );
    expect(requests, hasLength(1));
    expect(await config.readAsString(), 'admin_password: preserve\n');
    expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
      config.uri,
    });
  });

  for (final existingConfig in [false, true]) {
    test(
      'missing binary start preserves state and config: $existingConfig',
      () async {
        final config = File('${tempDir.path}/tresor_local.yaml');
        const contents =
            'bind_addr: localhost:11510\nadmin_password: keep-me\n';
        if (existingConfig) await config.writeAsString(contents);
        await File('${tempDir.path}/tresor.version').writeAsString('v0.11.0');
        for (var attempt = 0; attempt < 2; attempt++) {
          await expectLater(
            service.start(),
            throwsA(
              isA<StateError>().having(
                (e) => e.message,
                'diagnostic',
                'Tresor binary is not installed. Install a compatible release before starting local mode.',
              ),
            ),
          );
          expect(service.isRunning, isFalse);
          expect(service.port, isNull);
          expect(service.adminPassword, isNull);
          expect(service.processOutputText, isEmpty);
          expect(await config.exists(), existingConfig);
          if (existingConfig) expect(await config.readAsString(), contents);
          expect(await service.getInstalledVersion(), 'v0.11.0');
        }
        expect((await tempDir.list().toList()).length, existingConfig ? 2 : 1);
        verifyZeroInteractions(mockClient);
      },
    );
  }

  test(
    'latest lookup validates metadata without touching installation',
    () async {
      final directory = Directory('${tempDir.path}/untouched');
      Object? response;
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response(jsonEncode(response), 200);
      });
      addTearDown(client.close);
      final svc = LocalModeService(
        client,
        installationDirectory: directory.path,
      );
      final malformed = <Object?>[
        null,
        [],
        'invalid',
        {},
        for (final tag in [
          null,
          7,
          false,
          {},
          [],
          '',
          ' ',
          ' v0.11.0',
          'v0.11.0\n',
        ])
          {'tag_name': tag},
      ];
      for (final envelope in malformed) {
        response = envelope;
        await expectLater(svc.getLatestVersion(), throwsFormatException);
      }
      for (final tag in ['v0.11.0', 'v0.11.0-rc.3']) {
        response = {'tag_name': tag};
        expect(await svc.getLatestVersion(), tag);
      }
      expect(requests, hasLength(malformed.length + 2));
      expect(
        requests.every(
          (u) => u.path == '/repos/Ladbaby/Tresor/releases/latest',
        ),
        isTrue,
      );
      expect(await directory.exists(), isFalse);
    },
  );

  test('invalid requested tags reject before filesystem and HTTP', () async {
    final directory = Directory('${tempDir.path}/not-created');
    final svc = LocalModeService(
      mockClient,
      installationDirectory: directory.path,
    );
    final progress = <double>[];
    for (final tag in [
      '',
      '0.11.0',
      ' v0.11.0',
      'v0.11.0 ',
      'v0.11',
      'v0.11.0-rc',
      'v0.11.0-rc.x',
      'v0.11.0/extra',
      'v0.11.0?query=1',
      'v0.11.0#fragment',
      '../latest',
      'v0.11.0\n',
    ]) {
      await expectLater(
        svc.download(
          version: tag,
          onProgress: (v) {
            progress.add(v);
            return v;
          },
        ),
        throwsArgumentError,
      );
      expect(await directory.exists(), isFalse);
    }
    expect(progress, isEmpty);
    verifyZeroInteractions(mockClient);
    when(() => mockClient.get(any())).thenAnswer(
      (_) async =>
          http.Response('{"tag_name":"v0.11.0-rc.3","assets":[]}', 200),
    );
    await expectLater(
      svc.download(version: 'v0.11.0-rc.3', onProgress: (v) => v),
      throwsException,
    );
    verify(
      () => mockClient.get(
        Uri.parse(
          'https://api.github.com/repos/Ladbaby/Tresor/releases/tags/v0.11.0-rc.3',
        ),
      ),
    ).called(1);
    expect(await directory.exists(), isTrue);
  });

  test(
    'binary check initializes missing installation directory without HTTP',
    () async {
      final directory = Directory('${tempDir.path}/new-install');
      final svc = LocalModeService(
        mockClient,
        installationDirectory: directory.path,
      );
      expect(await directory.exists(), isFalse);
      expect(await svc.checkBinaryExists(), isFalse);
      expect(await directory.exists(), isTrue);
      expect(svc.tresorDir, directory.path);
      expect(
        File(svc.binaryPath!).uri,
        File(
          '${directory.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
        ).uri,
      );
      expect(await directory.list().toList(), isEmpty);
      verifyZeroInteractions(mockClient);
    },
  );

  test(
    'new service detects existing binary and subsequent removal without HTTP',
    () async {
      final binary = File(
        '${tempDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
      );
      await binary.writeAsBytes([7, 8, 9]);
      await File('${tempDir.path}/tresor.version').writeAsString('v0.11.0');
      final svc = LocalModeService(
        mockClient,
        installationDirectory: tempDir.path,
      );
      expect(await svc.checkBinaryExists(), isTrue);
      expect(await binary.readAsBytes(), [7, 8, 9]);
      await binary.delete();
      expect(await svc.checkBinaryExists(), isFalse);
      expect(await svc.getInstalledVersion(), 'v0.11.0');
      verifyZeroInteractions(mockClient);
    },
  );

  test(
    'malformed release envelopes preserve installation and permit retry',
    () async {
      final binary = File(
        '${tempDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
      );
      final sidecar = File('${tempDir.path}/tresor.version');
      await binary.writeAsBytes([1, 2, 3]);
      await sidecar.writeAsString('v0.10.4');
      final malformed = <Object?>[
        null,
        [],
        'bad',
        {'assets': []},
        for (final tag in [null, 7, false, {}, [], '', ' ', ' v0.11.0'])
          {'tag_name': tag, 'assets': []},
        for (final assets in [null, 7, false, {}, 'bad'])
          {'tag_name': 'v0.11.0', 'assets': assets},
        {'tag_name': 'v0.11.0'},
      ];
      Object? response;
      final requests = <Uri>[];
      final progress = <double>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response(jsonEncode(response), 200);
      });
      addTearDown(client.close);
      final svc = LocalModeService(client, installationDirectory: tempDir.path);
      for (final envelope in malformed) {
        response = envelope;
        await expectLater(
          svc.download(
            onProgress: (v) {
              progress.add(v);
              return v;
            },
          ),
          throwsFormatException,
        );
        expect(await binary.readAsBytes(), [1, 2, 3]);
        expect(await sidecar.readAsString(), 'v0.10.4');
      }
      response = {'tag_name': 'v0.11.0', 'assets': []};
      await expectLater(
        svc.download(onProgress: (v) => v),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'valid empty-catalog feedback',
            contains('no supported asset'),
          ),
        ),
      );
      expect(requests, hasLength(malformed.length + 1));
      expect(
        requests.every(
          (u) => u.path == '/repos/Ladbaby/Tresor/releases/latest',
        ),
        isTrue,
      );
      expect(progress, isEmpty);
      expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
        binary.uri,
        sidecar.uri,
      });
    },
  );

  for (final requested in ['v0.11.0', 'v0.11.0-rc.3']) {
    test('explicit release rejects mismatched metadata: $requested', () async {
      final reported = requested == 'v0.11.0' ? 'v0.11.0-rc.3' : 'v0.11.0';
      final binary = File(
        '${tempDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
      );
      final sidecar = File('${tempDir.path}/tresor.version');
      await binary.writeAsBytes([1, 2, 3]);
      await sidecar.writeAsString('v0.10.4');
      final platform = Platform.isWindows
          ? 'windows'
          : Platform.isMacOS
          ? 'darwin'
          : 'linux';
      final requests = <Uri>[];
      final progress = <double>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response(
          jsonEncode({
            'tag_name': reported,
            'assets': [
              for (final arch in ['amd64', 'arm64'])
                {
                  'name': Platform.isWindows
                      ? 'tresor-windows-$arch.exe'
                      : 'tresor-$platform-$arch-$reported.gz',
                  'browser_download_url': 'https://downloads.test/candidate',
                },
            ],
          }),
          200,
        );
      });
      addTearDown(client.close);
      final svc = LocalModeService(client, installationDirectory: tempDir.path);
      await expectLater(
        svc.download(
          version: requested,
          onProgress: (v) {
            progress.add(v);
            return v;
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Requested release $requested but received metadata for $reported.',
          ),
        ),
      );
      expect(requests, hasLength(1));
      expect(
        requests.single.path,
        '/repos/Ladbaby/Tresor/releases/tags/$requested',
      );
      expect(progress, isEmpty);
      expect(await binary.readAsBytes(), [1, 2, 3]);
      expect(await sidecar.readAsString(), 'v0.10.4');
      expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
        binary.uri,
        sidecar.uri,
      });
    });
  }

  for (final fails in [false, true]) {
    test(
      'overlapping install rejects and guard recovers fails=$fails',
      () async {
        final gate = Completer<http.Response>();
        final entered = Completer<void>();
        final requests = <Uri>[];
        final platform = Platform.isWindows
            ? 'windows'
            : Platform.isMacOS
            ? 'darwin'
            : 'linux';
        final client = MockClient((request) async {
          requests.add(request.url);
          if (requests.length == 1) {
            entered.complete();
            return gate.future;
          }
          if (request.url.host == 'downloads.test') {
            return http.Response.bytes(
              Platform.isWindows
                  ? [77, 90, 7]
                  : GZipEncoder().encode([77, 90, 7])!,
              200,
            );
          }
          return http.Response('{"tag_name":"v0.11.0","assets":[]}', 200);
        });
        addTearDown(client.close);
        final svc = LocalModeService(
          client,
          installationDirectory: tempDir.path,
        );
        final first = svc.download(onProgress: (v) => v);
        await entered.future;
        final overlapProgress = <double>[];
        await expectLater(
          svc.download(
            version: 'v0.10.4',
            onProgress: (v) {
              overlapProgress.add(v);
              return v;
            },
          ),
          throwsStateError,
        );
        expect(requests, hasLength(1));
        expect(overlapProgress, isEmpty);
        expect(await tempDir.list().toList(), isEmpty);
        gate.complete(
          http.Response(
            jsonEncode({
              'tag_name': 'v0.11.0',
              'assets': [
                for (final arch in ['amd64', 'arm64'])
                  {
                    'name': Platform.isWindows
                        ? 'tresor-windows-$arch.exe'
                        : 'tresor-$platform-$arch-v0.11.0.gz',
                    'browser_download_url': 'https://downloads.test/candidate',
                  },
              ],
            }),
            fails ? 503 : 200,
          ),
        );
        if (fails) {
          await expectLater(first, throwsException);
        } else {
          await first;
          expect(await svc.getInstalledVersion(), 'v0.11.0');
        }
        final beforeRetry = requests.length;
        await expectLater(
          svc.download(version: 'v0.11.0', onProgress: (v) => v),
          throwsException,
        );
        expect(requests, hasLength(beforeRetry + 1));
        expect(
          requests.last.path,
          '/repos/Ladbaby/Tresor/releases/tags/v0.11.0',
        );
      },
    );
  }

  for (final includeExpected in [false, true]) {
    for (final expectedFirst in [false, true]) {
      test(
        'ZIP requires exact daemon entry expected=$includeExpected first=$expectedFirst',
        () async {
          final binary = File('${tempDir.path}/tresor.exe');
          final sidecar = File('${tempDir.path}/tresor.version');
          await binary.writeAsBytes([1, 2, 3]);
          await sidecar.writeAsString('v0.10.4');
          final expected = ArchiveFile('tresor-windows-amd64.exe', 3, [
            7,
            8,
            9,
          ]);
          final distractors = [
            ArchiveFile('helper.exe', 1, [4]),
            ArchiveFile('nested/tresor-windows-amd64.exe', 1, [5]),
            ArchiveFile('tresor-windows-arm64.exe', 1, [6]),
          ];
          final archive = Archive();
          for (final file in [
            if (includeExpected && expectedFirst) expected,
            ...distractors,
            if (includeExpected && !expectedFirst) expected,
          ]) {
            archive.addFile(file);
          }
          final requests = <Uri>[];
          final client = MockClient((request) async {
            requests.add(request.url);
            if (request.url.host == 'downloads.test') {
              return http.Response.bytes(ZipEncoder().encode(archive)!, 200);
            }
            return http.Response(
              jsonEncode({
                'tag_name': 'v0.11.0',
                'assets': [
                  {
                    'name': 'tresor-windows-amd64-v0.11.0.zip',
                    'browser_download_url': 'https://downloads.test/archive',
                  },
                ],
              }),
              200,
            );
          });
          addTearDown(client.close);
          final svc = LocalModeService(
            client,
            installationDirectory: tempDir.path,
          );
          final result = svc.download(version: 'v0.11.0', onProgress: (v) => v);
          if (includeExpected) {
            await result;
            expect(await binary.readAsBytes(), [7, 8, 9]);
            expect(await sidecar.readAsString(), 'v0.11.0');
          } else {
            await expectLater(result, throwsFormatException);
            expect(await binary.readAsBytes(), [1, 2, 3]);
            expect(await sidecar.readAsString(), 'v0.10.4');
          }
          expect(requests, hasLength(2));
          expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
            binary.uri,
            sidecar.uri,
          });
        },
        skip: !Platform.isWindows,
      );
    }
  }

  for (final tag in ['v0.11.0', 'v0.11.0-rc.3']) {
    for (final archiveOnly in [false, true]) {
      for (final freshLatest in [false, true]) {
        test(
          'install persists exact tag and preserves user files: $tag archive=$archiveOnly freshLatest=$freshLatest',
          () async {
            final installDir = freshLatest
                ? Directory('${tempDir.path}/fresh')
                : tempDir;
            final binary = File(
              '${installDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
            );
            final sidecar = File('${installDir.path}/tresor.version');
            final config = File('${tempDir.path}/tresor_local.yaml');
            final database = File('${tempDir.path}/tresor_local.db');
            if (!freshLatest) {
              await binary.writeAsBytes([1, 2, 3]);
              await sidecar.writeAsString('v0.10.4');
            } else {
              expect(await installDir.exists(), isFalse);
            }
            await config.writeAsString('user configuration');
            await database.writeAsBytes([9, 8, 7]);
            final candidate = [77, 90, 10, 20, 30];
            final platform = Platform.isWindows
                ? 'windows'
                : Platform.isMacOS
                ? 'darwin'
                : 'linux';
            final requests = <Uri>[];
            final progress = <double>[];
            final client = MockClient((request) async {
              requests.add(request.url);
              if (request.url.host == 'downloads.test') {
                if (freshLatest) {
                  expect(await binary.exists(), isFalse);
                  expect(await sidecar.exists(), isFalse);
                  expect(await installDir.exists(), isTrue);
                } else {
                  expect(await binary.readAsBytes(), [1, 2, 3]);
                  expect(await sidecar.readAsString(), 'v0.10.4');
                }
                final bytes = Platform.isWindows
                    ? archiveOnly
                          ? ZipEncoder().encode(
                              Archive()..addFile(
                                ArchiveFile(
                                  'tresor-windows-amd64.exe',
                                  candidate.length,
                                  candidate,
                                ),
                              ),
                            )
                          : candidate
                    : GZipEncoder().encode(candidate);
                return http.Response.bytes(bytes!, 200);
              }
              return http.Response(
                jsonEncode({
                  'tag_name': tag,
                  'assets': [
                    for (final arch in ['amd64', 'arm64']) ...[
                      {
                        'name':
                            'tresor-$platform-$arch-$tag.${Platform.isWindows ? "zip" : "gz"}',
                        'browser_download_url':
                            'https://downloads.test/archive-$arch',
                      },
                      if (Platform.isWindows && !archiveOnly)
                        {
                          'name': 'tresor-windows-$arch.exe',
                          'browser_download_url':
                              'https://downloads.test/raw-$arch',
                        },
                    ],
                  ],
                }),
                200,
              );
            });
            addTearDown(client.close);
            final svc = LocalModeService(
              client,
              installationDirectory: installDir.path,
            );
            final result = await svc.download(
              version: freshLatest ? null : tag,
              onProgress: (v) {
                progress.add(v);
                return v;
              },
            );
            expect(File(result).uri, binary.uri);
            expect(await binary.readAsBytes(), candidate);
            expect(await svc.getInstalledVersion(), tag);
            expect(await sidecar.readAsString(), tag);
            expect(await config.readAsString(), 'user configuration');
            expect(await database.readAsBytes(), [9, 8, 7]);
            if (!freshLatest) {
              final backups = await installDir
                  .list()
                  .where(
                    (entry) =>
                        entry is Directory && entry.path.contains('backup-'),
                  )
                  .toList();
              expect(backups, hasLength(1));
              expect(
                await File(
                  '${backups.single.path}/tresor_local.yaml',
                ).readAsString(),
                'user configuration',
              );
              expect(
                await File(
                  '${backups.single.path}/tresor_local.db',
                ).readAsBytes(),
                [9, 8, 7],
              );
            }
            expect(requests, hasLength(2));
            expect(
              requests.first.path,
              freshLatest
                  ? '/repos/Ladbaby/Tresor/releases/latest'
                  : '/repos/Ladbaby/Tresor/releases/tags/$tag',
            );
            expect(
              requests.last.path,
              startsWith(
                Platform.isWindows && !archiveOnly ? '/raw-' : '/archive-',
              ),
            );
            expect(progress, [0.01, 1.0]);
            expect(
              (await installDir.list().toList())
                  .where((f) => !f.path.contains('backup-'))
                  .map((f) => f.uri)
                  .toSet(),
              {
                binary.uri,
                sidecar.uri,
                if (!freshLatest) config.uri,
                if (!freshLatest) database.uri,
              },
            );
          },
        );
      }
    }
  }

  for (final failure in [
    'metadata',
    'missing',
    'download',
    'extraction',
    'empty',
  ]) {
    test(
      'failed candidate preparation preserves installation: $failure',
      () async {
        final binary = File(
          '${tempDir.path}/${Platform.isWindows ? "tresor.exe" : "tresor"}',
        );
        final sidecar = File('${tempDir.path}/tresor.version');
        await binary.writeAsBytes([1, 2, 3]);
        await sidecar.writeAsString('v0.10.4');
        final requests = <Uri>[];
        final client = MockClient((request) async {
          requests.add(request.url);
          if (request.url.host == 'downloads.test') {
            expect(await binary.readAsBytes(), [1, 2, 3]);
            expect(await sidecar.readAsString(), 'v0.10.4');
            return http.Response(
              failure == 'empty' ? '' : 'invalid archive',
              failure == 'download' ? 503 : 200,
            );
          }
          final platform = Platform.isWindows
              ? 'windows'
              : Platform.isMacOS
              ? 'darwin'
              : 'linux';
          final assets = failure == 'missing'
              ? []
              : [
                  for (final arch in ['amd64', 'arm64'])
                    {
                      'name': failure == 'empty' && Platform.isWindows
                          ? 'tresor-windows-$arch.exe'
                          : 'tresor-$platform-$arch-v0.11.0.${Platform.isWindows ? "zip" : "gz"}',
                      'browser_download_url':
                          'https://downloads.test/candidate',
                    },
                ];
          return http.Response(
            jsonEncode({'tag_name': 'v0.11.0', 'assets': assets}),
            failure == 'metadata' ? 503 : 200,
          );
        });
        addTearDown(client.close);
        final svc = LocalModeService(
          client,
          installationDirectory: tempDir.path,
        );
        await expectLater(
          svc.download(onProgress: (v) => v),
          throwsA(anything),
        );
        expect(await binary.readAsBytes(), [1, 2, 3]);
        expect(await sidecar.readAsString(), 'v0.10.4');
        expect(
          requests,
          hasLength(failure == 'metadata' || failure == 'missing' ? 1 : 2),
        );
        expect((await tempDir.list().toList()).map((f) => f.uri).toSet(), {
          binary.uri,
          sidecar.uri,
        });
      },
    );
  }

  group('portFromConfig', () {
    test('reads the port from a generated config', () {
      final yaml = LocalModeService.initialConfig(
        port: 11512,
        adminPassword: 'pw',
        databasePath: '/tmp/x.db',
      );
      expect(LocalModeService.portFromConfig(yaml), 11512);
    });

    test('reads a port from a daemon-written config', () {
      const yaml =
          'bind_addr: 127.0.0.1:11510\n'
          'db_path: "/x/tresor_local.db"\n'
          'proxy_api_keys:\n  - sk-1\n';
      expect(LocalModeService.portFromConfig(yaml), 11510);
    });

    test('returns null when the port cannot be read', () {
      expect(LocalModeService.portFromConfig('db_path: /x.db\n'), isNull);
      expect(LocalModeService.portFromConfig(''), isNull);
    });
  });

  group('desktop release asset selection', () {
    Map<String, dynamic> asset(String name) => {
      'name': name,
      'browser_download_url': 'https://downloads.test/$name',
    };
    for (final tag in ['v0.11.0', 'v0.11.0-rc.3']) {
      test('Windows prefers raw exe in either order: $tag', () {
        final exe = asset('tresor-windows-amd64.exe');
        final zip = asset('tresor-windows-amd64-$tag.zip');
        for (final assets in [
          [zip, exe],
          [exe, zip],
        ]) {
          expect(
            LocalModeService.selectDesktopReleaseAsset(
              assets,
              platform: 'windows',
              arch: 'amd64',
              tag: tag,
            ),
            same(exe),
          );
        }
        expect(
          LocalModeService.selectDesktopReleaseAsset(
            [zip],
            platform: 'windows',
            arch: 'amd64',
            tag: tag,
          ),
          same(zip),
        );
      });
      for (final platform in ['linux', 'darwin']) {
        for (final arch in ['amd64', 'arm64']) {
          test('selects exact $platform $arch gzip: $tag', () {
            final expected = asset('tresor-$platform-$arch-$tag.gz');
            final distractors = [
              asset('prefix-tresor-$platform-$arch-$tag.gz'),
              asset('tresor-$platform-$arch-extra-$tag.gz'),
              asset('tresor-$platform-$arch-$tag.gz.sha256'),
              asset('tresor-$platform-$arch-v0.9.0.gz'),
              asset('tresor-$platform-other-$tag.gz'),
            ];
            for (final assets in [
              [...distractors, expected],
              [expected, ...distractors.reversed],
            ]) {
              expect(
                LocalModeService.selectDesktopReleaseAsset(
                  assets,
                  platform: platform,
                  arch: arch,
                  tag: tag,
                ),
                same(expected),
              );
            }
            expect(
              LocalModeService.selectDesktopReleaseAsset(
                distractors,
                platform: platform,
                arch: arch,
                tag: tag,
              ),
              isNull,
            );
          });
        }
      }
    }
    test('rejects ambiguous duplicates and ignores unusable assets', () {
      final exe = asset('tresor-windows-amd64.exe');
      expect(
        () => LocalModeService.selectDesktopReleaseAsset(
          [exe, Map<String, dynamic>.from(exe)],
          platform: 'windows',
          arch: 'amd64',
          tag: 'v0.11.0',
        ),
        throwsFormatException,
      );
      expect(
        LocalModeService.selectDesktopReleaseAsset(
          [
            null,
            'bad',
            {'name': 'tresor-windows-amd64.exe'},
          ],
          platform: 'windows',
          arch: 'amd64',
          tag: 'v0.11.0',
        ),
        isNull,
      );
      expect(
        LocalModeService.selectDesktopReleaseAsset(
          [asset('tresor-android-arm64-v8-v0.11.0.gz')],
          platform: 'android',
          arch: 'arm64-v8',
          tag: 'v0.11.0',
        ),
        isNull,
      );
    });
  });

  for (final version in [null, 'v0.11.0-rc.3']) {
    for (final empty in [false, true]) {
      test(
        'missing-platform diagnostic version=$version empty=$empty',
        () async {
          final requests = <Uri>[];
          final tag = version ?? 'v0.11.0';
          final client = MockClient((request) async {
            requests.add(request.url);
            return http.Response(
              jsonEncode({
                'tag_name': tag,
                'assets': empty
                    ? []
                    : [
                        null,
                        'malformed',
                        {'name': 7},
                        {'name': 'z-other-platform.gz'},
                        {'name': 'a-other-platform.gz'},
                        {'name': 'z-other-platform.gz'},
                      ],
              }),
              200,
            );
          });
          addTearDown(client.close);
          final svc = LocalModeService(
            client,
            installationDirectory: tempDir.path,
          );
          final progress = <double>[];
          await expectLater(
            svc.download(
              onProgress: (value) {
                progress.add(value);
                return value;
              },
              version: version,
            ),
            throwsA(
              isA<Exception>().having(
                (e) => e.toString(),
                'diagnostic',
                allOf(
                  contains('Release $tag has no supported asset for '),
                  contains('Releases may include only selected platforms'),
                  contains('choose an explicit release version'),
                  contains(
                    empty
                        ? 'Available: none'
                        : 'Available: a-other-platform.gz, z-other-platform.gz',
                  ),
                ),
              ),
            ),
          );
          expect(requests, hasLength(1));
          expect(
            requests.single.path,
            version == null
                ? '/repos/Ladbaby/Tresor/releases/latest'
                : '/repos/Ladbaby/Tresor/releases/tags/$version',
          );
          expect(progress, isEmpty);
        },
      );
    }
  }

  group('getLatestVersion', () {
    test('returns tag_name from GitHub latest release', () async {
      when(() => mockClient.get(any())).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'tag_name': 'v0.5.0',
            'name': 'Tresor 0.5.0',
            'assets': [],
          }),
          200,
        ),
      );

      final version = await service.getLatestVersion();

      expect(version, 'v0.5.0');
      verify(() => mockClient.get(any())).called(1);
    });

    test('throws when GitHub responds with non-200', () async {
      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => http.Response('rate limited', 403));

      expect(
        () => service.getLatestVersion(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Failed to fetch latest version'),
          ),
        ),
      );
    });

    test('throws when tag_name is missing', () async {
      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => http.Response(jsonEncode({'assets': []}), 200));

      expect(
        () => service.getLatestVersion(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('tag_name'),
          ),
        ),
      );
    });
  });

  group('getInstalledVersion', () {
    test('returns null when no HTTP requests are needed', () async {
      // No HTTP interaction expected — this method is purely a file
      // read. Returning null when no binary has ever been installed is
      // the documented contract.
      final version = await service.getInstalledVersion();
      expect(version, isNull);
      verifyNever(() => mockClient.get(any()));
    });
  });

  group('download(version: ...)', () {
    test('requests the /tags/vX.Y.Z endpoint when version is supplied', () async {
      // Drive the full download via a [MockClient] so we can capture
      // every URL the service hits and assert on the metadata GET.
      // The asset download itself returns 404 because we don't ship a
      // real archive; we only care about the first GET (the one to
      // /tags/vX.Y.Z).
      final seenUrls = <Uri>[];
      final mockHttp = MockClient((request) async {
        seenUrls.add(request.url);
        // Only the metadata GET should succeed; everything else 404s
        // so the test terminates quickly without needing real assets.
        if (request.url.path.endsWith('/tags/v0.4.5')) {
          return http.Response(
            jsonEncode({'tag_name': 'v0.4.5', 'assets': []}),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final svc = LocalModeService(
        mockHttp,
        installationDirectory: tempDir.path,
      );

      try {
        await svc.download(onProgress: (_) => 0.0, version: 'v0.4.5');
      } catch (_) {
        // Expected — the asset download returns 404.
      }

      expect(
        seenUrls.any((u) => u.path.endsWith('/tags/v0.4.5')),
        isTrue,
        reason:
            'Expected /tags/v0.4.5 URL but the service only requested: $seenUrls',
      );
    });

    test('requests /releases/latest when version is null', () async {
      final seenUrls = <Uri>[];
      final mockHttp = MockClient((request) async {
        seenUrls.add(request.url);
        if (request.url.path.endsWith('/releases/latest')) {
          return http.Response(
            jsonEncode({'tag_name': 'v0.5.0', 'assets': []}),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final svc = LocalModeService(
        mockHttp,
        installationDirectory: tempDir.path,
      );

      try {
        await svc.download(onProgress: (_) => 0.0);
      } catch (_) {
        // Expected.
      }

      expect(
        seenUrls.any((u) => u.path.endsWith('/releases/latest')),
        isTrue,
        reason:
            'Expected /releases/latest URL but the service only requested: $seenUrls',
      );
    });
  });

  group('MockClient integration', () {
    test('getLatestVersion parses the latest release end-to-end', () async {
      final mockHttp = MockClient((request) async {
        expect(
          request.url.path,
          endsWith('/repos/Ladbaby/Tresor/releases/latest'),
        );
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.2.3',
            'name': 'Release 1.2.3',
            'assets': [],
          }),
          200,
        );
      });
      final svc = LocalModeService(
        mockHttp,
        installationDirectory: tempDir.path,
      );

      expect(await svc.getLatestVersion(), 'v1.2.3');
    });
  });

  group('binary delete retry', () {
    test('succeeds on the first attempt when delete works', () async {
      final stub = File('${tempDir.path}/tresor.exe');
      await stub.writeAsBytes([0x00, 0x01, 0x02]);

      await service.deleteWithRetry(
        stub,
        attempts: 3,
        initialDelay: const Duration(milliseconds: 1),
      );

      expect(await stub.exists(), isFalse);
    });

    test('rethrows after exhausting all attempts', () async {
      // Point at a path inside a directory that doesn't exist. The
      // OS will throw a FileSystemException on every delete attempt,
      // exhausting the retry budget. The helper must surface the error
      // (rather than swallow it) so the UI can show the real cause.
      final missing = File('${tempDir.path}/nope/missing.exe');
      expect(
        () => service.deleteWithRetry(
          missing,
          attempts: 2,
          initialDelay: const Duration(milliseconds: 1),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('on Windows, falls back to renaming the locked file when direct '
        'delete keeps failing', () async {
      // The rename fallback is a Windows-specific escape hatch that
      // only works when the file is opened with FILE_SHARE_DELETE
      // (which is what Tresor.exe uses by default when Windows loads
      // it as a process). Simulating that condition from a Dart test
      // is unreliable because Dart's [File.open] opens without
      // FILE_SHARE_DELETE — so this test simply verifies the helper
      // doesn't hang or deadlock on Windows when delete keeps failing
      // and surfaces a useful error instead.
      if (!Platform.isWindows) return;

      final target = File('${tempDir.path}/locked.exe');
      await target.writeAsBytes([0x00]);

      final raf = await target.open(mode: FileMode.read);
      addTearDown(() async {
        try {
          await raf.close();
        } catch (_) {}
      });

      // Helper must throw (because the file is genuinely locked by a
      // handle that doesn't share delete) rather than hang or
      // swallow the error silently.
      await expectLater(
        () => service.deleteWithRetry(
          target,
          attempts: 3,
          initialDelay: const Duration(milliseconds: 5),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}

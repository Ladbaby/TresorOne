import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:gzip/gzip.dart';
import 'package:http/http.dart' as http;

import '../core/app_data_dir.dart';
import '../core/constants.dart';

/// Manages local Tresor daemon: download, start, stop, status.
class LocalModeService {
  final http.Client _client;

  LocalModeService(this._client, {String? installationDirectory})
    : _tresorDir = installationDirectory;

  /// Tresor installation directory: TresorOne executable dir / Tresor/
  String? _tresorDir;
  String? get tresorDir => _tresorDir;

  /// Returns the Tresor directory path, creating it if needed.
  Future<String> _ensureTresorDir() async {
    _tresorDir ??= tresorAppDataDir().path;
    final dir = Directory(_tresorDir!);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return _tresorDir!;
  }

  String? get _binaryPath {
    final dir = _tresorDir ?? '';
    return Platform.isWindows ? '$dir/tresor.exe' : '$dir/tresor';
  }

  /// Path to the sidecar file that records the version of the currently
  /// installed Tresor binary. Written by [download] after a successful
  /// install, read by [getInstalledVersion]. Created on demand by
  /// [_ensureTresorDir] so callers don't have to worry about the
  /// directory existing.
  String get _versionFilePath {
    final dir = _tresorDir ?? '';
    return '$dir/tresor.version';
  }

  Process? _process;
  bool _processRunning = false;
  int? _port;
  String? _adminPassword;
  final List<int> _processOutput = [];

  /// Cap on captured process output (bytes).
  static const _maxOutputBytes = 10000;

  bool get isRunning => _processRunning;
  String? get binaryPath => _binaryPath;
  int? get port => _port;
  String? get adminPassword => _adminPassword;

  /// Returns captured process output for debugging.
  String get processOutputText =>
      _processOutput.isNotEmpty ? String.fromCharCodes(_processOutput) : '';

  /// Check if the binary has been downloaded.
  Future<bool> checkBinaryExists() async {
    await _ensureTresorDir();
    return File(_binaryPath!).exists();
  }

  bool _isDownloading = false;

  /// Download the Tresor binary for the current platform.
  ///
  /// If [version] is null (default) the latest release is installed.
  /// Otherwise [version] must be a tag like `v1.2.3` (the `v` prefix is
  /// required — GitHub returns 404 without it) and that exact release is
  /// fetched. The candidate is downloaded and extracted in an isolated
  /// staging directory before the existing binary is replaced.
  /// Overlapping calls on this instance reject instead of racing installs.
  Future<String> download({
    required double Function(double) onProgress,
    String? version,
  }) async {
    requireSupportedLocalPlatform(Platform.operatingSystem);
    if (version != null &&
        !RegExp(r'^v\d+\.\d+\.\d+(?:-rc\.\d+)?$').hasMatch(version)) {
      throw ArgumentError.value(
        version,
        'version',
        'Use a release tag such as v0.12.0 or v0.12.0-rc.3.',
      );
    }
    if (_isStarting || isRunning) {
      throw StateError(
        'Tresor is starting or running. Stop local mode before installing a release.',
      );
    }
    if (_isDownloading) {
      throw StateError('A Tresor installation is already in progress.');
    }
    _isDownloading = true;
    try {
      return await _download(onProgress: onProgress, version: version);
    } finally {
      _isDownloading = false;
    }
  }

  Future<String> _download({
    required double Function(double) onProgress,
    String? version,
  }) async {
    final tresorDir = await _ensureTresorDir();
    final binaryName = Platform.isWindows ? 'tresor.exe' : 'tresor';
    final targetPath = '$tresorDir/$binaryName';

    // Find the correct download URL via GitHub API
    final platform = _platformName();
    final arch = Platform.isWindows ? 'amd64' : await _unixArch();
    final assetPattern = '$platform-$arch';
    final apiUrl = version == null
        ? Uri.parse('${Constants.githubReleasesApi}/latest')
        : Uri.parse('${Constants.githubReleasesApi}/tags/$version');
    final releaseResp = await _client.get(apiUrl);

    if (releaseResp.statusCode != 200) {
      throw Exception(
        version == null
            ? 'Failed to fetch latest release: HTTP ${releaseResp.statusCode}'
            : 'Failed to fetch release $version: HTTP ${releaseResp.statusCode}',
      );
    }

    // Parse the release JSON to find the matching asset
    final release = jsonDecode(releaseResp.body);
    if (release is! Map<String, dynamic>) {
      throw const FormatException('Release metadata must be an object');
    }
    final tag = release['tag_name'];
    if (tag is! String || tag.trim().isEmpty || tag != tag.trim()) {
      throw const FormatException(
        'Release tag_name must be a nonempty string without surrounding whitespace',
      );
    }
    final assetsList = release['assets'];
    if (assetsList is! List<dynamic>) {
      throw const FormatException('Release assets must be a list');
    }
    if (version != null && tag != version) {
      throw FormatException(
        'Requested release $version but received metadata for $tag.',
      );
    }
    final selected = selectDesktopReleaseAsset(
      assetsList,
      platform: platform,
      arch: arch,
      tag: tag,
    );
    final downloadUrl = selected?['browser_download_url'] as String?;
    final assetName = selected?['name'] as String?;

    if (downloadUrl == null) {
      final availableAssets =
          assetsList
              .whereType<Map<String, dynamic>>()
              .map((a) => a['name'])
              .whereType<String>()
              .toSet()
              .toList()
            ..sort();
      throw Exception(
        'Release $tag has no supported asset for $assetPattern. '
        'Releases may include only selected platforms; choose an explicit '
        'release version that includes this platform and try again.\n'
        'Available: ${availableAssets.isEmpty ? "none" : availableAssets.join(", ")}',
      );
    }

    // assetName is assigned alongside downloadUrl in the matching
    // branch above, so reaching here means both are non-null. The
    // explicit `!` is required because Dart's flow analysis treats
    // the two variables as independent.
    // ignore: unnecessary_non_null_assertion
    final resolvedAssetName = assetName!;

    // Download the archive
    onProgress(0.01);
    final resp = await _client.get(Uri.parse(downloadUrl));

    if (resp.statusCode != 200) {
      throw Exception('Download failed: HTTP ${resp.statusCode}');
    }

    final staging = await Directory(tresorDir).createTemp('.install-');
    try {
      final candidate = File('${staging.path}/$binaryName');
      await _extractToPath(resp.bodyBytes, resolvedAssetName, candidate.path);
      if (await candidate.length() == 0) {
        throw const FormatException('Downloaded binary is empty');
      }
      if (!Platform.isWindows) {
        final result = await Process.run('chmod', ['+x', candidate.path]);
        if (result.exitCode != 0) {
          throw Exception('Failed to make downloaded binary executable');
        }
      }
      // Only prepared candidates reach replacement. Keep the existing
      // bounded Windows lock retry behavior at this final boundary.
      // Migration happens on next launch. Snapshot the stopped daemon's
      // complete SQLite file set (including any uncheckpointed WAL) first.
      if (isRunning) {
        throw StateError(
          'Stop the managed daemon before reinstalling or upgrading.',
        );
      }
      await backupManagedData(tresorDir);
      final existing = File(targetPath);
      if (await existing.exists()) await _deleteWithRetry(existing);
      await candidate.rename(targetPath);
      // Raw Windows asset names omit versions; retain the exact release tag.
      await File(_versionFilePath).writeAsString(tag);
    } finally {
      await staging.delete(recursive: true);
    }

    onProgress(1.0);
    return targetPath;
  }

  /// Call only with the managed daemon stopped. Keep DB/WAL/SHM together;
  /// copying only the main DB can omit committed WAL transactions.
  static Future<Directory?> backupManagedData(String directory) async {
    final names = [
      'tresor_local.yaml',
      'tresor_local.db',
      'tresor_local.db-wal',
      'tresor_local.db-shm',
    ];
    final files = <File>[];
    for (final name in names) {
      final file = File('$directory/$name');
      if (await file.exists()) files.add(file);
    }
    if (files.isEmpty) return null;
    final backup = await Directory(directory).createTemp('backup-');
    try {
      for (final file in files) {
        await file.copy('${backup.path}/${file.uri.pathSegments.last}');
      }
      return backup;
    } catch (_) {
      await backup.delete(recursive: true);
      rethrow;
    }
  }

  /// Select only exact desktop release names, independent of asset order.
  /// Windows prefers its raw executable, with the versioned ZIP as fallback.
  /// Linux/macOS publish versioned single-binary gzip archives.
  static Map<String, dynamic>? selectDesktopReleaseAsset(
    List<dynamic> assets, {
    required String platform,
    required String arch,
    required String tag,
  }) {
    final prefix = 'tresor-$platform-$arch';
    final names = switch (platform) {
      'windows' => ['$prefix.exe', '$prefix-$tag.zip'],
      'linux' || 'darwin' => ['$prefix-$tag.gz'],
      _ => const <String>[],
    };
    for (final name in names) {
      final matches = assets
          .whereType<Map<String, dynamic>>()
          .where(
            (a) =>
                a['name'] == name &&
                a['browser_download_url'] is String &&
                (a['browser_download_url'] as String).isNotEmpty,
          )
          .toList();
      // Duplicate exact names are ambiguous; never select by array order.
      if (matches.length > 1) {
        throw FormatException('Ambiguous release asset: $name');
      }
      if (matches.isNotEmpty) return matches.single;
    }
    return null;
  }

  /// Pull the version of the latest Tresor release from GitHub.
  ///
  /// Returns the `tag_name` string (typically `vX.Y.Z`). Does not
  /// download any binary — only one HTTP GET to the releases metadata
  /// endpoint.
  Future<String> getLatestVersion() async {
    final resp = await _client.get(
      Uri.parse('${Constants.githubReleasesApi}/latest'),
    );
    if (resp.statusCode != 200) {
      throw Exception(
        'Failed to fetch latest version: HTTP ${resp.statusCode}',
      );
    }
    final body = jsonDecode(resp.body);
    if (body is! Map<String, dynamic>) {
      throw const FormatException('Latest release metadata must be an object');
    }
    final tag = body['tag_name'];
    if (tag is! String || tag.trim().isEmpty || tag != tag.trim()) {
      throw const FormatException(
        'Latest release tag_name must be a nonempty string without surrounding whitespace',
      );
    }
    return tag;
  }

  /// Read the version of the locally installed Tresor binary from the
  /// sidecar file written by [download].
  ///
  /// Returns `null` if the sidecar is missing (binary never installed,
  /// or installed by an older version of the app that didn't write it).
  Future<String?> getInstalledVersion() async {
    await _ensureTresorDir();
    final f = File(_versionFilePath);
    if (!await f.exists()) return null;
    final raw = await f.readAsString();
    final v = raw.trim();
    return v.isEmpty ? null : v;
  }

  /// Delete [file] with bounded retries. On Windows, the kernel may hold
  /// a file lock for a brief moment after the owning process is killed,
  /// causing the first `delete()` to throw `PathAccessException`
  /// (errno 5 = ERROR_ACCESS_DENIED). Retrying with exponential backoff
  /// covers the race without making the happy path noticeably slower.
  ///
  /// On Windows only, when direct delete keeps failing we fall back to
  /// renaming the file to a sibling path. The rename succeeds even when
  /// the file is open (Windows file handles opt in to FILE_SHARE_DELETE
  /// by default), freeing the original path so a fresh download can
  /// overwrite it. The orphaned renamed file is left for the OS or the
  /// next launch to clean up.
  ///
  /// Re-throws the last error if every attempt fails.
  @visibleForTesting
  Future<void> deleteWithRetry(
    File file, {
    int attempts = 8,
    Duration initialDelay = const Duration(milliseconds: 100),
  }) => _deleteWithRetry(file, attempts: attempts, initialDelay: initialDelay);

  Future<void> _deleteWithRetry(
    File file, {
    int attempts = 8,
    Duration initialDelay = const Duration(milliseconds: 100),
  }) async {
    Object? lastError;
    // Exponential backoff: 100ms, 200ms, 400ms, 800ms, 1.6s, 3.2s, 6s, 12s.
    // The 8th attempt therefore allows the kernel up to ~24s after the
    // owning process was killed — more than enough to outlast any
    // realistic Windows handle-release lag, including antivirus scans.
    Duration delay = initialDelay;
    for (var i = 0; i < attempts; i++) {
      try {
        await file.delete();
        return;
      } catch (e) {
        lastError = e;
        // Penultimate attempt failed — try the rename fallback before
        // giving up. The fallback only makes sense on Windows; on Unix
        // we'd be hiding a real bug, so we skip it.
        if (i == attempts - 2 && Platform.isWindows) {
          final renamed = await _renameOutOfWay(file);
          if (renamed) return;
        }
        if (i == attempts - 1) rethrow;
        await Future<void>.delayed(delay);
        delay *= 2;
      }
    }
    // Shouldn't be reachable (the final attempt either returns or
    // rethrows), but Dart's flow analysis doesn't know that.
    throw lastError ?? StateError('unreachable');
  }

  /// Rename [file] to a sibling path so the original name is freed.
  /// Returns true on success. This is a Windows-specific escape hatch
  /// for the case where `delete()` keeps failing with
  /// ERROR_ACCESS_DENIED: rename succeeds even when the file is open
  /// (Windows honours FILE_SHARE_DELETE by default), which lets the
  /// caller write a fresh copy to the original path while the locked
  /// file waits for the OS to finish with it.
  Future<bool> _renameOutOfWay(File file) async {
    try {
      final dir = file.parent;
      final base = file.uri.pathSegments.last;
      // Stamp with epoch-millis so concurrent installs don't collide.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final orphan = File(
        '${dir.path}${Platform.pathSeparator}'
        '.$base.deleted.$stamp',
      );
      await file.rename(orphan.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Extract a binary from a downloaded archive.
  Future<void> _extractToPath(
    List<int> bytes,
    String assetName,
    String targetPath,
  ) async {
    if (assetName.endsWith('.zip')) {
      // Windows: ZIP archive
      final zipDecoder = ZipDecoder();
      final archive = zipDecoder.decodeBytes(bytes);
      final match = RegExp(
        r'^(tresor-windows-(?:amd64|arm64))-.*\.zip$',
      ).firstMatch(assetName);
      final expectedName = match == null ? null : '${match.group(1)}.exe';
      final binaries = archive.files
          .where((file) => file.isFile && file.name == expectedName)
          .toList();
      if (binaries.length != 1) {
        throw FormatException(
          'Expected exactly one $expectedName in ZIP archive.',
        );
      }
      await File(targetPath).writeAsBytes(binaries.single.content);
    } else if (assetName.endsWith('.gz')) {
      // Linux/macOS: GZipped binary
      final binaryBytes = await GZip().decompress(bytes as Uint8List);
      await File(targetPath).writeAsBytes(binaryBytes);
    } else {
      // Plain binary (no archive)
      await File(targetPath).writeAsBytes(bytes);
    }
  }

  /// Minimal startup schema. Let the daemon supply defaults; never seed
  /// example providers or OAuth recipes.
  static String initialConfig({
    required int port,
    required String adminPassword,
    required String databasePath,
  }) =>
      'bind_addr: ${jsonEncode('127.0.0.1:$port')}\n'
      'admin_password: ${jsonEncode(adminPassword)}\n'
      'db_path: ${jsonEncode(databasePath)}\n';

  bool _isStarting = false;

  /// Generate a config YAML and start the daemon.
  Future<void> start() async {
    requireSupportedLocalPlatform(Platform.operatingSystem);
    if (_isStarting) {
      throw StateError('Tresor startup is already in progress.');
    }
    _isStarting = true;
    try {
      await _start();
    } finally {
      _isStarting = false;
    }
  }

  Future<void> _start() async {
    if (_isDownloading) {
      throw StateError(
        'A Tresor installation is in progress. Wait for it to finish before starting local mode.',
      );
    }
    if (isRunning) return;

    final tresorDir = await _ensureTresorDir();
    if (!await File(_binaryPath!).exists()) {
      throw StateError(
        'Tresor binary is not installed. Install a compatible release before starting local mode.',
      );
    }

    final configPath = '$tresorDir/tresor_local.yaml';
    final existing = await File(configPath).exists()
        ? await File(configPath).readAsString()
        : null;

    // Prefer the port this machine already used: client profile configs written
    // against the previous run still point at it, so reusing it keeps them valid
    // instead of silently making every profile stale.
    final preferred = existing == null ? null : portFromConfig(existing);
    _port = await _findAvailablePort(preferred ?? 11510, only: preferred);
    _adminPassword = _generatePassword();

    // Reuse user configuration; fresh installs need only stable server fields.
    String configContent;
    if (existing != null) {
      configContent = existing;
    } else {
      configContent = initialConfig(
        port: _port!,
        adminPassword: _adminPassword!,
        databasePath: '$tresorDir/tresor_local.db',
      );
    }
    // Substitute the bind address, admin password, and db path
    configContent = configContent
        .replaceAllMapped(
          RegExp(r'^(bind_addr\s*:\s*\S+)', multiLine: true),
          (m) => 'bind_addr: 127.0.0.1:$_port',
        )
        .replaceAllMapped(
          RegExp(r'^(admin_password\s*:\s*\S+)', multiLine: true),
          (m) => 'admin_password: $_adminPassword',
        )
        .replaceAllMapped(
          RegExp(r'^(db_path\s*:\s*\S+)', multiLine: true),
          (m) => 'db_path: ${jsonEncode('$tresorDir/tresor_local.db')}',
        );

    // Write config
    await File(configPath).writeAsString(configContent);

    // Spawn process (tresor run --config) — redirect output to avoid buffering issues
    if (!await File(_binaryPath!).exists()) {
      throw Exception('Tresor binary not downloaded');
    }
    _processOutput.clear();
    _process = await Process.start(_binaryPath!, [
      'run',
      '--config',
      configPath,
    ]);

    _processRunning = true;

    // Capture process output for crash debugging (capped to prevent memory leak)
    _process!.stdout.listen((data) {
      _processOutput.addAll(data);
      if (_processOutput.length > _maxOutputBytes) {
        _processOutput.removeRange(0, _processOutput.length - _maxOutputBytes);
      }
    });
    _process!.stderr.listen((data) {
      _processOutput.addAll(data);
      if (_processOutput.length > _maxOutputBytes) {
        _processOutput.removeRange(0, _processOutput.length - _maxOutputBytes);
      }
    });

    // Wait for health check
    await _waitForHealth();

    // Kill on exit
    _process!.exitCode.then((_) {
      _process = null;
      _processRunning = false;
    });
  }

  /// Stop the daemon gracefully.
  Future<void> stop() async {
    if (_isStarting) {
      throw StateError(
        'Tresor startup is in progress. Wait for it to finish before stopping local mode.',
      );
    }
    if (_process == null) {
      _processRunning = false;
      return;
    }

    if (Platform.isWindows) {
      // taskkill /F /T kills the process AND any children, which is
      // important: Tresor may spawn helpers (e.g. a DB engine) that
      // also hold a handle on the binary file. /T ensures they die
      // too, so the subsequent delete isn't racing against a lingering
      // child handle. taskkill is synchronous — Process.run waits for
      // it to complete.
      await Process.run('taskkill', ['/F', '/T', '/PID', '${_process!.pid}']);
      _processRunning = false;
      _process = null;
      // Give the kernel a short grace period to release file handles
      // before any caller (e.g. the install flow) tries to delete the
      // binary. The retry helper in download() absorbs the rest of the
      // race; this just shortens the wait for the common case.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return;
    }

    // Unix: send SIGTERM for graceful shutdown
    _process!.kill(ProcessSignal.sigterm);

    // Wait up to 5s for process to exit
    for (var i = 0; i < 50; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
      try {
        await _process!.exitCode;
        // Future resolved → process has exited
        _processRunning = false;
        _process = null;
        return;
      } catch (_) {
        // Still running
      }
    }

    // Force kill if graceful shutdown timed out
    _process!.kill(ProcessSignal.sigkill);
    _processRunning = false;
    _process = null;
  }

  /// The port recorded in a `tresor_local.yaml`, or null when unreadable.
  ///
  /// Kept as a plain regex scan: the daemon owns that file's schema, so parsing it
  /// into a model here would go stale.
  static int? portFromConfig(String yaml) {
    final match = RegExp(
      r'^bind_addr\s*:\s*\S*:(\d+)',
      multiLine: true,
    ).firstMatch(yaml);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// First free port at or above [startPort].
  ///
  /// [only] restricts the search to a single candidate, used when retrying a
  /// previously configured port that may now be taken.
  Future<int> _findAvailablePort(int startPort, {int? only}) async {
    final end = only == null ? startPort + 100 : only + 1;
    for (int port = only ?? startPort; port < end; port++) {
      try {
        final socket = await Socket.connect('127.0.0.1', port);
        await socket.close();
        // Port is open (connected to something), try next
      } catch (_) {
        // Connection refused = port is available
        return port;
      }
    }
    throw Exception(
      'No available port found in range $startPort-${startPort + 99}',
    );
  }

  Future<void> _waitForHealth() async {
    if (_port == null) throw Exception('Port not set');
    final url = 'http://127.0.0.1:$_port${Constants.apiHealth}';
    for (var i = 0; i < 20; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      try {
        final response = await _client.get(Uri.parse(url));
        if (response.statusCode == 200) return;
      } catch (_) {
        // Keep trying
      }
    }
    throw Exception('Daemon health check timed out after 10s');
  }

  String _generatePassword() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = Random.secure();
    return List.generate(24, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  /// Native local execution is supported only on desktop platforms.
  ///
  /// Mobile ships no executable daemon: the Android release assets target
  /// Termux, and iOS forbids spawning subprocesses at all. Both fall back to
  /// remote mode against a separately running daemon.
  static void requireSupportedLocalPlatform(String operatingSystem) {
    if (!{'windows', 'macos', 'linux'}.contains(operatingSystem)) {
      throw UnsupportedError(
        'Local mode is not supported on $operatingSystem.',
      );
    }
  }

  String _platformName() {
    requireSupportedLocalPlatform(Platform.operatingSystem);
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'darwin';
    return 'linux';
  }

  /// Detect architecture on Unix systems using uname.
  Future<String> _unixArch() async {
    try {
      final result = await Process.run('uname', ['-m']);
      final arch = (result.stdout as String).trim();
      if (arch == 'arm64' || arch == 'aarch64') return 'arm64';
      if (arch == 'x86_64') return 'amd64';
      return arch;
    } catch (_) {
      // Fallback
      return 'amd64';
    }
  }
}

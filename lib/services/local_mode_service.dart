import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:gzip/gzip.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';

/// Manages local Tresor daemon: download, start, stop, status.
class LocalModeService {
  final http.Client _client;

  LocalModeService(this._client);

  /// Tresor installation directory: TresorOne executable dir / Tresor/
  String? _tresorDir;
  String? get tresorDir => _tresorDir;

  /// Returns the Tresor directory path, creating it if needed.
  Future<String> _ensureTresorDir() async {
    if (_tresorDir != null) return _tresorDir!;
    _tresorDir = '${_appDir.path}/Tresor';
    final dir = Directory(_tresorDir!);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return _tresorDir!;
  }

  /// Returns the directory containing the TresorOne executable.
  Directory get _appDir => Directory(Platform.resolvedExecutable).parent;

  String? get _binaryPath {
    final dir = _tresorDir ?? '';
    return Platform.isWindows ? '$dir/tresor.exe' : '$dir/tresor';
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
    return File(_binaryPath!).exists();
  }

  /// Download the Tresor binary for the current platform.
  Future<String> download({required double Function(double) onProgress}) async {
    final tresorDir = await _ensureTresorDir();
    final binaryName = Platform.isWindows ? 'tresor.exe' : 'tresor';
    final targetPath = '$tresorDir/$binaryName';

    // Skip if already downloaded
    if (await File(targetPath).exists()) {
      if (!Platform.isWindows) {
        await Process.run('chmod', ['+x', targetPath]);
      }
      onProgress(1.0);
      return targetPath;
    }

    // Find the correct download URL via GitHub API
    final platform = _platformName();
    final arch = Platform.isWindows ? 'amd64' : await _unixArch();
    final assetPattern = '$platform-$arch';
    final apiUrl = Uri.parse('${Constants.githubReleasesApi}/latest');
    final releaseResp = await _client.get(apiUrl);

    if (releaseResp.statusCode != 200) {
      throw Exception('Download failed: HTTP ${releaseResp.statusCode}');
    }

    // Parse the release JSON to find the matching asset
    final release = jsonDecode(releaseResp.body) as Map<String, dynamic>;
    final assets = release['assets'] as List<dynamic>? ?? [];
    String? downloadUrl;
    String? assetName;

    for (final asset in assets) {
      final name = asset['name'] as String? ?? '';
      // Asset names follow pattern: tresor-{platform}-{arch}-v{version}.{ext}
      if (name.contains('tresor-$assetPattern')) {
        assetName = name;
        downloadUrl = asset['browser_download_url'] as String?;
        break;
      }
    }

    if (downloadUrl == null) {
      final availableAssets = assets.map((a) => a['name'] as String).toList();
      throw Exception(
        'No matching asset found for $assetPattern.\n'
        'Available: ${availableAssets.join(", ")}',
      );
    }

    // Download the archive
    onProgress(0.01);
    final resp = await _client.get(Uri.parse(downloadUrl));

    if (resp.statusCode != 200) {
      throw Exception('Download failed: HTTP ${resp.statusCode}');
    }

    // Extract the binary from the archive
    await _extractToPath(resp.bodyBytes, assetName!, targetPath);

    // Make executable on Unix
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', targetPath]);
    }

    onProgress(1.0);
    return targetPath;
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
      String? extractedPath;

      // Look for the binary by name
      for (final file in archive.files) {
        if (file.isFile && file.name.endsWith('.exe')) {
          extractedPath = file.name;
          break;
        }
      }

      if (extractedPath == null) {
        throw Exception(
          'Binary not found in ZIP archive. Contents: '
          '${archive.files.where((f) => f.isFile).map((f) => f.name).join(", ")}',
        );
      }

      // Write the binary to target path
      await File(targetPath).writeAsBytes(
        archive.files.firstWhere((f) => f.name == extractedPath).content,
      );
    } else if (assetName.endsWith('.gz')) {
      // Linux/macOS: GZipped binary
      final binaryBytes = await GZip().decompress(bytes as Uint8List);
      await File(targetPath).writeAsBytes(binaryBytes);
    } else {
      // Plain binary (no archive)
      await File(targetPath).writeAsBytes(bytes);
    }
  }

  /// Download the example config from GitHub.
  Future<String> _downloadConfig() async {
    final resp = await _client.get(Uri.parse(Constants.tresorConfigExample));
    if (resp.statusCode != 200) {
      throw Exception('Failed to download config: HTTP ${resp.statusCode}');
    }
    return resp.body;
  }

  /// Generate a config YAML and start the daemon.
  Future<void> start() async {
    if (isRunning) return;

    final tresorDir = await _ensureTresorDir();

    // Find an available port
    _port = await _findAvailablePort(11510);
    _adminPassword = _generatePassword();

    final configPath = '$tresorDir/tresor_local.yaml';

    // Only download config from GitHub if it doesn't already exist locally.
    // If it exists, reuse it — only substitute dynamic values.
    String configContent;
    if (await File(configPath).exists()) {
      configContent = await File(configPath).readAsString();
    } else {
      configContent = await _downloadConfig();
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
          (m) => 'db_path: $tresorDir/tresor_local.db',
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
    if (_process == null) {
      _processRunning = false;
      return;
    }

    if (Platform.isWindows) {
      // taskkill /F is synchronous — Process.run waits for it to complete.
      // After it returns, the process is guaranteed to be dead.
      await Process.run('taskkill', ['/F', '/PID', '${_process!.pid}']);
      _processRunning = false;
      _process = null;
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

  Future<int> _findAvailablePort(int startPort) async {
    for (int port = startPort; port < startPort + 100; port++) {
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

  String _platformName() {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'darwin';
    if (Platform.isLinux) return 'linux';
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

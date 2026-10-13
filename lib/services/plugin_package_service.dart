import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/plugin_package.dart';

class PluginPackageException implements Exception {
  final int? statusCode;
  final String message;

  const PluginPackageException(this.message, {this.statusCode});

  @override
  String toString() => 'PluginPackageException: $message';
}

/// Authenticated operations for installing and managing plugin packages.
class PluginPackageService {
  final ApiClient _client;
  final Duration installTimeout;

  PluginPackageService(
    this._client, {
    this.installTimeout = const Duration(seconds: 60),
  });

  Future<List<PluginPackage>> list() async {
    final response = await _request(
      () => _client.get(Constants.apiPluginPackages),
    );
    if (response.statusCode == 404) {
      throw const PluginPackageException(
        'Plugin packages are not supported',
        statusCode: 404,
      );
    }
    if (response.statusCode == 503) {
      throw const PluginPackageException(
        'Plugin package service unavailable',
        statusCode: 503,
      );
    }
    if (response.statusCode == 401) {
      throw const PluginPackageException(
        'Authentication required',
        statusCode: 401,
      );
    }
    if (response.statusCode != 200) _failure(response);
    try {
      final decoded = jsonDecode(response.body) as List<dynamic>;
      return decoded
          .map((item) => PluginPackage.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw const PluginPackageException(
        'Invalid plugin package response',
        statusCode: 200,
      );
    }
  }

  Future<Map<String, dynamic>> install(String rawJson) async {
    validateBundle(rawJson);
    final response = await _request(
      () => _client.post(
        Constants.apiPluginPackageInstall,
        rawJsonBody: rawJson,
        timeout: installTimeout,
      ),
    );
    if (response.statusCode != 201) _failure(response);
    return _manifest(response.body, response.statusCode);
  }

  Future<Map<String, dynamic>> installRemote({
    required String url,
    String? sha256,
    String? signature,
    String? publicKey,
  }) async {
    validateRemote(
      url: url,
      sha256: sha256,
      signature: signature,
      publicKey: publicKey,
    );
    final body = <String, dynamic>{'url': url};
    if (sha256 != null && sha256.isNotEmpty) body['sha256'] = sha256;
    if (signature != null && signature.isNotEmpty) {
      body['signature'] = signature;
    }
    if (publicKey != null && publicKey.isNotEmpty) {
      body['public_key'] = publicKey;
    }
    final response = await _request(
      () => _client.post(
        Constants.apiPluginPackageRemote,
        body: body,
        timeout: installTimeout,
      ),
    );
    if (response.statusCode != 201) _failure(response);
    return _manifest(response.body, response.statusCode);
  }

  Future<void> setEnabled(String id, String version, bool enabled) async {
    final response = await _request(
      () => _client.post(
        Constants.apiPluginPackageEnabled,
        body: {'id': id, 'version': version, 'enabled': enabled},
      ),
    );
    _expectOk(response);
  }

  Future<void> delete(String id, String version) async {
    final response = await _request(
      () => _client.post(
        '${Constants.apiPluginPackages}/delete',
        body: {'id': id, 'version': version},
      ),
    );
    _expectOk(response);
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request,
  ) async {
    try {
      return await request();
    } on TimeoutException {
      rethrow;
    } catch (_) {
      throw const PluginPackageException('Plugin package request failed');
    }
  }

  Never _failure(http.Response response) {
    final status = response.statusCode;
    final label = switch (status) {
      400 => 'Plugin validation failed',
      401 => 'Authentication required',
      404 => 'Plugin package endpoint not found',
      413 => 'Package request exceeds the 8 MiB upload limit',
      415 => 'Daemon requires application/json content',
      503 => 'Plugin management unavailable',
      _ => 'Plugin package request failed (HTTP $status)',
    };
    String detail = '';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] is String) {
        // Never echo a daemon/transport URL: signed query parameters may leak.
        detail = (decoded['error'] as String).replaceAll(
          RegExp(r'''https?://[^\s"'<>]+'''),
          '[URL redacted]',
        );
        if (detail.length > 500) detail = '${detail.substring(0, 500)}…';
      }
    } catch (_) {}
    throw PluginPackageException(
      detail.isEmpty ? label : '$label: $detail',
      statusCode: status,
    );
  }

  void _expectOk(http.Response response) {
    if (response.statusCode != 200) _failure(response);
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['ok'] == true) return;
    } catch (_) {}
    throw PluginPackageException(
      'Invalid plugin package response',
      statusCode: response.statusCode,
    );
  }

  Map<String, dynamic> _manifest(String body, int status) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw PluginPackageException(
        'Invalid plugin package manifest',
        statusCode: status,
      );
    }
  }

  static void validateBundle(String raw) {
    final bytes = utf8.encode(raw);
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
      throw const FormatException(
        'Package JSON must be nonempty and at most 8 MiB',
      );
    }
    final value = jsonDecode(raw);
    if (value is! Map<String, dynamic> ||
        value.keys.any((key) => key != 'files') ||
        value['files'] is! Map<String, dynamic>) {
      throw const FormatException(
        'Package JSON must contain only a files object',
      );
    }
    final files = value['files'] as Map<String, dynamic>;
    if (files.isEmpty || files.values.any((item) => item is! String)) {
      throw const FormatException(
        'Package files must be a nonempty string map',
      );
    }
  }

  static void validateRemote({
    required String url,
    String? sha256,
    String? signature,
    String? publicKey,
  }) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        utf8.encode(url).length > 4096) {
      throw const FormatException(
        'Remote URL must be a valid HTTPS URL without credentials or fragment',
      );
    }
    final digest = sha256?.isNotEmpty == true ? sha256 : null;
    final sig = signature?.isNotEmpty == true ? signature : null;
    final key = publicKey?.isNotEmpty == true ? publicKey : null;
    if (digest != null && !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid remote package SHA-256');
    }
    if ((sig == null) != (key == null)) {
      throw const FormatException(
        'Signature and public key must be supplied together',
      );
    }
    if (key != null) _strictBase64(key, 32);
    if (sig != null) _strictBase64(sig, 64);
  }

  static void _strictBase64(String value, int bytes) {
    try {
      final decoded = base64Decode(value);
      if (decoded.length != bytes || base64Encode(decoded) != value) {
        throw const FormatException();
      }
    } catch (_) {
      throw FormatException(
        'Expected canonical base64 encoding of $bytes bytes',
      );
    }
  }
}

/// Browsing the official plugins from the Tresor-plugins repository.
///
/// The repository publishes each plugin as a JSON bundle attached to a release,
/// with a `plugin-digests.txt` asset listing every bundle's canonical source
/// digest. What the Discover section shows is read from the newest release: the
/// bundles' own manifests (id, version, description, API version) and their
/// pinned digests, so an install from the section is the same pinned install
/// the README describes, without the user copying URLs by hand.
///
/// Pure decode helpers are separate from [TresorPluginsClient] so every rule is
/// unit-tested without a socket.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/catalog.dart';
import 'mcp_registry.dart' show CatalogException;

/// The repository the official plugins live in.
const String tresorPluginsRepoUrl = 'https://github.com/Ladbaby/Tresor-plugins';

/// Its GitHub API base.
const String tresorPluginsApiUrl =
    'https://api.github.com/repos/Ladbaby/Tresor-plugins';

/// How long one request may take.
const Duration tresorPluginsTimeout = Duration(seconds: 20);

/// The file name of the release asset that pins every bundle's digest.
const String pluginDigestsAsset = 'plugin-digests.txt';

/// Where the resolved catalog is cached for offline use.
const String pluginsCacheFile = 'plugins-catalog.json';

/// Talks to the Tresor-plugins repository's releases.
class TresorPluginsClient {
  final http.Client _client;
  final String apiBase;

  /// Where the resolved catalog is cached (a file path), or null to keep it in
  /// memory only. [official] reads it when the network fails and writes it
  /// after a successful read.
  final String? cachePath;

  TresorPluginsClient({
    http.Client? client,
    this.apiBase = tresorPluginsApiUrl,
    this.cachePath,
  }) : _client = client ?? http.Client();

  /// The official plugins of the newest release, with their pinned digests.
  ///
  /// Throws [CatalogException] (`offline` or `badResponse`) when neither the
  /// network nor a cached copy can supply the list.
  Future<List<PluginCatalogEntry>> official() async {
    try {
      final items = await _fetchOfficial();
      await _cache(items);
      return items;
    } on CatalogException {
      final cached = await _readCache();
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<List<PluginCatalogEntry>> _fetchOfficial() async {
    final releaseBody = await _getJson(Uri.parse('$apiBase/releases'));
    final release = newestPluginRelease(releaseBody);
    if (release == null) {
      throw const CatalogException(
        'badResponse',
        detail: 'no release carries plugin bundles',
      );
    }
    final digestText = await _digestAssetText(release);
    final digests = parsePluginDigests(digestText);
    // Every bundle is read so its manifest — not its file name — says what the
    // package is: `tresorbot/bridge` ships as `tresorbot-bridge-1.1.0.json`.
    // Reading the published asset (not the repository head) keeps the version on
    // the card the version the pinned bundle actually carries.
    final bundles = await Future.wait(
      release.bundles.map((asset) async {
        try {
          return await _getBundle(asset);
        } on CatalogException {
          return null;
        }
      }),
    );
    return [
      for (final bundle in bundles)
        if (bundle != null)
          if (parsePluginBundleManifest(bundle.text) case final manifest?)
            PluginCatalogEntry(
              id: manifest.id,
              version: manifest.version,
              description: manifest.description,
              apiVersion: manifest.apiVersion,
              bundleUrl: bundle.url,
              sha256: digests[bundle.name] ?? '',
            ),
    ];
  }

  /// The text of the release's digest asset. A release without one still lists
  /// its plugins, only without a digest to pin the install to.
  Future<String> _digestAssetText(ReleaseRef release) async {
    final matches = release.assets.where((a) => a.name == pluginDigestsAsset);
    if (matches.isEmpty) return '';
    try {
      return await _getText(Uri.parse(matches.first.url));
    } on CatalogException {
      return '';
    }
  }

  /// The released bundle [asset]: its text and the HTTPS address the daemon
  /// installs it from.
  Future<PluginBundleFile> _getBundle(ReleaseAsset asset) async {
    final text = await _getText(Uri.parse(asset.url));
    return PluginBundleFile(name: asset.name, url: asset.url, text: text);
  }

  Future<String> _getText(Uri uri) async {
    final response = await _get(uri, const {'Accept': 'application/json'});
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<Object?> _getJson(Uri uri) async {
    final text = await _getText(uri);
    try {
      return jsonDecode(text);
    } on FormatException catch (e) {
      throw CatalogException('badResponse', detail: e.message);
    }
  }

  Future<http.Response> _get(Uri uri, Map<String, String> headers) async {
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {...headers, 'User-Agent': 'TresorOne'})
          .timeout(tresorPluginsTimeout);
    } on TimeoutException catch (e) {
      throw CatalogException('offline', detail: '$e');
    } on SocketException catch (e) {
      throw CatalogException('offline', detail: e.message);
    } on http.ClientException catch (e) {
      throw CatalogException('offline', detail: e.message);
    } on HandshakeException catch (e) {
      throw CatalogException('offline', detail: e.message);
    }
    if (response.statusCode != 200) {
      throw CatalogException(
        'badResponse',
        detail: 'HTTP ${response.statusCode}',
      );
    }
    return response;
  }

  Future<void> _cache(List<PluginCatalogEntry> items) async {
    final path = cachePath;
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode([
          for (final e in items)
            {
              'id': e.id,
              'version': e.version,
              'description': e.description,
              'api_version': e.apiVersion,
              'bundle_url': e.bundleUrl,
              'sha256': e.sha256,
            },
        ]),
      );
    } on FileSystemException {
      // A cache we could not write is only a slower next launch.
    }
  }

  Future<List<PluginCatalogEntry>?> _readCache() async {
    final path = cachePath;
    if (path == null || path.isEmpty) return null;
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return null;
      final out = <PluginCatalogEntry>[];
      for (final row in decoded) {
        if (row is! Map) continue;
        final id = '${row['id'] ?? ''}';
        final url = '${row['bundle_url'] ?? ''}';
        if (id.isEmpty || !url.startsWith('https://')) continue;
        out.add(
          PluginCatalogEntry(
            id: id,
            version: '${row['version'] ?? ''}',
            description: '${row['description'] ?? ''}',
            apiVersion: switch (row['api_version']) {
              final int n => n,
              _ => 0,
            },
            bundleUrl: url,
            sha256: '${row['sha256'] ?? ''}',
          ),
        );
      }
      return out.isEmpty ? null : out;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  void close() => _client.close();
}

/// One release asset: its file name and download URL.
class ReleaseAsset {
  final String name;
  final String url;

  const ReleaseAsset({required this.name, required this.url});
}

/// A released bundle's file name, its text, and the HTTPS address it is
/// installed from.
class PluginBundleFile {
  final String name;
  final String text;
  final String url;

  const PluginBundleFile({
    required this.name,
    required this.text,
    required this.url,
  });
}

/// A release the catalog can be read from.
class ReleaseRef {
  final String tag;

  /// Every asset the release carries, in the release's order.
  final List<ReleaseAsset> assets;

  const ReleaseRef({required this.tag, required this.assets});

  /// The assets that are plugin bundles: the released JSON files. A release's
  /// other assets — the digest list, archives, checksums — are not packages.
  List<ReleaseAsset> get bundles => [
    for (final a in assets)
      if (a.name.toLowerCase().endsWith('.json') &&
          a.url.startsWith('https://'))
        a,
  ];
}

/// The newest non-draft release of [body] that carries plugin bundles.
///
/// The releases list is ordered by creation, and a patch of an older release
/// can be created after a newer one (v1.0.5 was created after v1.0.6), so the
/// release with the latest `published_at` wins; a release that is only drafted
/// or that has no `.json` bundle assets is skipped.
ReleaseRef? newestPluginRelease(Object? body) {
  if (body is! List) return null;
  ReleaseRef? best;
  DateTime? bestAt;
  for (final row in body) {
    if (row is! Map) continue;
    if (row['draft'] == true) continue;
    final tag = '${row['tag_name'] ?? ''}'.trim();
    if (tag.isEmpty) continue;
    final rawAssets = row['assets'];
    final assets = <ReleaseAsset>[
      if (rawAssets is List)
        for (final a in rawAssets)
          if (a is Map)
            ReleaseAsset(
              name: '${a['name'] ?? ''}',
              url: '${a['browser_download_url'] ?? ''}',
            ),
    ];
    final candidate = ReleaseRef(tag: tag, assets: assets);
    if (candidate.bundles.isEmpty) continue;
    final at =
        DateTime.tryParse('${row['published_at'] ?? ''}') ??
        DateTime.tryParse('${row['created_at'] ?? ''}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    if (bestAt == null || at.isAfter(bestAt)) {
      best = candidate;
      bestAt = at;
    }
  }
  return best;
}

final RegExp _digestLine = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$');

/// The canonical source digest each bundle file name is pinned to, read from a
/// `plugin-digests.txt` asset (`<sha256>  <asset name>` per line).
Map<String, String> parsePluginDigests(String text) {
  final out = <String, String>{};
  for (final line in const LineSplitter().convert(text)) {
    final m = _digestLine.firstMatch(line.trim());
    if (m == null) continue;
    out[m.group(2)!.trim()] = m.group(1)!.toLowerCase();
  }
  return out;
}

/// What a plugin bundle's own manifest says about the package.
class PluginBundleManifest {
  final String id;
  final String version;
  final String description;
  final int apiVersion;

  const PluginBundleManifest({
    required this.id,
    required this.version,
    required this.description,
    this.apiVersion = 0,
  });
}

/// Reads the manifest out of a JSON bundle (`{"files": {"manifest.json": "…"}}`).
///
/// Null when the body is not a bundle, the manifest is missing or unreadable,
/// or the id is empty — such a release asset is skipped rather than shown.
PluginBundleManifest? parsePluginBundleManifest(String body) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final files = decoded['files'];
  if (files is! Map) return null;
  final raw = files['manifest.json'];
  if (raw is! String) return null;
  final Object? manifest;
  try {
    manifest = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (manifest is! Map) return null;
  final id = '${manifest['id'] ?? ''}'.trim();
  if (id.isEmpty) return null;
  return PluginBundleManifest(
    id: id,
    version: '${manifest['version'] ?? ''}'.trim(),
    description: '${manifest['description'] ?? ''}'.trim(),
    apiVersion: switch (manifest['api_version']) {
      final int n => n,
      final num n => n.toInt(),
      _ => 0,
    },
  );
}

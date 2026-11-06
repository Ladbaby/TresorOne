import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';

/// Status of the server-side icon index.
@immutable
class IconIndexStatus {
  /// CDN slug catalog version (e.g. "1.91.0"). Empty when not yet synced.
  final String version;

  /// Number of slugs in the catalog.
  final int slugCount;

  /// Set when the last refresh attempt failed — UI surfaces this as a warning.
  final String? lastError;

  const IconIndexStatus({
    required this.version,
    required this.slugCount,
    this.lastError,
  });

  static const empty = IconIndexStatus(version: '', slugCount: 0);

  bool get ready => version.isNotEmpty;
}

/// Icon service — talks to `/api/icons/{modelID}` and `POST /api/icons/refresh`.
///
/// Rate limiting lives here, keyed off the model-id URL. Each slug request
/// acquires one token from a fixed-size bucket; concurrent in-flight requests
/// for the same URL coalesce via [_inflight] so a model appearing in
/// multiple places on screen still only hits the network once.
///
/// The widget layer treats this class as a thin pass-through: callers
/// pass the resolved [IconSource] (remote or local) and we still wrap
/// the network call so [IconsByModelProvider] can do all the work in
/// one place.
class IconService {
  IconService({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  /// Token bucket — 12 slots, refilled every 1s. Sufficient for a small
  /// dashboard where we typically render <100 model chips per screen.
  static const int _bucketCapacity = 12;
  static const Duration _bucketInterval = Duration(seconds: 1);

  /// In-flight requests keyed by URL — later callers receive the same
  /// [IconSource.remote] when the first request finishes.
  final Map<String, Future<IconSource>> _inflight = {};

  /// Last-known index status. Populated after a successful refresh.
  IconIndexStatus _indexStatus = IconIndexStatus.empty;

  IconIndexStatus get indexStatus => _indexStatus;

  /// Bucket state. Holds monotonic timestamps of recent acquisitions.
  final List<DateTime> _bucket = [];

  /// Acquire one token, waiting [wait] if the bucket is empty. Tokens
  /// expire after [_bucketInterval]; we drop stale entries lazily.
  Future<void> _rateLimit() async {
    while (true) {
      final now = DateTime.now();
      _bucket.removeWhere((t) => now.difference(t) >= _bucketInterval);
      if (_bucket.length < _bucketCapacity) {
        _bucket.add(now);
        return;
      }
      final wait = _bucketInterval - now.difference(_bucket.first);
      await Future<void>.delayed(wait.isNegative ? Duration.zero : wait);
    }
  }

  /// Build the public icon URL for [modelId].
  ///
  /// Encoded as a *path* segment, not a query component: the daemon runs
  /// `url.PathUnescape` on the path, where `+` is a literal plus. Query
  /// encoding turns a space into `+`, so "OpenCode Go" would arrive as
  /// "OpenCode+Go" and never resolve to its slug.
  String iconUrl(String modelId) =>
      '$baseUrl/api/icons/${Uri.encodeComponent(modelId)}';

  /// Build the icon URL for a *declared* slug.
  ///
  /// A provider recipe names the exact icon slug ("ai302-color"), so the daemon
  /// must resolve it literally instead of running its name-pattern table, which
  /// would rewrite it to something like "ai-color" and miss. `?slug=1` is the
  /// daemon's signal for that; only other values of `modelId` are guessed at.
  String slugIconUrl(String slug) => '${iconUrl(slug)}?slug=1';

  /// Fetch the SVG bytes for [modelId] from the daemon.
  ///
  /// Returns null when the daemon returns a non-OK status (e.g. 503 during a
  /// CDN-outage log flood, or 404 before the index resolves the slug). The
  /// caller should fall back to [IconRegistry.resolveLocal].
  Future<IconSource> fetch(String modelId) => _fetchUrl(iconUrl(modelId));

  /// Fetch the SVG bytes for an icon slug a provider recipe declared.
  ///
  /// The slug is data, not a hint: it is requested verbatim so the daemon's
  /// pattern table cannot rewrite it.
  Future<IconSource> fetchSlug(String slug) => _fetchUrl(slugIconUrl(slug));

  Future<IconSource> _fetchUrl(String url) async {
    final existing = _inflight[url];
    if (existing != null) return existing;
    final future = _doFetch(url);
    _inflight[url] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(url);
    }
  }

  Future<IconSource> _doFetch(String url) async {
    await _rateLimit();
    try {
      final response = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        return IconSource.missing;
      }
      // The daemon serves SVG (image/svg+xml). We accept anything that
      // starts with image/ so a future content-type swap doesn't break
      // us, but the renderer in ModelIcon assumes SVG and uses
      // SvgPicture.memory — feeding it a PNG would fail at decode time.
      final ct = response.headers['content-type'] ?? '';
      if (!ct.toLowerCase().startsWith('image/')) {
        return IconSource.missing;
      }
      return IconSource.remote(bytes: response.bodyBytes, contentType: ct);
    } catch (_) {
      return IconSource.missing;
    }
  }

  /// Force a daemon-side index refresh. Returns the refreshed status.
  Future<IconIndexStatus> refreshIndex() async {
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl${Constants.apiIconsRefresh}'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 35));
      if (response.statusCode != 200) {
        _indexStatus = IconIndexStatus(
          version: _indexStatus.version,
          slugCount: _indexStatus.slugCount,
          lastError: 'HTTP ${response.statusCode}',
        );
        return _indexStatus;
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      _indexStatus = IconIndexStatus(
        version: (json['version'] as String?) ?? '',
        slugCount: (json['slug_count'] as num?)?.toInt() ?? 0,
      );
      return _indexStatus;
    } catch (e) {
      _indexStatus = IconIndexStatus(
        version: _indexStatus.version,
        slugCount: _indexStatus.slugCount,
        lastError: e.toString(),
      );
      return _indexStatus;
    }
  }

  void dispose() => _client.close();
}

/// One resolved icon, either remote (bytes pulled from the daemon) or
/// a local SVG asset path bundled with the app.
@immutable
class IconSource {
  /// Raw SVG bytes. Mutually exclusive with [localAsset].
  final List<int>? bytes;
  final String? contentType;

  /// Local asset path. Mutually exclusive with [bytes].
  final String? localAsset;

  /// True for a 404 / network error / unsupported content-type. Caller
  /// should render a placeholder.
  final bool isMissing;

  /// Hidden delegated constructor. Public access via the [IconSource.remote] /
  /// [IconSource.local] factories, or [IconSource.missing] for the failure sentinel.
  const IconSource._({
    this.bytes,
    this.contentType,
    this.localAsset,
    this.isMissing = false,
  });

  const factory IconSource.remote({
    required List<int> bytes,
    required String contentType,
  }) = IconSource._;

  // non-const because the private constructor takes a positional arg
  // (`localAsset`) that doesn't fit a const redirect shape.
  factory IconSource.local(String asset) => IconSource._(localAsset: asset);

  /// Sentinel returned when the upstream fetch fails or returned a non-SVG
  /// body. Callers should fall back to a local asset or render a generic
  /// placeholder.
  static const IconSource missing = IconSource._(isMissing: true);
}

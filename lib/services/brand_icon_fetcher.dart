/// Brand SVGs for agent and model rows, fetched from a public CDN.
///
/// Two sources, tried in order, because neither covers everything:
///
///  1. **LobeHub** (`@lobehub/icons-static-svg` on jsDelivr) — the catalog
///     Tresor's own daemon uses. It covers the model vendors simple-icons lacks
///     (`deepseek`, `qwen`, `doubao`, `kimi`, `zhipu`) and ships the agent marks
///     as well (`claudecode-color`, `geminicli-color`, `codex-color`).
///  2. **Simple Icons** (`cdn.simpleicons.org`) — the older source, kept because
///     it still has slugs LobeHub does not (`googlegemini`, `moonshotai`,
///     `mistralai`, `zedindustries`).
///
/// **Caching is the whole point of this file.** Without it, opening the LLM
/// Apps or Skills tab fires one request per row per rebuild — dozens of hits on
/// a third-party CDN for content that never changes. Three layers, in order:
///
///  * `_resolved` — the answer per slug, hit or miss, for the lifetime of the
///    process. A page re-render never re-decodes or re-fetches.
///  * the disk cache — one `<source>__<slug>.svg` per successfully fetched URL,
///    under `<exe dir>/Tresor/icon_cache`, so the second launch of the app is
///    offline and instant.
///  * the in-flight map — N widgets showing the same agent share one request.
///
/// A negative result is never written to disk: a slug LobeHub adds later must
/// resolve without the user clearing a cache. A token bucket caps the
/// steady-state request rate.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Where one icon came from, for tests and tooltips.
enum IconOrigin { lobehub, simpleIcons }

/// A resolved icon: the bytes plus which source served them.
class IconBytes {
  final Uint8List bytes;
  final IconOrigin origin;

  const IconBytes(this.bytes, this.origin);
}

/// The LobeHub catalog base. `@latest` matches what Tresor's daemon requests.
const lobeHubBase =
    'https://cdn.jsdelivr.net/npm/@lobehub/icons-static-svg@latest/icons/';

/// The Simple Icons CDN base; the slug is appended directly.
const simpleIconsBase = 'https://cdn.simpleicons.org/';

/// Upper bound on a single icon we will accept, mirroring the daemon's
/// `maxIconBytes`. A real SVG is under 10 KB.
const maxIconBytes = 256 * 1024;

/// Fetches brand SVGs by slug, with a memory cache, a disk cache, and a
/// token-bucket rate limit.
class BrandIconFetcher {
  /// Cache folder; created on the first successful fetch.
  final String cacheDir;

  final http.Client _client;

  /// The answer per slug — bytes, or null for "both sources refused" — for the
  /// life of the process. A miss is kept here too, so a slug that 404s twice
  /// costs two requests per launch, not two per rebuild.
  final Map<String, IconBytes?> _resolved = {};

  /// In-flight fetches, so concurrent widgets for one slug share a request.
  final Map<String, Future<IconBytes?>> _inflight = {};

  /// Recent request timestamps, for the token bucket.
  final List<DateTime> _bucket = [];

  /// Requests per [bucketInterval] before the bucket makes callers wait.
  final int bucketCapacity;

  final Duration bucketInterval;

  /// Per-request timeout.
  final Duration timeout;

  BrandIconFetcher({
    required this.cacheDir,
    http.Client? client,
    this.bucketCapacity = 12,
    this.bucketInterval = const Duration(seconds: 1),
    this.timeout = const Duration(seconds: 6),
  }) : _client = client ?? http.Client();

  /// True when [slug] has already been resolved (hit or miss) this session.
  bool isCached(String slug) => _resolved.containsKey(slug);

  /// The icon for [slug], or null when both sources refuse it.
  ///
  /// The result — hit or miss — is remembered for the rest of the process.
  Future<IconBytes?> fetch(String slug) {
    if (_resolved.containsKey(slug)) return Future.value(_resolved[slug]);
    return _inflight[slug] ??= _fetchAndRemember(slug);
  }

  Future<IconBytes?> _fetchAndRemember(String slug) async {
    try {
      final found = await _resolve(slug);
      _resolved[slug] = found;
      return found;
    } finally {
      _inflight.remove(slug);
    }
  }

  Future<IconBytes?> _resolve(String slug) async {
    // Disk first: a launch with a warm cache makes no request at all.
    for (final candidate in _candidates(slug)) {
      final cached = await _fromDisk(candidate.url);
      if (cached != null) return IconBytes(cached, candidate.origin);
    }
    for (final candidate in _candidates(slug)) {
      final bytes = await _get(candidate.url);
      if (bytes != null) {
        await _writeDisk(candidate.url, bytes);
        return IconBytes(bytes, candidate.origin);
      }
    }
    return null;
  }

  /// The URLs to try for [slug], best first.
  ///
  /// LobeHub ships an agent mark in a pair — a monochrome `claude` and a
  /// `claude-color` — and the colour one is the one people recognise, so the
  /// `-color` twin is tried first. A slug that already ends in `-color` is used
  /// as given. Simple Icons has no colour variants, so it is asked last.
  List<_Candidate> _candidates(String slug) {
    final lobe = <String>[if (!slug.endsWith('-color')) '$slug-color', slug];
    return [
      for (final s in lobe)
        _Candidate('$lobeHubBase$s.svg', IconOrigin.lobehub),
      _Candidate('$simpleIconsBase$slug', IconOrigin.simpleIcons),
    ];
  }

  /// One HTTP GET, paced by the token bucket. Null for anything but a 200 SVG.
  Future<Uint8List?> _get(String url) async {
    await _rateLimit();
    try {
      final response = await _client.get(Uri.parse(url)).timeout(timeout);
      if (response.statusCode != 200) return null;
      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > maxIconBytes) return null;
      // Require SVG so a CDN error page that slips through as 200 never reaches
      // SvgPicture, which would throw on decode.
      final contentType = (response.headers['content-type'] ?? '')
          .toLowerCase();
      if (!contentType.contains('svg')) return null;
      if (!looksLikeSvg(bytes)) return null;
      return bytes;
    } on Object {
      // Offline, DNS failure, timeout: the caller falls back to its own glyph.
      return null;
    }
  }

  /// Waits for a token, so a page that mounts fifty rows at once does not send
  /// fifty requests in the same millisecond.
  Future<void> _rateLimit() async {
    while (true) {
      final now = DateTime.now();
      _bucket.removeWhere((t) => now.difference(t) >= bucketInterval);
      if (_bucket.length < bucketCapacity) {
        _bucket.add(now);
        return;
      }
      final wait = bucketInterval - now.difference(_bucket.first);
      await Future<void>.delayed(wait.isNegative ? Duration.zero : wait);
    }
  }

  // ---------------------------------------------------------------------------
  // Disk cache
  // ---------------------------------------------------------------------------

  /// A cache file name that is readable in a directory listing and collision
  /// free: the source prefix plus the slug, already `[a-z0-9-]` by construction.
  File _cacheFile(String url) {
    final fromLobeHub = url.startsWith(lobeHubBase);
    final slug =
        (fromLobeHub
                ? url.substring(lobeHubBase.length)
                : url.substring(simpleIconsBase.length))
            .replaceAll(RegExp(r'\.svg$'), '');
    final prefix = fromLobeHub ? 'lobehub' : 'simpleicons';
    return File('$cacheDir${Platform.pathSeparator}${prefix}__$slug.svg');
  }

  Future<Uint8List?> _fromDisk(String url) async {
    final file = _cacheFile(url);
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > maxIconBytes) return null;
      // A cached file with no `<svg>` in it is a torn write from a previous
      // run; drop it so the next launch refetches instead of rendering nothing.
      if (!looksLikeSvg(bytes)) {
        await file.delete();
        return null;
      }
      return bytes;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _writeDisk(String url, Uint8List bytes) async {
    try {
      final dir = Directory(cacheDir);
      if (!await dir.exists()) await dir.create(recursive: true);
      final file = _cacheFile(url);
      final temp = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    } on FileSystemException {
      // Best effort: a failed cache write must never break the render.
    }
  }

  /// Drops the whole disk cache and the memory answers with it.
  Future<void> clearDiskCache() async {
    final dir = Directory(cacheDir);
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Nothing to recover from; the cache rebuilds itself.
    }
    _resolved.clear();
  }

  void dispose() => _client.close();
}

class _Candidate {
  final String url;
  final IconOrigin origin;

  const _Candidate(this.url, this.origin);
}

/// True when [bytes] begin with an `<svg>` root — enough to tell a real icon
/// from an HTML error page served under a `.svg` name.
bool looksLikeSvg(Uint8List bytes) {
  final head = String.fromCharCodes(bytes.take(400));
  return head.contains('<svg');
}

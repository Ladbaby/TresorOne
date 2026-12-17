/// Browsing the official MCP Registry.
///
/// The port of magpie's market for servers
/// (`internal/library/market.go` + `market_launch.go`), trimmed to what a
/// catalog card and an install in TresorOne need: the registry's live search, a
/// registry entry turned into a command line or a URL, and the values a user
/// still has to give it. No curated list, no shipped snapshot, no docker/OCI
/// packages — an OCI package is skipped, and with it magpie's docker-flag
/// safety filter (`market_docker.go`), which only exists to make a published
/// `docker run` line safe to run.
///
/// The default (no search) list comes from a crawl of the registry shipped in
/// magpie (`market_servers.json`, the ~500 most-starred servers). It is read
/// over HTTP at run time and cached under `<exe dir>/Tresor/`, so a new crawl
/// needs no release here and no list is compiled into the binary.
///
/// Pure decode off a JSON map, so every rule here is unit-tested without a
/// socket; [McpRegistryClient] is the only part that touches the network.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/catalog.dart';
import '../../models/mcp_server.dart'
    show McpServer, maxMcpNameLength, mcpNamePattern;

/// The registry's search endpoint.
const String mcpRegistryUrl =
    'https://registry.modelcontextprotocol.io/v0/servers';

/// How long one registry request may take. Magpie gives it a minute; a card
/// list is not worth pinning the UI for that long.
const Duration mcpRegistryTimeout = Duration(seconds: 20);

/// The most entries one request asks for (the registry's own cap).
const int mcpRegistryLimit = 100;

/// Where the popular list is read from: our own copy of a crawl of the
/// registry's most-starred servers (`assets/mcp_market.json` in this
/// repository).
///
/// The file is *not* a bundled Flutter asset on purpose: it is fetched at run
/// time and cached under `Tresor/`, so refreshing the list is a commit to that
/// file and nothing else — no release, no recompile. The seeded copy came from
/// magpie's `internal/library/market_servers.json`; its recipe is recorded in
/// the script we will add when the list next needs refreshing.
const String mcpPopularUrl =
    'https://raw.githubusercontent.com/Ladbaby/TresorOne/main/'
    'assets/mcp_market.json';

/// The directory the downloaded list is cached in, and its file name.
const String mcpPopularCacheFile = 'mcp-market.json';

/// Why a catalog request failed. [kind] is a machine tag the page localizes.
class CatalogException implements Exception {
  final String kind;

  /// The underlying error's text, for a log line — never shown as-is.
  final String? detail;

  const CatalogException(this.kind, {this.detail});

  @override
  String toString() =>
      'CatalogException($kind${detail == null ? '' : ': $detail'})';
}

/// Talks to the MCP Registry, and to the popular list's copy of it.
class McpRegistryClient {
  final http.Client _client;
  final String baseUrl;

  /// Where the downloaded popular list is cached (a file path), or null to
  /// keep it in memory only. [popular] reads it when the download fails and
  /// writes it after a successful one.
  final String? popularCachePath;

  /// Where the popular list is downloaded from.
  final String popularUrl;

  McpRegistryClient({
    http.Client? client,
    this.baseUrl = mcpRegistryUrl,
    this.popularUrl = mcpPopularUrl,
    this.popularCachePath,
  }) : _client = client ?? http.Client();

  /// The registry's most-starred servers, most first — the list the section
  /// shows before the user types anything.
  ///
  /// Read from [popularUrl] and decoded with the same rules as a live search.
  /// A cached copy ([popularCachePath]) is used when the download fails, and
  /// written after a good one; a failed download with a readable cache is not
  /// an error. Throws [CatalogException] when neither is available.
  Future<List<McpCatalogServer>> popular() async {
    var unreachable = true;
    try {
      final body = await _getText(Uri.parse(popularUrl));
      final rows = parsePopularSnapshot(body);
      // A body that is not a JSON array at all (an error page served with a
      // 200, say) is not a list with nothing in it: treat it as a failed
      // download and fall through to whatever was cached.
      if (rows != null) {
        final items = catalogServersFromSnapshot(rows);
        await _cachePopular(body);
        return items;
      }
      unreachable = false;
    } on CatalogException {
      // Fall through to the cache; rethrown below when there is none.
    }
    final cached = await _readCachedPopular();
    if (cached != null) return cached;
    if (unreachable) {
      throw const CatalogException(
        'offline',
        detail: 'popular list unavailable',
      );
    }
    throw const CatalogException(
      'badResponse',
      detail: 'popular list not a JSON array',
    );
  }

  Future<String> _getText(Uri uri) async {
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(mcpRegistryTimeout);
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
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<void> _cachePopular(String body) async {
    final path = popularCachePath;
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(body);
    } on FileSystemException {
      // A cache we could not write is only a slower next launch.
    }
  }

  Future<List<McpCatalogServer>?> _readCachedPopular() async {
    final path = popularCachePath;
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    try {
      if (!await file.exists()) return null;
      final body = await file.readAsString();
      final rows = parsePopularSnapshot(body);
      if (rows == null || rows.isEmpty) return null;
      return catalogServersFromSnapshot(rows);
    } on FileSystemException {
      return null;
    }
  }

  /// The registry's servers matching [query], best first.
  ///
  /// Throws [CatalogException] with `offline` when the network is unreachable
  /// and `badResponse` when the registry answers with something else.
  Future<List<McpCatalogServer>> search(String query) async {
    final uri = Uri.parse(baseUrl).replace(
      queryParameters: {
        'search': query.trim(),
        'limit': '$mcpRegistryLimit',
        'version': 'latest',
      },
    );
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(mcpRegistryTimeout);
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
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (e) {
      throw CatalogException('badResponse', detail: e.message);
    }
    if (decoded is! Map) {
      throw const CatalogException('badResponse', detail: 'not an object');
    }
    return catalogServersFromRegistry({
      for (final e in decoded.entries) '${e.key}': e.value,
    }, query: query);
  }

  void close() => _client.close();
}

/// The rows of a popular-list snapshot: a bare JSON array of registry
/// `server` objects (magpie's `market_servers.json`), in the order they were
/// crawled — most stars first.
///
/// Null when [body] is not a JSON array at all — an empty array is a valid
/// (if useless) list, an HTML error page is not.
List<Map<String, dynamic>>? parsePopularSnapshot(String body) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! List) return null;
  return [
    for (final row in decoded)
      if (row is Map) {for (final e in row.entries) '${e.key}': e.value},
  ];
}

/// Decodes a popular-list snapshot, keeping its order.
///
/// Unlike a live search this does not re-rank: the crawl is already ordered
/// by popularity, and a re-rank would put whatever happens to have an icon
/// first. Entries the decoder cannot turn into a command or a URL are skipped
/// (an OCI-only package, a templated remote), and a server listed twice is
/// offered once.
List<McpCatalogServer> catalogServersFromSnapshot(
  List<Map<String, dynamic>> rows,
) {
  final out = <McpCatalogServer>[];
  final seen = <String>{};
  for (final raw in rows) {
    final server = catalogServerFromRegistry(raw);
    if (server == null) continue;
    if (!seen.add(catalogServerKey(server))) continue;
    out.add(server);
  }
  return out;
}

/// Every server [body] lists, as catalog entries, best first.
///
/// The registry matches by name, so the response is ranked here: what is called
/// what was searched for comes first, then what says it is, with an icon and a
/// repository (magpie's `rank`). A server the registry marks anything other than
/// `active` is skipped, and the same server listed twice is offered once.
List<McpCatalogServer> catalogServersFromRegistry(
  Map<String, dynamic> body, {
  String query = '',
}) {
  final rows = body['servers'];
  if (rows is! List) return const [];
  final q = query.trim().toLowerCase();
  final scored = <McpCatalogServer>[];
  final seen = <String>{};
  for (final row in rows) {
    if (row is! Map) continue;
    final meta = row['_meta'];
    if (meta is Map) {
      final official = meta['io.modelcontextprotocol.registry/official'];
      if (official is Map) {
        final status = official['status'];
        if (status is String && status.isNotEmpty && status != 'active') {
          continue;
        }
      }
    }
    final raw = row['server'];
    if (raw is! Map) continue;
    final server = catalogServerFromRegistry({
      for (final e in raw.entries) '${e.key}': e.value,
    }, query: q);
    if (server == null) continue;
    if (!seen.add(catalogServerKey(server))) continue;
    scored.add(server);
  }
  // Stable: Dart's sort is not, so sort by (rank, index) through a decorated
  // list — two servers tying at the same score keep the registry's order.
  final indexed = [for (var i = 0; i < scored.length; i++) (i, scored[i])]
    ..sort((a, b) {
      final byRank = b.$2.rank.compareTo(a.$2.rank);
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// What one registry entry becomes in the catalog.
///
/// The port of magpie's `fromRegistry`: its remote when it has one it can reach
/// without asking first, else the package it is published as. Returns null when
/// the entry is neither (an OCI-only package, or one whose only remote is a
/// template, or a package it cannot start as written).
McpCatalogServer? catalogServerFromRegistry(
  Map<String, dynamic> raw, {
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  final hasRemote = _listOfMaps(raw['remotes']).isNotEmpty;
  final hasPkg = _listOfMaps(raw['packages']).isNotEmpty;
  final name = _str(raw['name']);
  if (name.isEmpty) return null;
  final title = _str(raw['title']);
  final description = _str(raw['description']);
  final website = _str(raw['websiteUrl']);
  final repoUrl = raw['repository'] is Map
      ? _str((raw['repository'] as Map)['url'])
      : '';
  final icons = [
    for (final ic in _listOfMaps(raw['icons']))
      if (_str(ic['src']).startsWith('https://')) _str(ic['src']),
  ];
  final publisher = _publisher(name, repoUrl);
  final repoOwner = _repoOwner(repoUrl, name);
  final short = shortServerName(name);
  final rank = registryRank(
    q,
    name: name,
    title: title,
    description: description,
    short: short,
    hasIcon: icons.isNotEmpty,
    hasRepo: repoUrl.isNotEmpty,
    hasRemote: hasRemote,
    hasPkg: hasPkg,
  );

  // A remote first: one an agent can reach with no sign-in and no template.
  for (final want in const ['streamable-http', 'sse']) {
    for (final rm in _listOfMaps(raw['remotes'])) {
      if (_str(rm['type']) != want) continue;
      final url = _str(rm['url']);
      if (!url.startsWith('https://') || url.contains('{')) continue;
      final headers = <String, String>{};
      final inputs = <McpCatalogInput>[];
      for (final h in _listOfMaps(rm['headers'])) {
        final key = _str(h['name']);
        if (key.isEmpty) continue;
        final value = _str(h['value']);
        if (value.isNotEmpty && !_placeholder.hasMatch(value)) {
          headers[key] = value;
        } else if (_flag(h['isRequired']) || _flag(h['isSecret'])) {
          inputs.add(
            McpCatalogInput(
              key: key,
              where: 'header',
              label: key,
              description: _str(h['description']),
              secret: _flag(h['isSecret']),
              required: _flag(h['isRequired']),
              format: value.isEmpty
                  ? '{}'
                  : value.replaceAll(_placeholder, '{}'),
            ),
          );
        }
      }
      return McpCatalogServer(
        id: name,
        name: short,
        title: title.isEmpty ? short : title,
        description: description,
        publisher: publisher,
        homepage: website.isEmpty ? repoUrl : website,
        icon: _iconFor(icons, repoOwner, publisher),
        transport: want == 'sse' ? 'sse' : 'http',
        url: url,
        headers: headers,
        inputs: inputs,
        rank: rank,
      );
    }
  }

  // Else the package it is published as, in the order magpie tries them.
  for (final want in const ['npm', 'pypi', 'oci']) {
    for (final pkg in _listOfMaps(raw['packages'])) {
      if (_str(pkg['registryType']) != want) continue;
      final identifier = _str(pkg['identifier']);
      if (identifier.isEmpty) continue;
      final transportType = pkg['transport'] is Map
          ? _str((pkg['transport'] as Map)['type'])
          : '';
      if (transportType.isNotEmpty && transportType != 'stdio') continue;
      // OCI packages are out of scope: their `docker run` options are the
      // publisher's, and magpie's filter for them is not ported.
      if (want == 'oci') continue;
      final line = launchLine(pkg);
      if (line == null) continue;
      final inputs = <McpCatalogInput>[...line.inputs];
      for (final e in _listOfMaps(pkg['environmentVariables'])) {
        if (!_flag(e['isRequired']) && !_flag(e['isSecret'])) continue;
        final key = _str(e['name']);
        if (key.isEmpty) continue;
        inputs.add(
          McpCatalogInput(
            key: key,
            where: 'env',
            label: key,
            description: _str(e['description']),
            secret: _flag(e['isSecret']),
            required: _flag(e['isRequired']),
          ),
        );
      }
      return McpCatalogServer(
        id: name,
        name: short,
        title: title.isEmpty ? short : title,
        description: description,
        publisher: publisher,
        homepage: website.isEmpty ? repoUrl : website,
        icon: _iconFor(icons, repoOwner, publisher),
        transport: 'stdio',
        command: line.command,
        args: line.args,
        inputs: inputs,
        rank: rank,
      );
    }
  }
  return null;
}

final RegExp _placeholder = RegExp(r'\{[^{}]*\}');

final RegExp _nameStrip = RegExp(r'[^A-Za-z0-9_-]+');

/// The last segment of a registry name, as the library would call it.
///
/// `io.github.upstash/context7-mcp` is `context7` (magpie's `shortName`).
String shortServerName(String registryName) {
  var n = registryName;
  final slash = n.lastIndexOf('/');
  if (slash >= 0) n = n.substring(slash + 1);
  n = n.toLowerCase();
  final original = n;
  for (final p in const ['mcp-server-', 'server-', 'mcp-']) {
    if (n.startsWith(p)) {
      n = n.substring(p.length);
      break;
    }
  }
  for (final s in const ['-mcp-server', '-mcp', '-server', '_mcp', '.mcp']) {
    if (n.endsWith(s)) {
      n = n.substring(0, n.length - s.length);
      break;
    }
  }
  if (n.isEmpty) n = original;
  // Keep only what a server name may carry, then trim the edges.
  n = n.replaceAll(_nameStrip, '-');
  n = n.replaceAll(RegExp(r'^[-_]+|[-_]+$'), '');
  if (n.length > maxMcpNameLength) {
    n = n.substring(0, maxMcpNameLength);
    n = n.replaceAll(RegExp(r'[-_]+$'), '');
  }
  if (n.isEmpty || !mcpNamePattern.hasMatch(n)) return 'server';
  return n;
}

/// The registry's relevance for [q], magpie's `rank`.
int registryRank(
  String q, {
  required String name,
  required String title,
  required String description,
  required String short,
  required bool hasIcon,
  required bool hasRepo,
  bool hasRemote = false,
  bool hasPkg = false,
}) {
  var s = 0;
  final shortLow = short.toLowerCase();
  final titleLow = title.toLowerCase();
  final descLow = description.toLowerCase();
  if (q.isEmpty) {
    s = 0;
  } else if (shortLow == q || titleLow == q) {
    s += 100;
  } else if (shortLow.contains(q)) {
    s += 40;
  }
  if (q.isNotEmpty) {
    if (titleLow.contains(q)) s += 20;
    if (descLow.contains(q)) s += 10;
  }
  if (hasIcon) s += 8;
  if (hasRepo) s += 5;
  // A remote an agent can reach with a key it already has is handier than a
  // package that has to be downloaded, and one published both ways more than a
  // local-only one; magpie's own weighting (`rank`).
  if (hasRemote) s += 6;
  if (hasPkg) s += 3;
  // Wrappers around other people's servers, offered below the servers
  // themselves so the list leads with the publisher.
  if (name.startsWith('ai.smithery/')) s -= 60;
  return s;
}

/// The GitHub owner a registry entry belongs to, from its repository URL or,
/// failing that, from an `io.github.<owner>/…` name.
String _repoOwner(String repoUrl, String registryName) {
  final m = RegExp(r'^https?://github\.com/([^/]+)').firstMatch(repoUrl.trim());
  if (m != null) return m.group(1)!;
  if (registryName.startsWith('io.github.')) {
    final rest = registryName.substring('io.github.'.length);
    final slash = rest.indexOf('/');
    if (slash > 0) return rest.substring(0, slash);
  }
  return '';
}

/// The picture a catalog server shows: the registry's icon when it names one,
/// else its GitHub owner's avatar (magpie's `fromRegistry`).
String _iconFor(List<String> icons, String owner, String publisher) {
  if (icons.isNotEmpty) return icons.first;
  if (owner.isNotEmpty) return githubAvatar(owner);
  return '';
}

String _publisher(String name, String repoUrl) {
  final owner = _githubOwner(repoUrl);
  if (owner.isNotEmpty) return owner;
  final rest = name.startsWith('io.github.') && name.length > 10
      ? name.substring(10)
      : name;
  final slash = rest.indexOf('/');
  final ns = slash < 0 ? rest : rest.substring(0, slash);
  final parts = ns.split('.').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  return parts.reversed.join('.');
}

String _githubOwner(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return '';
  if (uri.host != 'github.com' && uri.host != 'www.github.com') return '';
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  return segments.isEmpty ? '' : segments.first;
}

/// One package's start line, as [launchLine] found it.
class PackageLaunch {
  final String command;
  final List<String> args;

  /// Arguments the package needs from the user.
  final List<McpCatalogInput> inputs;

  const PackageLaunch({
    required this.command,
    required this.args,
    this.inputs = const [],
  });
}

/// The argument tokens one `runtimeArguments` / `packageArguments` entry writes
/// on the line, and whether it is required but has no value.
///
/// The port of magpie's `registryArg.tokens`: a value the registry gives is
/// used, a placeholder counts as no value, and a required one with no value is
/// left for the user.
(List<String>, bool) _tokens(Map<String, dynamic> a) {
  final type = _str(a['type']);
  final name = _str(a['name']);
  final required = _flag(a['isRequired']);
  var value = _str(a['value']);
  if (value.isEmpty) value = _str(a['default']);
  if (_placeholder.hasMatch(value)) value = '';
  if (value.isNotEmpty) {
    if (type == 'named') return ([name, value], false);
    return ([value], false);
  }
  return (const [], required);
}

/// uvx's own options, with whether each takes a value (magpie's `uvOpts`).
const _uvOpts = <String, bool>{
  '--from': true,
  '--with': true,
  '-w': true,
  '--with-editable': true,
  '--with-requirements': true,
  '-p': true,
  '--python': true,
  '--prerelease': true,
  '--index': true,
  '--index-url': true,
  '-i': true,
  '--extra-index-url': true,
  '--default-index': true,
  '--resolution': true,
  '--constraints': true,
  '-c': true,
  '--overrides': true,
  '--isolated': false,
  '--refresh': false,
  '--offline': false,
  '-q': false,
  '--quiet': false,
  '-n': false,
  '--no-cache': false,
  '--no-config': false,
};

/// npx's own options (magpie's `npxOpts`).
const _npxOpts = <String, bool>{
  '-p': true,
  '--package': true,
  '-y': false,
  '--yes': false,
};

bool _isRuntimeOption(
  Map<String, bool> opts,
  Map<String, dynamic> a,
  List<String> toks,
) {
  if (toks.isEmpty) return false;
  if (_str(a['type']) == 'named') return opts.containsKey(_str(a['name']));
  return opts.containsKey(toks.first);
}

/// The command and arguments that start package [pkg], and the arguments it
/// leaves to the user. Null when the package cannot be started as published
/// (a required named argument with no value).
///
/// The port of magpie's `launchLine` for `npm` and `pypi` (`market_launch.go`):
/// the runtime's own options go before the package, the program's go after it.
/// Magpie also consults the executables a package ships (a crawl's `bins`) so a
/// package whose binary is not named after it still starts; the registry does
/// not say, so nothing is guessed here and the line is what the publisher gave.
PackageLaunch? launchLine(Map<String, dynamic> pkg) {
  final type = _str(pkg['registryType']);
  final identifier = _str(pkg['identifier']);
  final rt = <String>[];
  final opts = <String>[];
  final prog = <String>[];
  for (final a in _listOfMaps(pkg['runtimeArguments'])) {
    final (toks, need) = _tokens(a);
    if (need) return null;
    final runtime = switch (type) {
      'pypi' => _uvOpts,
      'npm' => _npxOpts,
      _ => const <String, bool>{},
    };
    if (runtime.isNotEmpty && _isRuntimeOption(runtime, a, toks)) {
      opts.addAll(toks);
    } else {
      prog.addAll(toks);
    }
    rt.addAll(toks);
  }
  final pa = <String>[];
  final inputs = <McpCatalogInput>[];
  final args = _listOfMaps(pkg['packageArguments']);
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    final (toks, need) = _tokens(a);
    if (toks.isNotEmpty) {
      pa.addAll(toks);
    } else if (need && _str(a['type']) == 'named') {
      return null; // a named argument with no value we cannot fill
    } else if (need) {
      var label = _str(a['valueHint']);
      if (label.isEmpty) label = 'Argument ${i + 1}';
      inputs.add(
        McpCatalogInput(
          key: 'arg$i',
          where: 'arg',
          label: label,
          description: _str(a['description']),
          required: true,
        ),
      );
    }
  }
  switch (type) {
    case 'npm':
      final line = _npxLine(identifier, opts, prog, pa);
      if (line == null) return null;
      return PackageLaunch(command: 'npx', args: line, inputs: inputs);
    case 'pypi':
      final line = _uvxLine(identifier, opts, prog, pa);
      if (line == null) return null;
      return PackageLaunch(command: 'uvx', args: line, inputs: inputs);
    default:
      return null;
  }
}

/// `npx -y [--package pkg] <command> args…` (magpie's `npxLine`).
List<String>? _npxLine(
  String identifier,
  List<String> opts,
  List<String> prog,
  List<String> pa,
) {
  final line = <String>[...opts, identifier, ...prog, ...pa];
  var pkg = '';
  var i = 0;
  while (i < line.length) {
    final a = line[i];
    if (a == '-y' || a == '--yes') {
      i++;
    } else if ((a == '-p' || a == '--package') && i + 1 < line.length) {
      pkg = line[i + 1];
      i += 2;
    } else if (a.startsWith('--package=')) {
      pkg = a.substring('--package='.length);
      i++;
    } else {
      break;
    }
  }
  if (i >= line.length) return null;
  final exe = line[i];
  final rest = line.sublist(i + 1);
  final out = <String>['-y'];
  if (pkg.isNotEmpty && exe != _lastPart(pkg)) {
    out.addAll(['--package', pkg]);
  }
  out.add(exe);
  out.addAll(rest);
  return out;
}

/// `uvx [options] [--from spec] <executable> args…` (magpie's `uvxLine`).
List<String>? _uvxLine(
  String identifier,
  List<String> opts,
  List<String> prog,
  List<String> pa,
) {
  final line = <String>[...opts, identifier, ...prog, ...pa];
  final head = <String>[];
  var spec = '';
  var i = 0;
  while (i < line.length) {
    final a = line[i];
    final takes = _uvOpts[a];
    if (takes == null) break;
    if (takes && i + 1 < line.length) {
      if (a == '--from') {
        spec = line[i + 1];
      } else {
        head.addAll([a, line[i + 1]]);
      }
      i += 2;
      continue;
    }
    head.add(a);
    i++;
  }
  if (i >= line.length) return null;
  final exe = line[i];
  final rest = line.sublist(i + 1);
  if (spec.isNotEmpty && spec != exe) head.addAll(['--from', spec]);
  return [...head, exe, ...rest];
}

String _lastPart(String p) {
  final slash = p.lastIndexOf('/');
  return slash < 0 ? p : p.substring(slash + 1);
}

/// A server's identity for "the library already has this one".
///
/// The port of magpie's `serverKey`: a remote by its URL, a local one by its
/// command and package — `npx -y @playwright/mcp@latest` and
/// `npx -y @playwright/mcp` are the same server.
String catalogServerKey(McpCatalogServer s) => _serverKey(
  remote: s.isRemote,
  url: s.url,
  command: s.command,
  args: s.args,
);

/// The same key for a server the library already holds, so a catalog card can
/// say it is added.
String libraryServerKey(McpServer s) => _serverKey(
  remote: s.isRemote,
  url: s.url,
  command: s.command,
  args: s.args,
);

String _serverKey({
  required bool remote,
  required String url,
  required String command,
  required List<String> args,
}) {
  if (remote) {
    var out = url.toLowerCase();
    while (out.endsWith('/')) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }
  return 'stdio $command ${localPackageOf(command, args)}'.trim();
}

/// The package a local server's commandline starts (magpie's `packageOf`).
String localPackageOf(String command, List<String> args) {
  final uv = _lastPart(command) == 'uvx';
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (uv && a != '--from' && _uvOpts[a] != null) {
      i++; // the option's value is not the package
      continue;
    }
    if (a.isEmpty || a.startsWith('-') || a == 'run') continue;
    var pkg = a;
    final at = pkg.lastIndexOf('@');
    if (at > 0) pkg = pkg.substring(0, at);
    return pkg;
  }
  return '';
}

/// [server] with the user's [values] filled in.
///
/// The port of magpie's `filledServer`: an env value goes in `env`, a header
/// value keeps the publisher's `format` around it, and an argument is appended
/// (with a leading `~` expanded to the home directory, since the agents
/// receive the value they were given and would not expand it themselves). A
/// blank optional value is skipped.
McpCatalogServer filledCatalogServer(
  McpCatalogServer server,
  Map<String, String> values, {
  String? home,
}) {
  var args = [...server.args];
  final env = <String, String>{};
  final headers = {...server.headers};
  for (final input in server.inputs) {
    final raw = (values[input.key] ?? '').trim();
    if (raw.isEmpty) continue;
    if (input.isEnv) {
      env[input.key] = raw;
    } else if (input.isHeader) {
      headers[input.key] = input.apply(raw);
    } else {
      args.add(_expandHome(raw, home));
    }
  }
  return server.copyWith(args: args, headers: headers, env: env);
}

String _expandHome(String p, String? home) {
  if (!p.startsWith('~')) return p;
  final rest = p.substring(1);
  if (rest.isNotEmpty && rest[0] != '/' && rest[0] != r'\') return p;
  final h =
      home ??
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      '';
  if (h.isEmpty) return p;
  return '$h$rest';
}

String _str(Object? raw) => raw is String ? raw.trim() : '';

bool _flag(Object? raw) => raw == true;

List<Map<String, dynamic>> _listOfMaps(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e is Map) {for (final kv in e.entries) '${kv.key}': kv.value},
  ];
}

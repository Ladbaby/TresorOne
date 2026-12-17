/// Browsing skills.sh: its most-installed skills and its search.
///
/// The port of magpie's skills market (`internal/library/market.go:1311-1495`),
/// trimmed to what the Discover section needs: the list on its front page, its
/// search API, and a skill's own description read off the skill's page. Nothing
/// is cached on disk — the provider keeps the popular list for the session.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/catalog.dart';
import 'mcp_registry.dart' show CatalogException;

/// skills.sh.
const String skillsShUrl = 'https://www.skills.sh';

/// How long one skills.sh request may take.
const Duration skillsShTimeout = Duration(seconds: 20);

/// The most results one search asks for.
const int skillsShSearchLimit = 200;

/// How many skill pages one description pass reads, and how many at once.
const int maxSkillDescriptions = 60;
const int skillDescriptionConcurrency = 6;

/// A GitHub repository looks like `owner/repo`.
final RegExp skillsShRepoPattern = RegExp(r'^[\w.-]+/[\w.-]+$');

/// Talks to skills.sh.
class SkillsShClient {
  final http.Client _client;
  final String baseUrl;

  SkillsShClient({http.Client? client, this.baseUrl = skillsShUrl})
    : _client = client ?? http.Client();

  /// The skills skills.sh's front page counts most, then the ones its trending
  /// page lists that aren't among them.
  ///
  /// Throws [CatalogException] when the front page cannot be read.
  Future<List<SkillsCatalogEntry>> popular() async {
    final front = parseSkillsShList(await _get('$baseUrl/'));
    // The trending page is a bonus: when it fails, the front page's list is
    // still worth showing.
    List<SkillsCatalogEntry> trending = const [];
    try {
      trending = parseSkillsShList(await _get('$baseUrl/trending'));
    } on CatalogException {
      trending = const [];
    }
    final seen = {for (final e in front) e.id};
    return [
      ...front,
      for (final e in trending)
        if (seen.add(e.id))
          // a trending skill's count is its recent installs, not all of them
          SkillsCatalogEntry(
            id: e.id,
            source: e.source,
            skillId: e.skillId,
            name: e.name,
            installs: 0,
            official: e.official,
          ),
    ];
  }

  /// The skills skills.sh's search finds for [query].
  Future<List<SkillsCatalogEntry>> search(String query) async {
    final uri = Uri.parse('$baseUrl/api/search').replace(
      queryParameters: {'q': query.trim(), 'limit': '$skillsShSearchLimit'},
    );
    final body = await _getJson(uri);
    return parseSkillsShSearch(body);
  }

  /// The description each of [ids] carries on its skills.sh page.
  ///
  /// Only the first [maxSkillDescriptions] are read, [skillDescriptionConcurrency]
  /// at a time; a page that fails is simply left out.
  Future<Map<String, String>> descriptions(List<String> ids) async {
    final wanted = ids.take(maxSkillDescriptions).toList();
    final out = <String, String>{};
    for (var i = 0; i < wanted.length; i += skillDescriptionConcurrency) {
      final batch = wanted.skip(i).take(skillDescriptionConcurrency);
      final results = await Future.wait(
        batch.map((id) async {
          final desc = await _descriptionFor(id);
          return (id, desc);
        }),
      );
      for (final (id, desc) in results) {
        if (desc.isNotEmpty) out[id] = desc;
      }
    }
    return out;
  }

  Future<String> _descriptionFor(String id) async {
    // id is "owner/repo/skillId" — the owner/repo may itself contain slashes
    // only in the two places we split it, so the last slash separates the skill.
    final cut = id.lastIndexOf('/');
    if (cut <= 0) return '';
    final repo = id.substring(0, cut);
    final skill = id.substring(cut + 1);
    if (!skillsShRepoPattern.hasMatch(repo) || skill.isEmpty) return '';
    try {
      final html = await _get('$baseUrl/$repo/${Uri.encodeComponent(skill)}');
      return parseMetaDescription(html);
    } on CatalogException {
      return '';
    }
  }

  Future<String> _get(String url) async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.parse(url), headers: const {'Accept': 'text/html'})
          .timeout(skillsShTimeout);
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

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(skillsShTimeout);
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
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) {
        return {for (final e in decoded.entries) '${e.key}': e.value};
      }
    } on FormatException catch (e) {
      throw CatalogException('badResponse', detail: e.message);
    }
    throw const CatalogException('badResponse', detail: 'not an object');
  }

  void close() => _client.close();
}

/// The list of skills a skills.sh page carries in its data.
///
/// The list is embedded in the page as JSON inside a JS string, its quotes
/// escaped; magpie reads it the same way (`skillsShList`).
List<SkillsCatalogEntry> parseSkillsShList(String html) {
  const key = r'initialSkills\":';
  final at = html.indexOf(key);
  if (at < 0) {
    throw const CatalogException(
      'badResponse',
      detail: "skills.sh's page has no list of skills",
    );
  }
  final body = html
      .substring(at + key.length)
      .replaceAll(r'\\', r'\')
      .replaceAll(r'\"', '"');
  try {
    final decoded = jsonDecode(_firstJsonValue(body));
    if (decoded is! List) {
      throw const CatalogException(
        'badResponse',
        detail: 'list is not an array',
      );
    }
    return _entriesFrom(decoded);
  } on FormatException catch (e) {
    throw CatalogException('badResponse', detail: e.message);
  }
}

/// The skills a search response lists.
List<SkillsCatalogEntry> parseSkillsShSearch(Map<String, dynamic> body) {
  final skills = body['skills'];
  if (skills is! List) return const [];
  return _entriesFrom(skills);
}

List<SkillsCatalogEntry> _entriesFrom(List raw) {
  final out = <SkillsCatalogEntry>[];
  for (final e in raw) {
    if (e is! Map) continue;
    final source = '${e['source'] ?? ''}';
    final skillId = '${e['skillId'] ?? ''}';
    if (skillId.isEmpty || !skillsShRepoPattern.hasMatch(source)) continue;
    final name = '${e['name'] ?? ''}';
    out.add(
      SkillsCatalogEntry(
        id: '$source/$skillId',
        source: source,
        skillId: skillId,
        name: name.isEmpty ? skillId : name,
        installs: switch (e['installs']) {
          final int n => n,
          final num n => n.toInt(),
          final String s => int.tryParse(s) ?? 0,
          _ => 0,
        },
        official: e['isOfficial'] == true,
      ),
    );
  }
  return out;
}

/// Just the JSON value at the start of [text], so trailing page markup does not
/// break the decode. Tracks string state so a `]` inside a value is not the end.
String _firstJsonValue(String text) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == r'\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '[' || c == '{') {
      depth++;
    } else if (c == ']' || c == '}') {
      depth--;
      if (depth == 0) return text.substring(0, i + 1);
    }
  }
  return text;
}

/// The page's own description, from its `<meta name="description">`.
///
/// magpie's `metaDescRe` only matches `name` before `content`; sites write both
/// orders, so both are read here.
String parseMetaDescription(String html) {
  final patterns = [
    RegExp(
      r'''<meta[^>]+name=["']description["'][^>]*content=["']([^"']*)["']''',
      caseSensitive: false,
    ),
    RegExp(
      r'''<meta[^>]+content=["']([^"']*)["'][^>]*name=["']description["']''',
      caseSensitive: false,
    ),
  ];
  for (final re in patterns) {
    final m = re.firstMatch(html);
    if (m != null) {
      final text = _collapse(unescapeHtml(m.group(1) ?? ''));
      if (text.isNotEmpty) return text;
    }
  }
  return '';
}

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The HTML entities a description uses in practice.
String unescapeHtml(String s) {
  const named = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
    '#39': "'",
    '#x27': "'",
    '#x2F': '/',
    '#47': '/',
  };
  return s.replaceAllMapped(RegExp(r'&(#[xX]?[0-9a-fA-F]+|[a-zA-Z]+);'), (m) {
    final raw = m.group(1)!;
    final lower = raw.toLowerCase();
    if (named.containsKey(lower)) return named[lower]!;
    int? code;
    if (lower.startsWith('#x')) {
      code = int.tryParse(lower.substring(2), radix: 16);
    } else if (raw.startsWith('#')) {
      code = int.tryParse(raw.substring(1));
    } else {
      code = null;
    }
    if (code != null && code > 0 && code <= 0x10FFFF) {
      try {
        return String.fromCharCode(code);
      } on Object {
        return m.group(0)!;
      }
    }
    return m.group(0)!;
  });
}

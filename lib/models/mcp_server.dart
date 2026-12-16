/// The MCP server library's data types.
///
/// A server is either a command an agent starts (stdio) or a URL it reaches
/// (http, sse). TresorOne keeps one entry per server in its own index
/// (`<exe dir>/mcp/servers.json`) and writes it into each ticked agent's own
/// config file, in the shape that agent reads.
///
/// Ported from magpie's `internal/library/mcp.go` (the `Server` struct and its
/// `check`), trimmed to what a client that only writes config files needs:
/// no OAuth app, no accounts, no hub routing, no per-machine start.
library;

/// How an agent reaches a server.
enum McpTransport {
  /// A program the agent starts and speaks newline-delimited JSON-RPC to.
  stdio,

  /// Streamable HTTP.
  http,

  /// A plain Server-Sent-Events endpoint.
  sse;

  String get wire => name;

  static McpTransport parse(String raw) => switch (raw) {
    'http' => McpTransport.http,
    'sse' => McpTransport.sse,
    _ => McpTransport.stdio,
  };
}

/// The longest a server's note may be, in characters. Matches magpie's
/// `maxNote`.
const int maxMcpNoteLength = 200;

/// The longest a server's name may be. Matches magpie's `nameRe`.
const int maxMcpNameLength = 64;

/// Magpie's server name rule: letters, digits, `-` and `_`, starting with a
/// letter or a digit. The name is what agents call the server by, so it also
/// has to survive being a JSON key and a TOML table segment.
final RegExp mcpNamePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

/// One MCP server, as the library holds it.
class McpServer {
  /// What agents call it by. Its primary key, case-insensitive.
  final String name;

  final McpTransport transport;

  /// stdio: the program to start.
  final String command;

  /// stdio: the program's arguments.
  final List<String> args;

  /// stdio: environment variables given to the process.
  final Map<String, String> env;

  /// http/sse: where the server lives.
  final String url;

  /// http/sse: headers sent on every request.
  final Map<String, String> headers;

  /// Target ids the server is given to, sorted and de-duplicated.
  final List<String> agents;

  /// The user's own word on what the server is for. Never written to an agent.
  final String note;

  /// Turned off in the library: no agent is given it. [paused] remembers which
  /// agents had it, so turning it back on does not start from nothing.
  final bool hidden;

  final List<String> paused;

  const McpServer({
    required this.name,
    this.transport = McpTransport.stdio,
    this.command = '',
    this.args = const [],
    this.env = const {},
    this.url = '',
    this.headers = const {},
    this.agents = const [],
    this.note = '',
    this.hidden = false,
    this.paused = const [],
  });

  /// True when the server is reached by URL.
  bool get isRemote =>
      transport == McpTransport.http || transport == McpTransport.sse;

  /// One line for a row's address sub-line.
  String get display {
    if (isRemote) return url;
    return [command, ...args].where((p) => p.isNotEmpty).join(' ');
  }

  McpServer copyWith({
    String? name,
    McpTransport? transport,
    String? command,
    List<String>? args,
    Map<String, String>? env,
    String? url,
    Map<String, String>? headers,
    List<String>? agents,
    String? note,
    bool? hidden,
    List<String>? paused,
  }) => McpServer(
    name: name ?? this.name,
    transport: transport ?? this.transport,
    command: command ?? this.command,
    args: args ?? this.args,
    env: env ?? this.env,
    url: url ?? this.url,
    headers: headers ?? this.headers,
    agents: agents ?? this.agents,
    note: note ?? this.note,
    hidden: hidden ?? this.hidden,
    paused: paused ?? this.paused,
  );

  /// True when this server, as an agent's entry, is the same one as [other].
  ///
  /// Compares what an agent is actually given: the transport and its address.
  /// The note and the agent list are ours alone, so a change to either is not a
  /// reason to rewrite somebody's config file.
  bool sameEntryAs(McpServer other) {
    if (transport != other.transport) return false;
    if (isRemote) return url == other.url && _sameMap(headers, other.headers);
    return command == other.command &&
        _sameList(args, other.args) &&
        _sameMap(env, other.env);
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameMap(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'transport': transport.wire,
    if (command.isNotEmpty) 'command': command,
    if (args.isNotEmpty) 'args': args,
    if (env.isNotEmpty) 'env': env,
    if (url.isNotEmpty) 'url': url,
    if (headers.isNotEmpty) 'headers': headers,
    if (agents.isNotEmpty) 'agents': agents,
    if (note.isNotEmpty) 'note': note,
    if (hidden) 'hidden': true,
    if (paused.isNotEmpty) 'paused': paused,
  };

  static McpServer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = '${raw['name'] ?? ''}';
    if (name.isEmpty) return null;
    return McpServer(
      name: name,
      transport: McpTransport.parse('${raw['transport'] ?? ''}'),
      command: '${raw['command'] ?? ''}',
      args: _stringList(raw['args']),
      env: _stringMap(raw['env']),
      url: '${raw['url'] ?? ''}',
      headers: _stringMap(raw['headers']),
      agents: _stringList(raw['agents']),
      note: '${raw['note'] ?? ''}',
      hidden: raw['hidden'] == true,
      paused: _stringList(raw['paused']),
    );
  }

  static List<String> _stringList(Object? raw) =>
      raw is List ? [for (final e in raw) '$e'] : const [];

  static Map<String, String> _stringMap(Object? raw) {
    if (raw is! Map) return const {};
    return {for (final e in raw.entries) '${e.key}': '${e.value}'};
  }
}

/// What was wrong with a server the user tried to save.
///
/// [kind] doubles as a message tag: the page turns it into localization copy.
class McpServerException implements Exception {
  final String kind;

  /// The offending detail, when there is one (the name, the url).
  final String? detail;

  const McpServerException(this.kind, [this.detail]);

  @override
  String toString() =>
      'McpServerException($kind${detail == null ? '' : ': $detail'})';
}

/// Checks [server] the way magpie's `Server.check` does, and returns the
/// normalized copy: fields that do not belong to the transport are cleared,
/// blank env/header keys are dropped, agents are sorted and de-duplicated.
///
/// Throws [McpServerException] with the kind the editor reports:
/// `nameEmpty`, `nameBad`, `commandEmpty`, `urlBad`, `noteLong`.
McpServer validateMcpServer(McpServer server) {
  final name = server.name.trim();
  if (name.isEmpty) throw const McpServerException('nameEmpty');
  if (name.length > maxMcpNameLength || !mcpNamePattern.hasMatch(name)) {
    throw McpServerException('nameBad', name);
  }

  final command = server.command.trim();
  final url = server.url.trim();

  late final McpServer out;
  switch (server.transport) {
    case McpTransport.stdio:
      if (command.isEmpty) throw McpServerException('commandEmpty', name);
      out = server.copyWith(command: command, url: '', headers: const {});
    case McpTransport.http:
    case McpTransport.sse:
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        throw McpServerException('urlBad', name);
      }
      out = server.copyWith(
        command: '',
        args: const [],
        env: const {},
        url: url,
      );
  }

  final note = out.note.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (note.length > maxMcpNoteLength) {
    throw McpServerException('noteLong', name);
  }

  final trimmedName = out.copyWith(name: name, note: note);
  final agents = {...trimmedName.agents}.toList()..sort();
  return trimmedName.copyWith(
    agents: agents,
    env: _cleanMap(trimmedName.env),
    headers: _cleanMap(trimmedName.headers),
  );
}

/// Drops entries with a blank key, and trims keys.
Map<String, String> _cleanMap(Map<String, String> raw) {
  final out = <String, String>{};
  for (final e in raw.entries) {
    final key = e.key.trim();
    if (key.isEmpty) continue;
    out[key] = e.value;
  }
  return out;
}

/// `servers.json` — the whole index.
///
/// Lives inside the library folder, so a folder a user backs up or copies to
/// another machine carries its own index. Mirrors [SkillsSnapshot].
class McpServersSnapshot {
  static const int currentVersion = 1;

  final List<McpServer> servers;

  const McpServersSnapshot({this.servers = const []});

  static const empty = McpServersSnapshot();

  /// The server named [name], matched case-insensitively.
  McpServer? serverFor(String name) {
    final key = name.toLowerCase();
    for (final s in servers) {
      if (s.name.toLowerCase() == key) return s;
    }
    return null;
  }

  McpServersSnapshot withServer(McpServer server) {
    final key = server.name.toLowerCase();
    return McpServersSnapshot(
      servers: [
        for (final s in servers)
          if (s.name.toLowerCase() != key) s,
        server,
      ],
    );
  }

  McpServersSnapshot without(String name) {
    final key = name.toLowerCase();
    return McpServersSnapshot(
      servers: [
        for (final s in servers)
          if (s.name.toLowerCase() != key) s,
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'version': currentVersion,
    'servers': [for (final s in servers) s.toJson()],
  };

  static McpServersSnapshot fromJson(Map<String, Object?> json) {
    final raw = json['servers'];
    if (raw is! List) return empty;
    final out = <McpServer>[];
    for (final entry in raw) {
      final parsed = McpServer.fromJson(entry);
      if (parsed != null) out.add(parsed);
    }
    return McpServersSnapshot(servers: out);
  }
}

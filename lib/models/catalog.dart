/// The templates' catalog entries: MCP servers the official registry lists, and
/// skills skills.sh counts.
///
/// Neither is ever persisted: a catalog entry is what the Discover sections
/// show, and installing one copies its fields into the library the page already
/// owns. Hand-written classes for the same reason the library models are
/// (`lib/models/mcp_server.dart`, `lib/models/skill.dart`): no codegen.
library;

/// One value a catalog server needs before it can be added: an environment
/// variable, a header, or a command-line argument.
///
/// The port of magpie's `Input` (`internal/library/market.go:38`).
class McpCatalogInput {
  /// Where the value goes: the env var's name, the header's name, or `arg<i>`.
  final String key;

  /// `env`, `header` or `arg`.
  final String where;

  /// What the field is called on the install dialog.
  final String label;

  /// Where the value comes from, in the publisher's words.
  final String description;

  /// A hint for the text field when it is empty.
  final String placeholder;

  /// True when the value is a secret, so the field is masked.
  final bool secret;

  /// True when the server will not start without it.
  final bool required;

  /// For a header: the value around the input, `Bearer {}`. Empty means `{}`.
  final String format;

  const McpCatalogInput({
    required this.key,
    required this.where,
    required this.label,
    this.description = '',
    this.placeholder = '',
    this.secret = false,
    this.required = false,
    this.format = '',
  });

  bool get isEnv => where == 'env';
  bool get isHeader => where == 'header';
  bool get isArg => where == 'arg';

  /// The header value [value] makes, or the value itself for env/arg.
  String apply(String value) {
    if (!isHeader) return value;
    final f = format.isEmpty ? '{}' : format;
    return f.replaceFirst('{}', value);
  }
}

/// One server the MCP Registry offers.
///
/// The port of magpie's `MarketServer`, with only the fields a catalog card and
/// an install need: no featured/popular flags (the catalog is the registry's
/// search alone), no sign-in, no hub.
class McpCatalogServer {
  /// The registry name, e.g. `io.github.upstash/context7-mcp`.
  final String id;

  /// What the library would call it — [shortServerName] of [id].
  final String name;

  final String title;
  final String description;

  /// The organization that publishes it.
  final String publisher;

  /// Its project page, when the registry names one.
  final String homepage;

  /// The picture to show for it: the registry's own icon, or its GitHub
  /// owner's avatar when the registry names neither (magpie's `m.Icon`).
  final String icon;

  /// `stdio`, `http` or `sse`.
  final String transport;

  /// stdio: the program to start (`npx` or `uvx`).
  final String command;

  /// stdio: its arguments.
  final List<String> args;

  /// stdio: environment variables the user gave it.
  final Map<String, String> env;

  /// http/sse: the endpoint.
  final String url;

  /// Headers whose value the publisher fixed (no placeholder).
  final Map<String, String> headers;

  /// Values the user has to give it before it can be added.
  final List<McpCatalogInput> inputs;

  /// The registry's relevance score for the search that found it.
  final int rank;

  const McpCatalogServer({
    required this.id,
    required this.name,
    required this.title,
    required this.description,
    this.publisher = '',
    this.homepage = '',
    this.icon = '',
    required this.transport,
    this.command = '',
    this.args = const [],
    this.env = const {},
    this.url = '',
    this.headers = const {},
    this.inputs = const [],
    this.rank = 0,
  });

  bool get isRemote => transport != 'stdio';

  /// True when installing it has to ask the user something first.
  bool get needsInputs => inputs.isNotEmpty;

  /// True when at least one input must be filled in.
  bool get hasRequiredInput => inputs.any((i) => i.required);

  /// The one line under a card's title: the command it runs, or its URL.
  String get display {
    if (isRemote) return url;
    if (args.isEmpty) return command;
    return '$command ${args.join(' ')}';
  }

  /// What the badge on a card says: the runtime, or that it is remote.
  String get badge {
    if (!isRemote) return command.isEmpty ? 'stdio' : command;
    return transport;
  }

  McpCatalogServer copyWith({
    List<String>? args,
    Map<String, String>? env,
    String? url,
    Map<String, String>? headers,
    int? rank,
  }) => McpCatalogServer(
    id: id,
    name: name,
    title: title,
    description: description,
    publisher: publisher,
    homepage: homepage,
    icon: icon,
    transport: transport,
    command: command,
    args: args ?? this.args,
    env: env ?? this.env,
    url: url ?? this.url,
    headers: headers ?? this.headers,
    inputs: inputs,
    rank: rank ?? this.rank,
  );
}

/// One skill skills.sh lists.
///
/// The port of magpie's `MarketSkill`, trimmed to what a row shows: no featured
/// flag (there is no curated list), no repository grouping.
class SkillsCatalogEntry {
  /// `source/skillId`, the row's identity.
  final String id;

  /// The GitHub repository, `owner/repo`.
  final String source;

  /// The skill's folder inside the repository.
  final String skillId;

  /// The skill's own name.
  final String name;

  /// How often it was installed. 0 when skills.sh does not say (a trending one).
  final int installs;

  /// skills.sh marks the publisher's own skill.
  final bool official;

  /// From the skill's page, once fetched; empty until then.
  final String description;

  const SkillsCatalogEntry({
    required this.id,
    required this.source,
    required this.skillId,
    required this.name,
    this.installs = 0,
    this.official = false,
    this.description = '',
  });

  /// The repository's owner, for its avatar; empty when [source] is odd.
  String get owner {
    final slash = source.indexOf('/');
    return slash <= 0 ? '' : source.substring(0, slash);
  }

  /// Its picture: the GitHub owner's avatar, as magpie's `skillIcon` gives a
  /// skill from GitHub. Empty when [owner] is unknown, so a card falls back to
  /// the name's first letter.
  String get icon => owner.isEmpty ? '' : githubAvatar(owner);

  SkillsCatalogEntry copyWith({String? description}) => SkillsCatalogEntry(
    id: id,
    source: source,
    skillId: skillId,
    name: name,
    installs: installs,
    official: official,
    description: description ?? this.description,
  );
}

/// A GitHub owner's avatar URL, the one magpie asks for (`gh` in
/// `internal/library/market.go:81`).
String githubAvatar(String owner) => 'https://github.com/$owner.png?size=96';

/// One official plugin from the Tresor-plugins repository, as its published
/// release bundle describes it.
///
/// Only the fields a card and an install need: the identity and version the
/// daemon reports after installing, the bundle to fetch, the canonical source
/// digest to pin it to, and what it does.
class PluginCatalogEntry {
  /// The package id the manifest declares, e.g. `remove-thinking` or
  /// `tresorbot/bridge`.
  final String id;

  /// The release version of [bundleUrl].
  final String version;

  final String description;

  /// The plugin API version the manifest requires (2 or 3; 0 when unknown).
  final int apiVersion;

  /// The HTTPS bundle the daemon installs from.
  final String bundleUrl;

  /// The canonical source digest the release lists for this bundle, or empty
  /// when the release does not carry one.
  final String sha256;

  const PluginCatalogEntry({
    required this.id,
    required this.version,
    required this.description,
    this.apiVersion = 0,
    required this.bundleUrl,
    this.sha256 = '',
  });
}

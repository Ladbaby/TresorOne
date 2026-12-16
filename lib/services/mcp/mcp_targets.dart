/// Which agents get MCP servers, and the file each one keeps them in.
///
/// A server is handed to an agent by writing one entry into that agent's own
/// MCP config file, in the shape that agent reads. This file says where those
/// files are and which format each one speaks.
///
/// **Why a table of its own rather than reusing [defaultSkillTargets].** MCP
/// files are not the skills folders: different paths, different support flags
/// (an agent that has no skills folder can still take servers, and vice versa),
/// and each format has its own entry shape. The ids still match
/// [ClientProfileSpec.id] so a chip, the LLM Apps row and this page can never
/// disagree about who an agent is.
///
/// **Why the file path is only offered when the agent's directory exists.** The
/// same rule as [resolveSkillsRoot]: a tool that has never run on this machine
/// must not have a config directory invented for it — writing `~/.zed/settings.json`
/// for a user who never installed Zed would leave a file nothing reads. Targets
/// with no directory are listed under "not available here".
///
/// Ported from magpie's `internal/library/targets.go` (the `MCP` field of each
/// target) for the agents TresorOne's client-profiles page knows. Aider and Vibe
/// are absent on purpose: magpie gives them no user-wide MCP file either.
library;

import 'dart:io';

import '../../models/client_profile.dart';
import '../../models/mcp_server.dart';
import '../client_profiles/client_adapter.dart' show IconKind;
import '../client_profiles/profile_spec.dart';

/// One agent's config-file format for MCP servers.
enum McpFileFormat {
  /// `mcpServers` of `type`, `command`/`args`/`env` or `url`/`headers`.
  claude,

  /// `[mcp_servers.<name>]` tables in `config.toml`.
  codex,

  /// `mcpServers` of `httpUrl` / `url` / `command`.
  gemini,

  /// `mcp` entries of `type: local|remote`.
  opencode,

  /// `mcpServers` of `command`/`args`/`env` or `url`/`headers`, no type.
  cursor,

  /// `mcpServers` of `type: local|http|sse` plus `tools: ["*"]`.
  copilot,

  /// `mcp` entries of `type`, like Claude Code's.
  crush,

  /// `context_servers` of `command`/`args`/`env` or `url`/`headers`.
  zed,

  /// `mcpServers` of `url`+`transport` or `command`+`args`+`env`.
  kimi,

  /// `mcpServers` like Gemini CLI's, with `type: sse` named.
  qwen,

  /// `mcpServers` whose `transport` is an object.
  cline,

  /// `mcpServers` of `url`/`headers` or `command`/`args`/`env`.
  piNative,
}

/// One agent's MCP config file.
class McpTarget {
  /// Matches [ClientProfileSpec.id] where a matching profile exists.
  final String id;

  /// The agent's name as the user sees it. Never localized.
  final String displayName;

  final IconKind icon;

  /// Brand mark slug for [ClientAppIcon], when one is bundled.
  final String? iconSlug;

  /// Candidate config directories, in preference order. The first that exists
  /// wins.
  final List<DirProbe> dirs;

  /// The file inside that directory, relative (may contain `/`).
  final String fileName;

  final McpFileFormat format;

  /// True when the agent cannot take a URL server (`http`/`sse`).
  final bool noRemote;

  /// A fixed path that overrides "dir + fileName", for files that live beside
  /// the directory rather than inside it — Claude Code's `~/.claude.json` sits
  /// next to `~/.claude`, not in it.
  final String? Function(HostPaths host)? pathOverride;

  const McpTarget({
    required this.id,
    required this.displayName,
    required this.icon,
    required this.iconSlug,
    required this.dirs,
    required this.fileName,
    required this.format,
    this.noRemote = false,
    this.pathOverride,
  });
}

/// Joins [a] and [b], trimming a trailing separator on [a] and normalizing `b`'s
/// separators to the platform's.
String _join(String a, String b) {
  final head = a.replaceFirst(RegExp(r'[/\\]+$'), '');
  final tail = b.replaceAll('/', Platform.pathSeparator);
  return '$head${Platform.pathSeparator}$tail';
}

/// The agent's MCP config file, when that agent has run here.
///
/// Returns null when no candidate directory exists and no override names an
/// existing file: a tool that is not installed gets nothing written for it.
String? resolveMcpFile(McpTarget target, HostPaths host) {
  final override = target.pathOverride?.call(host);
  if (override != null && override.isNotEmpty) {
    if (File(override).existsSync() ||
        Directory(File(override).parent.path).existsSync()) {
      return override;
    }
    return null;
  }
  for (final probe in target.dirs) {
    final dir = probe.resolve(host);
    if (dir == null || dir.isEmpty) continue;
    if (Directory(dir).existsSync()) return _join(dir, target.fileName);
  }
  return null;
}

/// Every agent TresorOne will hand an MCP server to, in display order.
///
/// The order matches [defaultSkillTargets] where the two overlap, so the chip
/// row reads the same on both pages.
List<McpTarget> defaultMcpTargets() => [
  McpTarget(
    id: 'claude-code',
    displayName: 'Claude Code',
    icon: IconKind.terminal,
    iconSlug: 'claudecode',
    dirs: const [EnvDirProbe('CLAUDE_CONFIG_DIR'), HomeProbe('.claude')],
    fileName: '.claude.json',
    format: McpFileFormat.claude,
    // Claude Code's user-wide servers live in `~/.claude.json`, beside
    // `~/.claude`, not inside it. With `CLAUDE_CONFIG_DIR` set they live in
    // that directory instead (magpie: `targetOf`'s claude case).
    pathOverride: (host) {
      final custom = host.envDir('CLAUDE_CONFIG_DIR');
      if (custom != null && custom.isNotEmpty) {
        return _join(custom, '.claude.json');
      }
      if (host.home.isEmpty) return null;
      return _join(host.home, '.claude.json');
    },
  ),
  const McpTarget(
    id: 'codex',
    displayName: 'Codex',
    icon: IconKind.terminal,
    iconSlug: 'codex',
    dirs: [EnvDirProbe('CODEX_HOME'), HomeProbe('.codex')],
    fileName: 'config.toml',
    format: McpFileFormat.codex,
  ),
  const McpTarget(
    id: 'gemini-cli',
    displayName: 'Gemini CLI',
    icon: IconKind.wand,
    iconSlug: 'geminicli',
    dirs: [EnvDirProbe('GEMINI_CONFIG_DIR'), HomeProbe('.gemini')],
    fileName: 'settings.json',
    format: McpFileFormat.gemini,
  ),
  const McpTarget(
    id: 'opencode',
    displayName: 'OpenCode',
    icon: IconKind.code,
    iconSlug: 'opencode',
    dirs: [
      EnvDirProbe('OPENCODE_CONFIG_DIR'),
      AppDataProbe('opencode'),
      ConfigHomeProbe('opencode'),
    ],
    fileName: 'opencode.json',
    format: McpFileFormat.opencode,
  ),
  const McpTarget(
    id: 'cursor-cli',
    displayName: 'Cursor CLI',
    icon: IconKind.code,
    iconSlug: 'cursor',
    dirs: [EnvDirProbe('CURSOR_CONFIG_DIR'), HomeProbe('.cursor')],
    fileName: 'mcp.json',
    format: McpFileFormat.cursor,
  ),
  const McpTarget(
    id: 'copilot',
    displayName: 'Copilot CLI',
    icon: IconKind.terminal,
    iconSlug: 'githubcopilot',
    dirs: [EnvDirProbe('COPILOT_HOME'), HomeProbe('.copilot')],
    fileName: 'mcp-config.json',
    format: McpFileFormat.copilot,
  ),
  const McpTarget(
    id: 'crush',
    displayName: 'Crush',
    icon: IconKind.code,
    iconSlug: 'charm',
    dirs: [ConfigHomeProbe('crush'), AppDataProbe('crush')],
    fileName: 'crush.json',
    format: McpFileFormat.crush,
  ),
  const McpTarget(
    id: 'zed',
    displayName: 'Zed',
    icon: IconKind.code,
    iconSlug: 'zedindustries',
    dirs: [
      EnvDirProbe('ZED_CONFIG_DIR'),
      AppDataProbe('Zed'),
      ConfigHomeProbe('zed'),
    ],
    fileName: 'settings.json',
    format: McpFileFormat.zed,
  ),
  const McpTarget(
    id: 'kimi',
    displayName: 'Kimi Code',
    icon: IconKind.terminal,
    iconSlug: 'kimi',
    dirs: [
      EnvDirProbe('KIMI_CODE_HOME'),
      HomeProbe('.kimi-code'),
      EnvDirProbe('KIMI_SHARE_DIR'),
      HomeProbe('.kimi'),
    ],
    fileName: 'mcp.json',
    format: McpFileFormat.kimi,
  ),
  const McpTarget(
    id: 'qwen',
    displayName: 'Qwen Code',
    icon: IconKind.terminal,
    iconSlug: 'qwen',
    dirs: [EnvDirProbe('QWEN_HOME'), HomeProbe('.qwen')],
    fileName: 'settings.json',
    format: McpFileFormat.qwen,
  ),
  const McpTarget(
    id: 'cline',
    displayName: 'Cline',
    icon: IconKind.code,
    iconSlug: 'cline',
    dirs: [EnvDirProbe('CLINE_DIR'), HomeProbe('.cline')],
    // Beside `data/settings/providers.json`, which is where the client-profiles
    // page writes Cline's endpoint.
    fileName: 'data/settings/cline_mcp_settings.json',
    format: McpFileFormat.cline,
  ),
  const McpTarget(
    id: 'pi',
    displayName: 'Pi',
    icon: IconKind.code,
    iconSlug: 'pi',
    dirs: [EnvDirProbe('PI_CODING_AGENT_DIR'), HomeProbe('.pi/agent')],
    fileName: 'mcp.json',
    format: McpFileFormat.piNative,
  ),
  const McpTarget(
    id: 'droid',
    displayName: 'Droid',
    icon: IconKind.terminal,
    iconSlug: 'factory',
    dirs: [EnvDirProbe('FACTORY_HOME_OVERRIDE'), HomeProbe('.factory')],
    fileName: 'mcp.json',
    format: McpFileFormat.claude,
  ),
];

/// The target with [id], or null when TresorOne does not know it.
McpTarget? mcpTargetFor(List<McpTarget> targets, String id) {
  for (final t in targets) {
    if (t.id == id) return t;
  }
  return null;
}

/// True when this target can be given [server] at all.
bool mcpTargetSupports(McpTarget target, McpServer server) =>
    !(target.noRemote && server.isRemote);

/// Which agents get skills, and where each one keeps them.
///
/// A skill is handed to an agent by linking (or copying) its library folder into
/// that agent's own `skills` directory. This file says where those directories
/// are.
///
/// **Why a table of its own rather than reusing [defaultClientAdapters].** A
/// profile looks for a file *of ours* to decide which of a client's candidate
/// directories is the live one ([SpecAdapter.resolveFiles]). For skills there is
/// no file of ours to find the first time, and picking `%APPDATA%/opencode` just
/// because `OPENCODE_CONFIG_DIR` happened to be set would create folders an agent
/// never reads. The rule here is the only one that makes sense: **the first
/// candidate directory that exists is the agent's**, and when none does the tool
/// has never run here and we do not invent a folder for it.
///
/// Two agents from the profile registry are deliberately absent:
///
/// - **Aider** keeps its config straight in `$HOME` ([HomeProbe] with an empty
///   sub), so "its config dir" is the home directory itself and `$HOME/skills`
///   is not Aider's — it would scatter a folder into every user's home.
/// - **Zed** has no user-wide skills folder at all (magpie gives it MCP servers
///   only).
library;

import 'dart:io';

import '../../models/client_profile.dart';
import '../client_profiles/client_adapter.dart' show IconKind;
import '../client_profiles/profile_spec.dart';
import 'skill_markdown.dart' show fitSkillName;

/// The pseudo-target that is not an agent: the shared folder some agents read
/// on their own (`~/.agents/skills`).
const String sharedSkillTargetId = 'shared';

/// One agent's skills folder.
class SkillTarget {
  /// Matches [ClientProfileSpec.id] where a matching profile exists, so a chip
  /// and the LLM Apps row can never disagree.
  final String id;

  /// The agent's name as the user sees it. Never localized — it is a product
  /// name, like the ones on the LLM Apps page.
  final String displayName;

  final IconKind icon;

  /// Brand mark slug for [ClientAppIcon], when one is bundled.
  final String? iconSlug;

  /// Candidate config directories, in preference order. The first that exists
  /// wins.
  final List<DirProbe> dirs;

  /// True for the `~/.agents/skills` pseudo-target: it is created on demand
  /// rather than waiting for a tool to have run.
  final bool isShared;

  /// True when the agent cannot follow a link on this platform, so a copy is
  /// made instead of trying one.
  final bool preferCopy;

  const SkillTarget({
    required this.id,
    required this.displayName,
    required this.icon,
    required this.iconSlug,
    required this.dirs,
    this.isShared = false,
    this.preferCopy = false,
  });
}

/// Where an agent keeps its skills, when it has run here.
String? resolveSkillsRoot(SkillTarget target, HostPaths host) {
  for (final probe in target.dirs) {
    final dir = probe.resolve(host);
    if (dir == null || dir.isEmpty) continue;
    if (target.isShared || Directory(dir).existsSync()) {
      return _join(dir, 'skills');
    }
  }
  return null;
}

/// Joins [a] and [b] with the platform separator, trimming any separator [a]
/// already ends with — a probe can hand back a path spelled with `/` on Windows
/// (`%USERPROFILE%/.agents`), and `a + \ + b` on top of that mixes both.
String _join(String a, String b) {
  final head = a.replaceFirst(RegExp(r'[/\\]+$'), '');
  return '$head${Platform.pathSeparator}$b';
}

/// Every agent TresorOne will hand a skill to, in display order.
///
/// Junctions and symlinks do not cross drives or reach into a network share, and
/// some agents skip them outright. Only Crush is known to skip them on Windows
/// (it resolves a skill's path in Rust without following links), so it is the one
/// marked [SkillTarget.preferCopy]; a link that fails for any other reason falls
/// back to a copy at write time anyway.
List<SkillTarget> defaultSkillTargets() => [
  const SkillTarget(
    id: 'claude-code',
    displayName: 'Claude Code',
    icon: IconKind.terminal,
    iconSlug: 'claudecode',
    dirs: [EnvDirProbe('CLAUDE_CONFIG_DIR'), HomeProbe('.claude')],
  ),
  const SkillTarget(
    id: 'codex',
    displayName: 'Codex',
    icon: IconKind.code,
    iconSlug: 'codex',
    dirs: [EnvDirProbe('CODEX_HOME'), HomeProbe('.codex')],
  ),
  const SkillTarget(
    id: 'gemini-cli',
    displayName: 'Gemini CLI',
    icon: IconKind.wand,
    iconSlug: 'geminicli',
    dirs: [EnvDirProbe('GEMINI_CONFIG_DIR'), HomeProbe('.gemini')],
  ),
  const SkillTarget(
    id: 'opencode',
    displayName: 'OpenCode',
    icon: IconKind.terminal,
    iconSlug: 'opencode',
    dirs: [
      EnvDirProbe('OPENCODE_CONFIG_DIR'),
      AppDataProbe('opencode'),
      ConfigHomeProbe('opencode'),
    ],
  ),
  const SkillTarget(
    id: 'cursor-cli',
    displayName: 'Cursor CLI',
    icon: IconKind.terminal,
    iconSlug: 'cursor',
    dirs: [EnvDirProbe('CURSOR_CONFIG_DIR'), HomeProbe('.cursor')],
  ),
  const SkillTarget(
    id: 'copilot',
    displayName: 'Copilot CLI',
    icon: IconKind.terminal,
    iconSlug: 'copilot',
    dirs: [EnvDirProbe('COPILOT_HOME'), HomeProbe('.copilot')],
  ),
  // Crush 0.14+ keeps its data (and reads its skills) in %LOCALAPPDATA%\crush on
  // Windows; [HostPaths] has no localAppData field, so this accepts whichever of
  // the two exists first. A LocalAppDataProbe in profile_spec.dart is the
  // follow-up that would make it exact.
  SkillTarget(
    id: 'crush',
    displayName: 'Crush',
    icon: IconKind.terminal,
    iconSlug: 'crush',
    dirs: const [ConfigHomeProbe('crush'), AppDataProbe('crush')],
    preferCopy: Platform.isWindows,
  ),
  const SkillTarget(
    id: 'kimi',
    displayName: 'Kimi Code',
    icon: IconKind.terminal,
    iconSlug: 'kimi',
    dirs: [EnvDirProbe('KIMI_CODE_HOME'), HomeProbe('.kimi-code')],
  ),
  const SkillTarget(
    id: 'vibe',
    displayName: 'Vibe',
    icon: IconKind.terminal,
    iconSlug: 'vibe',
    dirs: [EnvDirProbe('VIBE_HOME'), HomeProbe('.vibe')],
  ),
  const SkillTarget(
    id: 'qwen',
    displayName: 'Qwen Code',
    icon: IconKind.terminal,
    iconSlug: 'qwen',
    dirs: [EnvDirProbe('QWEN_HOME'), HomeProbe('.qwen')],
  ),
  const SkillTarget(
    id: 'droid',
    displayName: 'Droid',
    icon: IconKind.terminal,
    iconSlug: 'droid',
    dirs: [EnvDirProbe('FACTORY_HOME_OVERRIDE'), HomeProbe('.factory')],
  ),
  const SkillTarget(
    id: 'cline',
    displayName: 'Cline',
    icon: IconKind.terminal,
    iconSlug: 'cline',
    dirs: [EnvDirProbe('CLINE_DIR'), HomeProbe('.cline')],
  ),
  const SkillTarget(
    id: 'pi',
    displayName: 'Pi',
    icon: IconKind.terminal,
    iconSlug: 'pi',
    dirs: [EnvDirProbe('PI_CODING_AGENT_DIR'), HomeProbe('.pi/agent')],
  ),
  // The shared folder several agents read on their own. It is not an agent, so
  // nothing has to have run for it to be usable — it is created on demand.
  const SkillTarget(
    id: sharedSkillTargetId,
    displayName: 'Shared',
    icon: IconKind.database,
    iconSlug: null,
    dirs: [HomeProbe('.agents')],
    isShared: true,
  ),
];

/// Groups targets whose skills root resolves to the same real directory.
///
/// Two agents can share one skills folder (magpie calls these twins). Writing the
/// same link twice is harmless but reporting two would be wrong, so a group is
/// rendered as one chip and written once. Today none of the shipped targets
/// overlap; the grouping exists so a future pair cannot double-write.
///
/// Note we deliberately do **not** model "this agent also reads `~/.agents`".
/// Magpie needs per-version detection for that; here a tick means a literal entry
/// in that agent's own folder, which is simpler and honest, and the duplicate is
/// harmless because agents dedupe by real path.
Map<String, List<String>> groupTargetsByRealRoot(
  Map<String, String> rootsById,
) {
  final groups = <String, List<String>>{};
  rootsById.forEach((id, root) {
    var key = root;
    try {
      key = Directory(root).existsSync()
          ? Directory(root).resolveSymbolicLinksSync()
          : root;
    } on FileSystemException {
      key = root;
    }
    groups.putIfAbsent(key.toLowerCase(), () => []).add(id);
  });
  return groups;
}

/// Convenience for the create dialog: keeps a submitted name from colliding with
/// one already in the library, case-insensitively, the way a filesystem would.
String? checkSkillNameCollision(String name, Iterable<String> existing) {
  final key = name.trim().toLowerCase();
  for (final other in existing) {
    if (other.toLowerCase() == key) return other;
  }
  return null;
}

/// The name a candidate gets when it collides with one already in the library:
/// `<name>-<repoTail>`, so a second skill from the same repository lands beside
/// the first instead of silently merging into it.
String skillNameBeside(String name, String repoTail) {
  final tail = fitSkillName(repoTail);
  if (tail.isEmpty) return '$name-2';
  return fitSkillName('$name-$tail');
}

import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Claude Code reads its settings from `$CLAUDE_CONFIG_DIR/settings.json`, or
/// `~/.claude/settings.json`.
///
/// Every gateway value lands in the `env` object, which Claude Code exports into
/// its own process — so only the session needs restarting, not the app.
class ClaudeCodeAdapter extends SpecAdapter {
  const ClaudeCodeAdapter() : super(claudeCodeSpec);

  static const baseUrlField = 'env.ANTHROPIC_BASE_URL';
  static const authTokenField = 'env.ANTHROPIC_AUTH_TOKEN';
  static const modelField = 'env.ANTHROPIC_MODEL';

  /// Tier variables Claude Code consults for its Opus/Sonnet/Haiku slots. They
  /// must point at the same aliased model, or a subagent picks a model the
  /// gateway does not serve.
  static const tierFields = [
    'env.ANTHROPIC_DEFAULT_OPUS_MODEL',
    'env.ANTHROPIC_DEFAULT_SONNET_MODEL',
    'env.ANTHROPIC_DEFAULT_HAIKU_MODEL',
  ];
}

const claudeCodeSpec = ClientProfileSpec(
  id: 'claude-code',
  displayName: 'Claude Code',
  binNames: ['claude'],
  icon: IconKind.terminal,
  iconSlug: 'claude',
  dirs: [EnvDirProbe('CLAUDE_CONFIG_DIR'), HomeProbe('.claude')],
  files: [FileSpec('settings.json', ConfigFileFormat.json, 'settings')],
  fields: [
    // Claude Code also reads these from its own environment, so a user can be
    // fully wired on the gateway with an empty `env` here. Each field names the
    // variable it mirrors; the audit then treats an already-correct environment
    // as wired rather than pending.
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_BASE_URL'],
      BaseUrl(),
      envVar: 'ANTHROPIC_BASE_URL',
    ),
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_AUTH_TOKEN'],
      ApiKey(),
      envVar: 'ANTHROPIC_AUTH_TOKEN',
    ),
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_MODEL'],
      ModelName(),
      envVar: 'ANTHROPIC_MODEL',
    ),
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_DEFAULT_OPUS_MODEL'],
      ModelName(),
      envVar: 'ANTHROPIC_DEFAULT_OPUS_MODEL',
    ),
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_DEFAULT_SONNET_MODEL'],
      ModelName(),
      envVar: 'ANTHROPIC_DEFAULT_SONNET_MODEL',
    ),
    JsonField(
      'settings',
      ['env', 'ANTHROPIC_DEFAULT_HAIKU_MODEL'],
      ModelName(),
      envVar: 'ANTHROPIC_DEFAULT_HAIKU_MODEL',
    ),
  ],
);

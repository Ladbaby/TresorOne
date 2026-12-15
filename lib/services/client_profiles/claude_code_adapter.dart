import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Claude Code reads its settings from `$CLAUDE_CONFIG_DIR/settings.json`, or
/// `~/.claude/settings.json`.
///
/// The gateway values land in the `env` object, which Claude Code exports into
/// its own process — so only the session needs restarting, not the app. The
/// chosen model is the exception: it goes in the top-level `model` key, because
/// `env.ANTHROPIC_MODEL` would outrank it and pin every `/model` choice to the
/// session.
class ClaudeCodeAdapter extends SpecAdapter {
  const ClaudeCodeAdapter() : super(claudeCodeSpec);

  static const baseUrlField = 'env.ANTHROPIC_BASE_URL';
  static const authTokenField = 'env.ANTHROPIC_AUTH_TOKEN';

  /// Taken *out* on apply, not written: it outranks the top-level `model` key.
  static const modelEnvField = 'env.ANTHROPIC_MODEL';

  /// The main model, as `/model` and every host that launches Claude Code read
  /// it.
  static const modelField = 'model';

  /// Tier variables Claude Code consults for its Opus/Sonnet/Haiku/Fable slots.
  static const tierFields = [
    'env.ANTHROPIC_DEFAULT_OPUS_MODEL',
    'env.ANTHROPIC_DEFAULT_SONNET_MODEL',
    'env.ANTHROPIC_DEFAULT_HAIKU_MODEL',
    'env.ANTHROPIC_DEFAULT_FABLE_MODEL',
  ];
}

const claudeCodeSpec = ClientProfileSpec(
  id: 'claude-code',
  displayName: 'Claude Code',
  binNames: ['claude'],
  icon: IconKind.terminal,
  iconSlug: 'claudecode',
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
    // The main model goes in the top-level key, and any leftover env var is
    // removed: ANTHROPIC_MODEL outranks it, so leaving one behind would pin a
    // model that /model can no longer change.
    JsonField('settings', ['model'], ModelName()),
    JsonField('settings', ['env', 'ANTHROPIC_MODEL'], const NoValue()),
    JsonField('settings', [
      'env',
      'ANTHROPIC_DEFAULT_OPUS_MODEL',
    ], ClaudeMainTier()),
    JsonField('settings', [
      'env',
      'ANTHROPIC_DEFAULT_SONNET_MODEL',
    ], ClaudeMainTier()),
    JsonField('settings', [
      'env',
      'ANTHROPIC_DEFAULT_HAIKU_MODEL',
    ], ClaudeHaikuTier()),
    // Unset unless the chosen model is itself a Fable model: naming it here
    // would make Claude Code treat the main model as Fable.
    JsonField('settings', [
      'env',
      'ANTHROPIC_DEFAULT_FABLE_MODEL',
    ], ClaudeFableTier()),
  ],
);

import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Codex reads `$CODEX_HOME/config.toml`, or `~/.codex/config.toml`.
///
/// A `[model_providers.tresor]` table is added and `model_provider` pointed at it.
///
/// Refuses when the user has already selected a *different* provider: Codex
/// binds saved conversation threads to the provider that created them, so
/// retargeting a foreign provider silently breaks resuming those threads.
class CodexAdapter extends SpecAdapter {
  const CodexAdapter() : super(codexSpec);

  static const providerId = 'tresor';
  static const providerTable = 'model_providers.$providerId';
  static const modelProviderKey = 'model_provider';
  static const modelKey = 'model';
}

const codexSpec = ClientProfileSpec(
  id: 'codex',
  displayName: 'Codex',
  binNames: ['codex'],
  icon: IconKind.terminal,
  // No `openai` entry exists on Simple Icons (both it and `codex` 404), so this
  // falls back to the bundled glyph by design.
  iconSlug: 'openai',
  credentialOnlyFiles: {'auth.json', 'version.json'},
  providerId: 'tresor',
  dirs: [EnvDirProbe('CODEX_HOME'), HomeProbe('.codex')],
  files: [FileSpec('config.toml', ConfigFileFormat.toml, 'config')],
  guard: ProfileGuard(
    kind: ProfileGuardKind.foreignSelection,
    role: 'config',
    format: ConfigFileFormat.toml,
    path: ['', CodexAdapter.modelProviderKey],
    ours: 'tresor',
  ),
  fields: [
    TomlField('config', '', CodexAdapter.modelProviderKey, Literal('tresor')),
    TomlField('config', '', CodexAdapter.modelKey, ModelName()),
    TomlField('config', CodexAdapter.providerTable, 'name', Literal('Tresor')),
    TomlField('config', CodexAdapter.providerTable, 'base_url', V1Url()),
    TomlField(
      'config',
      CodexAdapter.providerTable,
      'wire_api',
      Literal('responses'),
    ),
    TomlField(
      'config',
      CodexAdapter.providerTable,
      'experimental_bearer_token',
      ApiKey(),
    ),
  ],
);

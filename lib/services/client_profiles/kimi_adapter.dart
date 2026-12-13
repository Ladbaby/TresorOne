import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Kimi Code reads `$KIMI_CODE_HOME/config.toml`, else `~/.kimi-code`, else the
/// older `kimi-cli`'s `~/.kimi`.
///
/// ```toml
/// [providers.tresor]
/// type = "kimi"
/// base_url = "https://gw/v1"
/// api_key = "sk-…"
///
/// [models."tresor/<model>"]
/// provider = "tresor"
/// type = "kimi"
/// model = "<model>"
///
/// default_model = "tresor/<model>"
/// ```
///
/// The model table is keyed `tresor/<model>`, which is also what
/// `default_model` names. Kimi refuses a config whose `default_model` resolves
/// to nothing, so the model table is written before the default.
class KimiAdapter extends SpecAdapter {
  const KimiAdapter() : super(kimiSpec);

  static const providerId = 'tresor';
  static const defaultModelKey = 'default_model';
}

const kimiSpec = ClientProfileSpec(
  id: 'kimi',
  displayName: 'Kimi Code',
  binNames: ['kimi', 'kimi-code'],
  icon: IconKind.terminal,
  iconSlug: 'moonshotai',
  providerId: KimiAdapter.providerId,
  credentialOnlyFiles: {'credentials.json'},
  dirs: [
    EnvDirProbe('KIMI_CODE_HOME'),
    HomeProbe('.kimi-code'),
    EnvDirProbe('KIMI_SHARE_DIR'),
    HomeProbe('.kimi'),
  ],
  files: [FileSpec('config.toml', ConfigFileFormat.toml, 'config')],
  fields: [
    // Provider table: ours is the one whose `type` says kimi under our id.
    TomlBlockField(
      'config',
      segments: ['providers', KimiAdapter.providerId],
      identityKey: 'type',
      identity: Literal('kimi'),
      literalEntries: [('type', 'kimi')],
      baseUrlKey: 'base_url',
      apiKeyKey: 'api_key',
    ),
    // Per-model table, keyed `models."tresor/<model>"`.
    TomlBlockField(
      'config',
      segments: ['models'],
      modelSegment: ProviderModelId(),
      identityKey: 'provider',
      identity: Literal(KimiAdapter.providerId),
      literalEntries: [('type', 'kimi')],
      modelKey: 'model',
    ),
    TomlField('config', '', KimiAdapter.defaultModelKey, ProviderModelId()),
  ],
);

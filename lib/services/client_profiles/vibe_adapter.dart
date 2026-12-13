import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Mistral's Vibe CLI reads `$VIBE_HOME/config.toml`, else `~/.vibe`.
///
/// Vibe names providers and models as array-of-tables elements, so the whole
/// element is rewritten:
///
/// ```toml
/// active_model = "tresor/<model>"
///
/// [[providers]]
/// name = "tresor"
/// api_base = "https://gw/v1"
/// api_style = "openai"
/// backend = "generic"
/// extra_headers = { Authorization = "Bearer sk-…" }
///
/// [[models]]
/// name = "<model>"
/// provider = "tresor"
/// alias = "tresor/<model>"
/// max_context_length = 128000
/// thinking_levels = ["off"]
/// ```
///
/// Both elements are identified by `name`, so a second apply replaces our own
/// element instead of appending a duplicate. Entries for other providers and
/// models are left untouched.
class VibeAdapter extends SpecAdapter {
  const VibeAdapter() : super(vibeSpec);

  static const providerId = 'tresor';

  /// Vibe refuses a model without a context length; it compacts as it nears one.
  static const contextLength = 128000;
}

const vibeSpec = ClientProfileSpec(
  id: 'vibe',
  displayName: 'Vibe',
  binNames: ['vibe'],
  icon: IconKind.terminal,
  // Simple Icons has `mistralai`, not `mistral` (which 404s).
  iconSlug: 'mistralai',
  providerId: VibeAdapter.providerId,
  credentialOnlyFiles: {'api_keys.json'},
  dirs: [EnvDirProbe('VIBE_HOME'), HomeProbe('.vibe')],
  files: [FileSpec('config.toml', ConfigFileFormat.toml, 'config')],
  fields: [
    TomlField('config', '', 'active_model', ProviderModelId()),
    TomlBlockField(
      'config',
      segments: ['providers'],
      isArray: true,
      identityKey: 'name',
      identity: Literal(VibeAdapter.providerId),
      literalEntries: [('api_style', 'openai'), ('backend', 'generic')],
      baseUrlKey: 'api_base',
      bearerHeaderKey: 'extra_headers',
    ),
    TomlBlockField(
      'config',
      segments: ['models'],
      isArray: true,
      identityKey: 'name',
      // Our model element is named after the bare model id, which is what
      // `active_model` refers to through `<provider>/<model>`.
      identity: ModelName(),
      literalEntries: [
        ('provider', VibeAdapter.providerId),
        ('max_context_length', '${VibeAdapter.contextLength}'),
        ('thinking_levels', '["off"]'),
      ],
      aliasKey: 'alias',
    ),
  ],
);

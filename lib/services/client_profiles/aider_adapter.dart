import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Aider reads `~/.aider.conf.yml`, a flat list of top-level keys.
///
/// Handled with the top-level YAML line editor rather than a YAML parser, so the
/// user's comments and ordering survive.
class AiderAdapter extends SpecAdapter {
  const AiderAdapter() : super(aiderSpec);

  static const modelKey = 'model';
  static const baseKey = 'openai-api-base';
  static const apiKeyKey = 'openai-api-key';
}

const aiderSpec = ClientProfileSpec(
  id: 'aider',
  displayName: 'Aider',
  binNames: ['aider'],
  icon: IconKind.terminal,
  // Not on Simple Icons; the bundled glyph is the real icon here.
  iconSlug: 'aider',
  credentialOnlyFiles: {'.aider.env'},
  dirs: [EnvDirProbe('AIDER_CONFIG_DIR'), HomeProbe('')],
  files: [FileSpec('.aider.conf.yml', ConfigFileFormat.yamlTop, 'config')],
  fields: [
    YamlField('config', AiderAdapter.modelKey, PrefixedValue('openai/')),
    YamlField('config', AiderAdapter.baseKey, V1Url()),
    YamlField('config', AiderAdapter.apiKeyKey, ApiKey()),
  ],
);

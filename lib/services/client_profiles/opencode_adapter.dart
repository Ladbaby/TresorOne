import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// OpenCode reads `opencode.json` from `$OPENCODE_CONFIG_DIR`,
/// `%APPDATA%\opencode`, or `~/.config/opencode`.
///
/// The file is JSONC and often full of comments, which is exactly why the whole
/// document is never re-serialized. A custom provider block is added under
/// `provider.tresor` and the top-level `model` points at it.
class OpenCodeAdapter extends SpecAdapter {
  const OpenCodeAdapter() : super(openCodeSpec);

  static const providerId = 'tresor';
  static const providerNpm = '@ai-sdk/openai-compatible';
  static const modelField = 'model';
  static const npmField = 'provider.$providerId.npm';
  static const baseUrlField = 'provider.$providerId.options.baseURL';
  static const apiKeyField = 'provider.$providerId.options.apiKey';
}

const openCodeSpec = ClientProfileSpec(
  id: 'opencode',
  displayName: 'OpenCode',
  binNames: ['opencode'],
  icon: IconKind.code,
  iconSlug: 'opencode',
  credentialOnlyFiles: {'auth.json'},
  providerId: 'tresor',
  dirs: [
    EnvDirProbe('OPENCODE_CONFIG_DIR'),
    AppDataProbe('opencode'),
    ConfigHomeProbe('opencode'),
  ],
  files: [FileSpec('opencode.json', ConfigFileFormat.jsonc, 'config')],
  fields: [
    JsonField('config', ['model'], ProviderModelId()),
    JsonField('config', [
      'provider',
      'tresor',
      'npm',
    ], Literal(OpenCodeAdapter.providerNpm)),
    JsonField('config', ['provider', 'tresor', 'options', 'baseURL'], V1Url()),
    JsonField('config', ['provider', 'tresor', 'options', 'apiKey'], ApiKey()),
  ],
);

import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Zed stores `settings.json` (JSONC) under `%APPDATA%\Zed` on Windows and
/// `~/.config/zed` elsewhere.
///
/// A custom `openai_compatible` provider named `tresor` is added, and
/// `agent.default_model` is pointed at it. A provider with that name that we did
/// not create is left alone and reported as a refusal, so a user's own
/// openai-compatible endpoint is never silently retargeted.
class ZedAdapter extends SpecAdapter {
  const ZedAdapter() : super(zedSpec);

  static const providerId = 'tresor';
  static const apiUrlField =
      'language_models.openai_compatible.$providerId.api_url';
  static const apiKeyField =
      'language_models.openai_compatible.$providerId.api_key';
  static const availableModelsField =
      'language_models.openai_compatible.$providerId.available_models';
  static const defaultProviderField = 'agent.default_model.provider';
  static const defaultModelField = 'agent.default_model.model';
}

const zedSpec = ClientProfileSpec(
  id: 'zed',
  displayName: 'Zed',
  binNames: ['zed'],
  icon: IconKind.code,
  iconSlug: 'zedindustries',
  credentialOnlyFiles: {'credentials.json'},
  dirs: [
    EnvDirProbe('ZED_CONFIG_DIR'),
    AppDataProbe('Zed'),
    ConfigHomeProbe('zed'),
  ],
  files: [FileSpec('settings.json', ConfigFileFormat.jsonc, 'settings')],
  guard: ProfileGuard(
    kind: ProfileGuardKind.unownedProviderBlock,
    role: 'settings',
    path: ['language_models', 'openai_compatible', 'tresor'],
    ours: 'tresor',
  ),
  fields: [
    JsonField('settings', [
      'language_models',
      'openai_compatible',
      'tresor',
      'api_url',
    ], V1Url()),
    JsonField('settings', [
      'language_models',
      'openai_compatible',
      'tresor',
      'api_key',
    ], ApiKey()),
    // Zed wants an array here; a bare string leaves the model unusable, and
    // replacing the list would drop the user's own entries.
    JsonListInsertField('settings', [
      'language_models',
      'openai_compatible',
      'tresor',
      'available_models',
    ]),
    JsonField('settings', [
      'agent',
      'default_model',
      'provider',
    ], Literal('openai_compatible')),
    JsonField('settings', [
      'agent',
      'default_model',
      'model',
    ], ProviderModelId()),
  ],
);

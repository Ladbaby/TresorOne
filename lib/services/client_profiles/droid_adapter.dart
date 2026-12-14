import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Factory's Droid CLI reads `~/.factory/settings.json`, or
/// `$FACTORY_HOME_OVERRIDE/.factory`.
///
/// A custom provider is one element of `customModels[]`, each
/// `{model, displayName, baseUrl, apiKey, provider}`; the model it starts on is
/// `sessionDefaultSettings.model`.
class DroidAdapter extends SpecAdapter {
  const DroidAdapter() : super(droidSpec);

  static const providerId = 'tresor';
  static const modelsKey = 'customModels';
  static const modelPath = ['sessionDefaultSettings', 'model'];
}

const droidSpec = ClientProfileSpec(
  id: 'droid',
  displayName: 'Droid',
  binNames: ['droid'],
  icon: IconKind.terminal,
  iconSlug: 'factory',
  providerId: DroidAdapter.providerId,
  dirs: [EnvDirProbe('FACTORY_HOME_OVERRIDE'), HomeProbe('.factory')],
  files: [FileSpec('settings.json', ConfigFileFormat.json, 'settings')],
  fields: [
    JsonField('settings', DroidAdapter.modelPath, ProviderModelId()),
    JsonArrayItemField(
      'settings',
      path: [DroidAdapter.modelsKey],
      identityKey: 'model',
      // Identity is the model id itself: one element per model, which is how
      // Droid's own list is keyed.
      identityValue: '',
      identityFromModel: true,
      literalEntries: [('provider', 'openai')],
      baseUrlKey: 'baseUrl',
      apiKeyKey: 'apiKey',
      displayNameKey: 'displayName',
    ),
  ],
);

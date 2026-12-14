import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Cline keeps its providers in `$CLINE_DIR/data/settings`, `~/.cline` by
/// default (`$CLINE_DATA_DIR` moves just the data folder).
///
/// Two consumers read those files, so both are written:
///
///  * **CLI (3.x)** — `providers.json` holds `{version, lastUsedProvider,
///    modes, providers}`; `providers.<id>.settings` carries the endpoint and
///    `lastUsedProvider` names the one a session runs. A provider of the user's
///    own is refused at session start while one is missing from `models.json`
///    (`cline/cline#14180`), so the built-in `openai-compatible` slot is used.
///  * **VS Code extension (4.x)** — reads `globalState.json` (`act/planModeApiProvider`,
///    `act/planModeOpenAiModelId`, `openAiBaseUrl`) and `secrets.json`
///    (`openAiApiKey`) *before* `providers.json`, and only once at start-up.
///    So the extension needs a reload after a write.
///
/// The identity is the model id itself: Cline keys one entry per model, which
/// is why `providers.<slot>` and its `models.json` twin both move together when
/// the picked model changes.
class ClineAdapter extends SpecAdapter {
  const ClineAdapter() : super(clineSpec);

  /// Cline's own openai-compatible provider, which it lists as selectable.
  static const slot = 'openai-compatible';

  /// Identity value for [model]: one entry per model.
  static String entryFor(String model) => 'tresor-$model';

  /// A custom provider entry: named after the model, pointed at the gateway.
  static Map<String, Object?> entry(ClientTarget target, String model) => {
    'settings': {
      'provider': entryFor(model),
      'apiKey': target.apiKey,
      'model': model,
      'baseUrl': target.v1Url,
      // Cline's requests name only the AI SDK, so the header is what says they
      // are Cline's.
      'headers': {'User-Agent': 'cline'},
    },
    'tokenSource': 'manual',
  };

  /// The `models.json` value for the slot, replacing Cline's built-in list.
  ///
  /// The path to it (`providers.<slot>`) is supplied by the field, so this
  /// returns only what sits under that key.
  static Map<String, Object?> models(ClientTarget target, String model) => {
    'provider': {
      'name': entryFor(model),
      'baseUrl': target.v1Url,
      'defaultModelId': model,
    },
    'models': {
      model: {
        'id': model,
        'name': model,
        'capabilities': ['streaming', 'tools'],
      },
    },
  };
}

const clineSpec = ClientProfileSpec(
  id: 'cline',
  displayName: 'Cline',
  binNames: ['cline'],
  icon: IconKind.code,
  iconSlug: 'cline',
  providerId: 'tresor',
  credentialOnlyFiles: {
    'globalState.json',
    'secrets.json',
    'global-settings.json',
  },
  dirs: [EnvDirProbe('CLINE_DIR'), HomeProbe('.cline')],
  files: [
    FileSpec(
      'data/settings/providers.json',
      ConfigFileFormat.json,
      'providers',
    ),
    FileSpec('data/settings/models.json', ConfigFileFormat.json, 'models'),
    FileSpec('data/globalState.json', ConfigFileFormat.json, 'state'),
    FileSpec('data/secrets.json', ConfigFileFormat.json, 'secrets'),
  ],
  fields: [
    // The CLI's provider entry, keyed by the model, and the provider a session
    // runs — the same key.
    JsonObjectField(
      'providers',
      path: ['providers'],
      pathFrom: [PrefixedValue('tresor-')],
      build: _clineEntry,
    ),
    JsonField('providers', ['lastUsedProvider'], PrefixedValue('tresor-')),
    // The slot's model list, which replaces Cline's built-in one.
    JsonObjectField(
      'models',
      path: ['providers', ClineAdapter.slot],
      build: _clineModels,
    ),
  ],
);

Map<String, Object?> _clineEntry(ClientTarget target, String providerId) =>
    ClineAdapter.entry(target, target.model);

Map<String, Object?> _clineModels(ClientTarget target, String providerId) =>
    ClineAdapter.models(target, target.model);

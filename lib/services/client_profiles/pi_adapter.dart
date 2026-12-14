import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Pi (`pi` / pi-coding-agent), which keeps two files under its agent folder.
///
/// `models.json` carries the provider block; `settings.json` names the provider
/// and model a new session starts on. Both must name the same provider, or Pi
/// starts on one the gateway doesn't serve.
final class PiAdapter extends SpecAdapter {
  const PiAdapter() : super(piSpec);

  /// The provider key written into `models.json`.
  static const slot = 'tresor';

  /// The block Pi reads as one provider: its endpoint, key and model catalog.
  ///
  /// `api` is what Pi sends; Chat Completions is the shape every gateway model
  /// can answer on. `sendSessionAffinityHeaders` is not cosmetic — without it
  /// Pi's turns reach the gateway with no session id, so their usage is not
  /// attributed to a conversation.
  static Map<String, Object?> block(ClientTarget target, String model) => {
    'name': slot,
    'baseUrl': target.v1Url,
    'api': 'openai-completions',
    'apiKey': target.apiKey,
    'compat': {'sendSessionAffinityHeaders': true},
    'models': [
      {'id': model, 'name': model},
    ],
  };
}

const piSpec = ClientProfileSpec(
  id: 'pi',
  displayName: 'Pi',
  binNames: ['pi'],
  icon: IconKind.code,
  iconSlug: 'pi',
  providerId: 'tresor',
  // A user's models.json often already names the gateway `Tresor` with its own
  // model catalog. Adopt that key rather than adding a second provider on the
  // same endpoint.
  adoptProviderEndpoint: true,
  dirs: [EnvDirProbe('PI_CODING_AGENT_DIR'), HomeProbe('.pi/agent')],
  files: [
    FileSpec('settings.json', ConfigFileFormat.json, 'settings'),
    FileSpec('models.json', ConfigFileFormat.json, 'models'),
  ],
  fields: [
    // The provider block, and the two settings that must agree with it. The
    // block's key follows the adopted provider id, so both stay in step.
    JsonObjectField(
      'models',
      path: ['providers'],
      pathFrom: [ProviderKey()],
      build: _piBlock,
    ),
    JsonField('settings', ['defaultProvider'], ProviderKey()),
    JsonField('settings', ['defaultModel'], ModelName()),
  ],
);

Map<String, Object?> _piBlock(ClientTarget target, String providerId) =>
    PiAdapter.block(target, target.model);

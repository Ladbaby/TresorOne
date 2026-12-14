import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Qwen Code (a Gemini CLI fork) reads `$QWEN_HOME`, else `~/.qwen`.
///
/// `settings.json` carries the start-up model, an `env` object holding the key,
/// and `security.auth.selectedType`, which must be non-empty or the tool prompts
/// for authentication on start.
///
/// The model provider entry (`modelProviders.openai[]`) is deliberately not
/// written: Qwen keeps one entry per catalog model there, and an entry that names
/// a model the gateway will not serve is worse than none. Pointing `model.name`
/// at the gateway is what routes the traffic.
class QwenCodeAdapter extends SpecAdapter {
  const QwenCodeAdapter() : super(qwenCodeSpec);

  static const modelKey = 'name';
  static const baseUrlKey = 'baseUrl';
  static const authType = 'openai';

  /// The key's variable name. Deliberately unusual so a value the user exported
  /// in their shell does not shadow ours.
  static const envKey = 'TRESOR_QWEN_API_KEY';
}

const qwenCodeSpec = ClientProfileSpec(
  id: 'qwen',
  displayName: 'Qwen Code',
  binNames: ['qwen'],
  icon: IconKind.terminal,
  iconSlug: 'alibabacloud',
  providerId: 'qwen',
  credentialOnlyFiles: {'oauth_creds.json'},
  dirs: [EnvDirProbe('QWEN_HOME'), HomeProbe('.qwen')],
  files: [FileSpec('settings.json', ConfigFileFormat.json, 'settings')],
  fields: [
    JsonField('settings', ['model', QwenCodeAdapter.modelKey], ModelName()),
    JsonField('settings', ['model', QwenCodeAdapter.baseUrlKey], V1Url()),
    JsonField('settings', [
      'security',
      'auth',
      'selectedType',
    ], Literal(QwenCodeAdapter.authType)),
    JsonField('settings', ['env', QwenCodeAdapter.envKey], ApiKey()),
  ],
);

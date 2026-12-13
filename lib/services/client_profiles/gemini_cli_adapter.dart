import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Gemini CLI splits its configuration across two files:
/// `~/.gemini/settings.json` for behaviour and `~/.gemini/.env` for endpoints and
/// keys.
///
/// Both must change together, which is why a patch carries a `fileRole`. This is
/// a [CustomAdapter] rather than a [ClientProfileSpec]: a settings.json that
/// fails to parse must suppress the `.env` patches too, and a per-field table
/// cannot express a cross-file precondition. The fields are still ordinary
/// [ProfileField]s, so patch construction is not duplicated.
class GeminiCliAdapter extends CustomAdapter {
  const GeminiCliAdapter();

  @override
  String get id => 'gemini-cli';

  @override
  String get displayName => 'Gemini CLI';

  @override
  List<String> get binNames => const ['gemini'];

  @override
  IconKind get icon => IconKind.wand;

  @override
  String? get iconSlug => 'googlegemini';

  @override
  Set<String> get credentialOnlyFiles => const {
    'oauth_creds.json',
    'google_accounts.json',
  };

  /// `~/.gemini/{settings.json,.env}`, honouring `GEMINI_CONFIG_DIR`.
  @override
  List<ClientFile> resolveFiles(HostPaths host) {
    final dir =
        host.envDir('GEMINI_CONFIG_DIR') ??
        ClientProfileAdapter.joinConfigPath(host.home, '.gemini');
    return [
      ClientFile(
        path: ClientProfileAdapter.joinConfigPath(dir, 'settings.json'),
        format: ConfigFileFormat.json,
        role: 'settings',
      ),
      ClientFile(
        path: ClientProfileAdapter.joinConfigPath(dir, '.env'),
        format: ConfigFileFormat.dotenv,
        role: 'env',
        mayBeCreated: true,
      ),
    ];
  }

  static const selectedTypeField = 'security.auth.selectedType';
  static const modelNameField = 'model.name';
  static const baseUrlEnvKey = 'ANTHROPIC_BASE_URL';
  static const apiKeyEnvKey = 'ANTHROPIC_API_KEY';

  static const fields = <ProfileField>[
    JsonField('settings', [
      'security',
      'auth',
      'selectedType',
    ], Literal('anthropic')),
    JsonField('settings', ['model', 'name'], ModelName()),
    EnvField('env', baseUrlEnvKey, V1Url()),
    EnvField('env', apiKeyEnvKey, ApiKey()),
  ];

  @override
  ClientAudit computeAudit({
    required HostPaths host,
    required ClientTarget? target,
    required ClientApplyRecord? applied,
    required Map<String, StashEntry> stash,
  }) {
    final files = resolveFiles(host);
    final settings = files.first;
    final installed = isInstalled(host);

    final settingsText = ClientProfileAdapter.readText(settings.path);
    final envText = ClientProfileAdapter.readText(files[1].path);
    final exists = settingsText.isNotEmpty || envText.isNotEmpty;

    final settingsOk = ClientProfileAdapter.parses(
      settings.path,
      ConfigFileFormat.json,
    );

    final texts = {'settings': settingsText, 'env': envText};
    final current = <String, String>{};
    if (settingsOk) {
      for (final field in fields) {
        final value = field.read(texts[field.role] ?? '');
        if (value != null) current[field.fieldKeySuffix] = value;
      }
    }

    final patches = <ConfigPatch>[];
    if (target != null && settingsOk && (installed || exists)) {
      for (final field in fields) {
        final patch = field.patch(
          current: current[field.fieldKeySuffix],
          target: target,
          providerId: 'tresor',
          sourceText: texts[field.role] ?? '',
          clientId: id,
        );
        if (patch != null) patches.add(patch);
      }
    }

    return buildAudit(
      files: files,
      installed: installed,
      fileExists: exists,
      parseOk: settingsOk,
      issues: baseIssues(
        installed: installed,
        parseOk: settingsOk,
        target: target,
      ),
      currentValues: current,
      patches: patches,
      target: target,
      applied: applied,
    );
  }
}

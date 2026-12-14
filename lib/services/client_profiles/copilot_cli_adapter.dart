import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// GitHub Copilot CLI reads `$COPILOT_HOME`, else `~/.copilot`.
///
/// `settings.json` holds the chosen model; `providers.json` (BYOK, no GitHub
/// sign-in needed) holds a `providers[]` array, where our element carries the
/// gateway's URL and key.
///
/// Detection deliberately ignores the directory: Copilot's JetBrains and VS Code
/// plugins write `~/.copilot` too, so a populated folder proves nothing — only
/// `settings.json` or the `copilot` binary do.
class CopilotCliAdapter extends SpecAdapter {
  const CopilotCliAdapter() : super(copilotCliSpec);

  static const providerId = 'tresor';
}

const copilotCliSpec = ClientProfileSpec(
  id: 'copilot',
  displayName: 'Copilot CLI',
  binNames: ['copilot'],
  icon: IconKind.terminal,
  iconSlug: 'githubcopilot',
  providerId: CopilotCliAdapter.providerId,
  // The folder is shared with Copilot's IDE plugins, so entries they write
  // (sign-in, caches) must not count as proof the CLI is installed.
  // VS Code also ships a `copilot` launcher of its own, so a PATH hit inside an
  // editor install does not count either.
  binNotEditorLauncher: true,
  credentialOnlyFiles: {
    'config.json',
    'history.yml',
    'mcp-config.json',
    'instructions.md',
    'agents',
    'skills',
    'hooks',
    'prompts',
    'ide',
  },
  dirs: [EnvDirProbe('COPILOT_HOME'), HomeProbe('.copilot')],
  files: [
    FileSpec('settings.json', ConfigFileFormat.json, 'settings'),
    FileSpec('providers.json', ConfigFileFormat.json, 'providers'),
  ],
  fields: [
    JsonField('settings', ['model'], ProviderModelId()),
    JsonArrayItemField(
      'providers',
      path: ['providers'],
      identityKey: 'name',
      identityValue: CopilotCliAdapter.providerId,
      literalEntries: [('type', 'openai')],
      baseUrlKey: 'baseUrl',
      apiKeyKey: 'apiKey',
    ),
  ],
);

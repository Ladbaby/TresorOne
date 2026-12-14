import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Charm's Crush reads `crush.json` from its config directory: `$XDG_CONFIG_HOME`
/// or `~/.config`, and `%LOCALAPPDATA%` on Windows.
///
/// Providers live under `providers.<id>` as
/// `{type, base_url, api_key}`, and the tool's active model is
/// `<provider>/<model>` in the data file. Crush reads its data file *after* the
/// config file, so a pick saved there wins — writing the config alone is enough
/// for a machine that has never run Crush, which is the case we act on.
class CrushAdapter extends SpecAdapter {
  const CrushAdapter() : super(crushSpec);

  static const providerId = 'tresor';
}

const crushSpec = ClientProfileSpec(
  id: 'crush',
  displayName: 'Crush',
  binNames: ['crush'],
  icon: IconKind.code,
  iconSlug: 'charm',
  providerId: CrushAdapter.providerId,
  dirs: [ConfigHomeProbe('crush'), AppDataProbe('crush')],
  files: [FileSpec('crush.json', ConfigFileFormat.json, 'config')],
  fields: [
    JsonField('config', [
      'providers',
      CrushAdapter.providerId,
      'type',
    ], Literal('openai')),
    JsonField('config', [
      'providers',
      CrushAdapter.providerId,
      'base_url',
    ], V1Url()),
    JsonField('config', [
      'providers',
      CrushAdapter.providerId,
      'api_key',
    ], ApiKey()),
  ],
);

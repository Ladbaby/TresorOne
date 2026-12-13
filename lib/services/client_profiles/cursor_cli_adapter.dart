import '../../models/client_profile.dart';
import 'client_adapter.dart';
import 'profile_spec.dart';

/// Cursor CLI keeps its model choice in `~/.cursor/cli-config.json`.
///
/// **Model names only.** Cursor CLI takes its endpoint from a place that cannot
/// be verified or written by a config file, so this adapter deliberately does not
/// claim to point Cursor at the gateway: it only renames the model so an
/// already-rewired Cursor requests an alias the gateway serves. The row shows a
/// "model only" chip for the same reason.
class CursorCliAdapter extends SpecAdapter {
  const CursorCliAdapter() : super(cursorCliSpec);

  static const modelIdField = 'model.modelId';
  static const displayModelIdField = 'model.displayModelId';
  static const displayNameField = 'model.displayName';
}

const cursorCliSpec = ClientProfileSpec(
  id: 'cursor-cli',
  displayName: 'Cursor CLI',
  binNames: ['cursor-agent', 'cursor'],
  icon: IconKind.code,
  iconSlug: 'cursor',
  supportsEndpoint: false,
  credentialOnlyFiles: {'cli-auth.json'},
  dirs: [EnvDirProbe('CURSOR_CONFIG_DIR'), HomeProbe('.cursor')],
  files: [FileSpec('cli-config.json', ConfigFileFormat.json, 'config')],
  fields: [
    JsonField('config', ['model', 'modelId'], ModelName()),
    JsonField('config', ['model', 'displayModelId'], PrefixedValue('tresor/')),
    JsonField('config', ['model', 'displayName'], ModelName()),
  ],
);

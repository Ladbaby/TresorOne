import 'dart:convert';
import 'dart:io';

import '../../models/client_profile.dart';
import '../config_edit/atomic_file.dart';

/// Persists the key/model selection, the stash of original values, and which
/// clients have been applied.
///
/// One JSON file beside `tresor_local.yaml` in TresorOne's own directory. Not
/// SharedPreferences: the stash holds the user's *previous* vendor keys, and a
/// prefs database shared with unrelated UI state is the wrong place for them.
class ClientProfilesStateStore {
  /// Directory holding the file; injectable for tests.
  final String directory;

  const ClientProfilesStateStore({required this.directory});

  String get filePath => '$directory/client_profiles.json';

  /// Loads the snapshot, returning [ClientProfilesSnapshot.empty] when the file
  /// is missing or unreadable. A corrupt state file must never block the
  /// feature — the worst case is losing drift detection until the next apply.
  Future<ClientProfilesSnapshot> load() async {
    final file = File(filePath);
    if (!await file.exists()) return ClientProfilesSnapshot.empty;
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return ClientProfilesSnapshot.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return ClientProfilesSnapshot.empty;
      return ClientProfilesSnapshot.fromJson(
        decoded.map((key, value) => MapEntry('$key', value)),
      );
    } on FormatException {
      return ClientProfilesSnapshot.empty;
    } on FileSystemException {
      return ClientProfilesSnapshot.empty;
    }
  }

  /// Writes the snapshot atomically.
  Future<void> save(ClientProfilesSnapshot snapshot) async {
    final dir = Directory(directory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final encoded = const JsonEncoder.withIndent(
      '  ',
    ).convert(snapshot.toJson());
    final doc = await readConfigDocument(filePath);
    await writeConfigDocumentAtomic(doc, encoded);
  }
}

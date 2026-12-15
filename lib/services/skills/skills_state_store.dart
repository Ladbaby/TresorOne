import 'dart:convert';
import 'dart:io';

import '../../models/skill.dart';
import '../config_edit/atomic_file.dart';

/// Persists the skill index — which skills exist, where they came from, and
/// which agents each one was given to.
///
/// One JSON file inside the library folder (`<skills dir>/library.json`), not
/// beside `tresor_local.yaml`: the folder a user backs up or copies to another
/// machine then carries its own index, and `Tresor/` stays "daemon state only".
/// Magpie keeps its index in its app config dir; this is the one deliberate
/// divergence.
class SkillsStateStore {
  /// The library folder; injectable for tests.
  final String directory;

  const SkillsStateStore({required this.directory});

  String get filePath => '$directory/library.json';

  /// Loads the index, returning [SkillsSnapshot.empty] when the file is missing
  /// or unreadable.
  ///
  /// A corrupt index must never block the feature: the worst case is losing the
  /// *distribution record*, since the skill folders and their frontmatter survive
  /// and are rediscovered on the next scan.
  Future<SkillsSnapshot> load() async {
    final file = File(filePath);
    if (!await file.exists()) return SkillsSnapshot.empty;
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return SkillsSnapshot.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return SkillsSnapshot.empty;
      return SkillsSnapshot.fromJson(
        decoded.map((key, value) => MapEntry('$key', value)),
      );
    } on FormatException {
      return SkillsSnapshot.empty;
    } on FileSystemException {
      return SkillsSnapshot.empty;
    }
  }

  /// Writes the index atomically.
  Future<void> save(SkillsSnapshot snapshot) async {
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

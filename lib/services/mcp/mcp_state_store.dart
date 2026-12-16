import 'dart:convert';
import 'dart:io';

import '../../models/mcp_server.dart';
import '../config_edit/atomic_file.dart';

/// Persists the MCP server index — which servers exist and which agents each
/// one is given to.
///
/// One JSON file inside the library folder (`<mcp dir>/servers.json`), the same
/// reasoning as [SkillsStateStore]: the folder a user backs up carries its own
/// index, and `Tresor/` stays "daemon state only".
class McpStateStore {
  /// The library folder; injectable for tests.
  final String directory;

  const McpStateStore({required this.directory});

  String get filePath => '$directory/servers.json';

  /// Loads the index, returning [McpServersSnapshot.empty] when the file is
  /// missing or unreadable.
  ///
  /// A corrupt index must never block the feature: the servers still live in
  /// the agents' own config files and are rediscovered as "in your agents" on
  /// the next scan.
  Future<McpServersSnapshot> load() async {
    final file = File(filePath);
    if (!await file.exists()) return McpServersSnapshot.empty;
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return McpServersSnapshot.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return McpServersSnapshot.empty;
      return McpServersSnapshot.fromJson(
        decoded.map((key, value) => MapEntry('$key', value)),
      );
    } on FormatException {
      return McpServersSnapshot.empty;
    } on FileSystemException {
      return McpServersSnapshot.empty;
    }
  }

  /// Writes the index atomically.
  Future<void> save(McpServersSnapshot snapshot) async {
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

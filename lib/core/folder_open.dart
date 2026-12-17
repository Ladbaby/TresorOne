import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a folder in the platform's file manager.
///
/// A provider so tests can record what would have been opened instead of
/// spawning Finder, Explorer or xdg-open.
final folderOpenerProvider = Provider<Future<bool> Function(String)>((ref) {
  return openFolder;
});

/// Opens [dir] in the OS file manager. Returns false when the folder is
/// missing or the platform's opener is unavailable.
Future<bool> openFolder(String dir) async {
  if (!Directory(dir).existsSync()) return false;
  try {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [dir]);
      return true;
    }
    if (Platform.isMacOS) {
      final r = await Process.run('open', [dir]);
      return r.exitCode == 0;
    }
    final r = await Process.run('xdg-open', [dir]);
    return r.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// Opens [dir] through [folderOpenerProvider] and reports a failure to the
/// caller as a plain bool, so a page can show a snackbar.
Future<bool> revealFolder(WidgetRef ref, String dir) =>
    ref.read(folderOpenerProvider)(dir);

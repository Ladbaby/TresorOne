import 'dart:io';

/// True when [binPath] is a launcher shipped by a code editor rather than the
/// tool itself.
///
/// VS Code 1.143 puts a `copilot-shim` launcher in its own install folder and
/// adds it to `PATH`; running it only prompts the user to install the Copilot
/// CLI. Trusting the name alone therefore reports Copilot CLI on machines that
/// have only the editor extension.
///
/// Recognition mirrors magpie's `editorLauncher`: walk up to three levels from
/// the executable and look for a VS Code / Cursor install, either a
/// `product.json` in the folder or a `<commit-hash>/resources/app` build
/// directory.
bool isEditorLauncher(String binPath) {
  var dir = File(binPath).absolute.parent;
  for (var level = 0; level < 3; level++) {
    if (File(_p(dir.path, 'product.json')).existsSync()) return true;
    if (File(
      _p(_p(_p(dir.path, 'resources'), 'app'), 'product.json'),
    ).existsSync()) {
      return true;
    }
    if (_hasVendoredBuild(dir)) return true;

    final up = dir.parent;
    if (up.path == dir.path) break;
    dir = up;
  }
  return false;
}

/// A `<commit>/resources/app/product.json` build directory, which is how
/// Windows VS Code lays out a versioned install.
bool _hasVendoredBuild(Directory dir) {
  final List<FileSystemEntity> entries;
  try {
    entries = dir.listSync(followLinks: false);
  } on FileSystemException {
    return false;
  }
  for (final entry in entries) {
    if (entry is! Directory) continue;
    final name = entry.path.split(Platform.pathSeparator).last;
    if (!_isCommitHashName(name)) continue;
    if (File(
      _p(_p(_p(entry.path, 'resources'), 'app'), 'product.json'),
    ).existsSync()) {
      return true;
    }
  }
  return false;
}

/// A folder named as a build's short commit: 7+ hexadecimal characters.
bool _isCommitHashName(String name) {
  if (name.length < 7) return false;
  for (final unit in name.codeUnits) {
    final isDigit = unit >= 0x30 && unit <= 0x39;
    final isLower = unit >= 0x61 && unit <= 0x66;
    final isUpper = unit >= 0x41 && unit <= 0x46;
    if (!isDigit && !isLower && !isUpper) return false;
  }
  return true;
}

String _p(String a, String b) => '$a${Platform.pathSeparator}$b';

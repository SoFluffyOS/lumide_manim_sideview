import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves a path relative to the plugin's installation root directory.
String pluginFile(String relativePath) {
  final root = _resolvePluginRoot();
  return p.normalize(p.join(root, relativePath));
}

String _resolvePluginRoot() {
  try {
    final scriptDir = p.dirname(Platform.script.toFilePath());
    final parent = p.dirname(scriptDir);
    if (File(p.join(parent, 'plugin.yaml')).existsSync()) {
      return parent;
    }
    if (File(p.join(scriptDir, 'plugin.yaml')).existsSync()) {
      return scriptDir;
    }
  } catch (_) {
    // Platform.script may not be a file: URI in some test runners.
  }
  return Directory.current.path;
}

/// Converts a `file:` URI or raw path string to a local filesystem path.
String filePathOf(String uriOrPath) {
  if (uriOrPath.startsWith('file://')) {
    return Uri.parse(uriOrPath).toFilePath();
  }
  return uriOrPath;
}

/// Converts a local filesystem path to a `file:` URI string.
String fileUriOf(String fsPath) {
  return Uri.file(fsPath).toString();
}

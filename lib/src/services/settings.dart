import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/services/plugin_paths.dart';

/// Reads the plugin's settings, for the folder of a source file when given.
class Settings {
  const Settings(this._workspace);

  final LumideWorkspace _workspace;

  Future<bool> flag(String key, bool fallback, {String? srcPath}) async {
    final value = await _read(key, srcPath);
    return value is bool ? value : fallback;
  }

  Future<String> text(String key, String fallback, {String? srcPath}) async {
    final value = await _read(key, srcPath);
    return value is String ? value : fallback;
  }

  Future<Object?> _read(String key, String? srcPath) {
    final scope = srcPath == null ? null : fileUriOf(srcPath);
    return _workspace.getConfiguration(key, scope: scope);
  }
}

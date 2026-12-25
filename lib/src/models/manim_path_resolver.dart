import 'dart:io';

import 'package:path/path.dart' as p;

/// Result of resolving a Manim executable and its environment.
class ResolvedManim {
  const ResolvedManim({
    required this.executable,
    this.binDir,
  });

  final String executable;
  final String? binDir;
}

/// Resolves `manim` next to a Python interpreter directory (handling conda
/// prefixes on Windows where `python.exe` is at root and `manim.exe` is under
/// `Scripts/`).
({String manim, String binDir}) resolveManimNextToPython(
  String pythonBinDir,
  String requestedManim, {
  bool? isWindows,
  bool Function(String path)? fileExists,
}) {
  final windows = isWindows ?? Platform.isWindows;
  final ctx = isWindows == null ? p.context : (windows ? p.windows : p.posix);
  final exists = fileExists ?? (path) => File(path).existsSync();
  final exeName = windows && !requestedManim.endsWith('.exe')
      ? '$requestedManim.exe'
      : requestedManim;

  final direct = ctx.join(pythonBinDir, exeName);
  if (exists(direct)) {
    return (manim: direct, binDir: pythonBinDir);
  }

  if (windows) {
    final scriptsDir = ctx.join(pythonBinDir, 'Scripts');
    final inScripts = ctx.join(scriptsDir, exeName);
    if (exists(inScripts)) {
      return (manim: inScripts, binDir: scriptsDir);
    }
  }

  return (manim: direct, binDir: pythonBinDir);
}

/// Builds environment overrides for spawning Manim so virtualenvs and conda
/// environments (and sibling `ffmpeg`) are on `PATH`.
Map<String, String> buildSpawnEnv(
  String manimExe, {
  String? binDir,
  Map<String, String>? baseEnv,
  bool? isWindows,
}) {
  final windows = isWindows ?? Platform.isWindows;
  // Piped output otherwise uses the system code page on Windows, while Lumide
  // reads UTF-8.
  final env = <String, String>{'PYTHONIOENCODING': 'utf-8'};
  final effectiveBinDir =
      binDir ?? (p.isAbsolute(manimExe) ? p.dirname(manimExe) : null);

  if (effectiveBinDir == null || effectiveBinDir.isEmpty) {
    return env;
  }

  final sep = windows ? ';' : ':';
  final parentEnv = baseEnv ?? Platform.environment;
  final currentPath = parentEnv['PATH'] ?? parentEnv['Path'] ?? '';

  final condaPrefix = _detectCondaPrefix(effectiveBinDir, windows: windows);
  if (condaPrefix != null) {
    env['CONDA_PREFIX'] = condaPrefix;
    final extraDirs = windows
        ? [
            effectiveBinDir,
            condaPrefix,
            p.join(condaPrefix, 'Library', 'mingw-w64', 'bin'),
            p.join(condaPrefix, 'Library', 'usr', 'bin'),
            p.join(condaPrefix, 'Library', 'bin'),
            p.join(condaPrefix, 'Scripts'),
          ]
        : [effectiveBinDir];
    env['PATH'] = _prependPathDirs(extraDirs, currentPath, sep);
  } else {
    env['PATH'] = _prependPathDirs([effectiveBinDir], currentPath, sep);
  }

  return env;
}

String? _detectCondaPrefix(String binDir, {required bool windows}) {
  final normalized = p.normalize(binDir);
  final folderName = p.basename(normalized).toLowerCase();
  if (windows && folderName == 'scripts') {
    final prefix = p.dirname(normalized);
    if (Directory(p.join(prefix, 'conda-meta')).existsSync()) {
      return prefix;
    }
  } else if (!windows && folderName == 'bin') {
    final prefix = p.dirname(normalized);
    if (Directory(p.join(prefix, 'conda-meta')).existsSync()) {
      return prefix;
    }
  }
  return null;
}

String _prependPathDirs(List<String> dirs, String currentPath, String sep) {
  final seen = <String>{};
  final result = <String>[];
  for (final d in dirs) {
    if (d.isNotEmpty && seen.add(d)) {
      result.add(d);
    }
  }
  if (currentPath.isNotEmpty) {
    result.add(currentPath);
  }
  return result.join(sep);
}

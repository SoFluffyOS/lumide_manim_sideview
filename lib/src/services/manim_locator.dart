import 'dart:io';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/constants.dart';
import 'package:lumide_manim_sideview/src/models/models.dart';
import 'package:lumide_manim_sideview/src/services/plugin_paths.dart';
import 'package:lumide_manim_sideview/src/services/settings.dart';
import 'package:path/path.dart' as p;

/// Manim could not be found; the message says what to do about it.
class ManimNotFoundException implements Exception {
  const ManimNotFoundException(this.configured);

  final String configured;

  @override
  String toString() =>
      'Could not find "$configured". Install Manim in your project\'s virtual '
      'environment, or set $confDefaultManimPath in settings.';
}

/// Finds the Manim a source file should render with: the configured path,
/// the project's virtual environment, the Python chosen in Lumide, `PATH`,
/// then the usual install folders.
class ManimLocator {
  ManimLocator(this._context) : _settings = Settings(_context.workspace);

  final LumideContext _context;
  final Settings _settings;

  /// Throws a [ManimNotFoundException] when there is none.
  Future<ResolvedManim> locate({String? srcPath}) async {
    final setting = await _settings.text(
      confDefaultManimPath,
      defaultManimPath,
      srcPath: srcPath,
    );
    final configured = switch (setting.trim()) {
      '' || '.' => defaultManimPath,
      final value => value,
    };

    if (p.isAbsolute(configured)) {
      final path = switch (Directory(configured).existsSync()) {
        true => resolveManimNextToPython(configured, defaultManimPath).manim,
        false => configured,
      };
      return _existing(path) ?? (throw ManimNotFoundException(configured));
    }

    final folder = await _workspaceFolder(srcPath);
    return _inVirtualEnvironment(configured, srcPath, folder) ??
        await _nextToSelectedPython(configured, folder) ??
        await _onPath(configured) ??
        _inCommonFolders(configured) ??
        (throw ManimNotFoundException(configured));
  }

  Future<String?> _workspaceFolder(String? srcPath) async {
    if (srcPath != null) {
      final folder =
          await _context.workspace.getWorkspaceFolder(fileUriOf(srcPath));
      if (folder != null) return filePathOf(folder.uri);
    }
    final root = await _context.workspace.getRootUri();
    return root == null ? null : filePathOf(root);
  }

  /// Looks in every folder from the source file up to its workspace folder.
  ResolvedManim? _inVirtualEnvironment(
    String name,
    String? srcPath,
    String? folder,
  ) {
    final searched = <String>[];
    if (srcPath != null) {
      var directory = p.dirname(srcPath);
      searched.add(directory);
      while (folder != null && p.isWithin(folder, directory)) {
        directory = p.dirname(directory);
        searched.add(directory);
      }
    }
    if (folder != null && !searched.any((dir) => p.equals(dir, folder))) {
      searched.add(folder);
    }

    final binFolder = Platform.isWindows ? 'Scripts' : 'bin';
    for (final directory in searched) {
      for (final environment in const ['.venv', 'venv']) {
        final bin = p.join(directory, environment, binFolder);
        final manim = _existing(resolveManimNextToPython(bin, name).manim);
        if (manim != null) return manim;
      }
    }
    return null;
  }

  Future<ResolvedManim?> _nextToSelectedPython(
    String name,
    String? folder,
  ) async {
    try {
      final python = await _context.sdks.resolve(
        LumideSdkResolveRequest(
          kind: const LumideSdkKind('python'),
          workspacePath: folder,
        ),
      );
      if (python == null || !p.isAbsolute(python.executable)) return null;
      final bin = p.dirname(python.executable);
      return _existing(resolveManimNextToPython(bin, name).manim);
    } catch (_) {
      // No Python plugin is installed.
      return null;
    }
  }

  Future<ResolvedManim?> _onPath(String name) async {
    try {
      final result = await _context.shell.run(
        Platform.isWindows ? 'where' : 'which',
        [name],
      );
      if (result.exitCode != 0) return null;
      final path = result.stdout.trim().split('\n').first.trim();
      return path.isEmpty ? null : _existing(path);
    } catch (_) {
      return null;
    }
  }

  /// Apps started from the macOS Dock often miss the shell's `PATH`.
  ResolvedManim? _inCommonFolders(String name) {
    if (Platform.isWindows) return null;
    final home = Platform.environment['HOME'];
    final folders = [
      if (home != null) ...[
        p.join(home, '.local', 'bin'),
        p.join(home, '.pyenv', 'shims'),
        p.join(home, 'miniconda3', 'bin'),
        p.join(home, 'anaconda3', 'bin'),
      ],
      '/opt/homebrew/bin',
      '/usr/local/bin',
    ];
    for (final folder in folders) {
      final manim = _existing(p.join(folder, name));
      if (manim != null) return manim;
    }
    return null;
  }

  ResolvedManim? _existing(String path) {
    if (!File(path).existsSync()) return null;
    return ResolvedManim(executable: path, binDir: p.dirname(path));
  }
}

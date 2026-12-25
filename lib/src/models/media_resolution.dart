import 'dart:io';

import 'package:path/path.dart' as p;

/// A rendered video or image file.
class ResolvedMedia {
  const ResolvedMedia(this.mediaPath);

  final String mediaPath;

  /// Whether the preview shows the file as a picture; GIFs do not play in
  /// a video element.
  bool get isImage => _isImagePath(mediaPath);
}

const _imageExtensions = {'.png', '.gif'};
const _mediaExtensions = {..._imageExtensions, '.mp4', '.mov', '.webm'};

bool _isImagePath(String path) =>
    _imageExtensions.contains(p.extension(path).toLowerCase());

/// The quoted path ends at a quote that ends the line, apart from the source
/// location Manim prints there: a path may hold an apostrophe itself.
final _reFileReady = RegExp(
  r"File\s*ready\s*at\s*'(?<path>[\s\S]*?)'[ \t]*(?:\w+\.py:\d+)?[ \t\r]*(?:\n|$)",
);

List<String> _wrapSegments(String rawPath) {
  return rawPath
      .replaceAll('\r', '')
      .split('\n')
      .map((s) => s.replaceAll(RegExp(r'^[ \t]+|[ \t]+$'), ''))
      .toList();
}

List<String> _pathCandidates(String rawPath) {
  final segments = _wrapSegments(rawPath);
  final junctions = segments.length - 1;
  if (junctions <= 0) {
    return [segments.isEmpty ? '' : segments.first];
  }
  const maxJunctions = 10;
  if (junctions > maxJunctions) {
    return [segments.join()];
  }
  final candidates = <String>[];
  final total = 1 << junctions;
  for (var mask = 0; mask < total; mask++) {
    final buffer = StringBuffer(segments.first);
    for (var i = 0; i < junctions; i++) {
      if ((mask & (1 << i)) != 0) {
        buffer.write(' ');
      }
      buffer.write(segments[i + 1]);
    }
    candidates.add(buffer.toString());
  }
  return candidates;
}

/// Finds the output file Manim reported in its logs.
///
/// Prefers an image entry if present; otherwise takes the last `File ready at`
/// entry, since videos log one line per partial movie file plus a final entry
/// for the merged output.
ResolvedMedia? parseMediaOutputFromLog(
  String stdoutLogbook, {
  bool Function(String path)? exists,
}) {
  final rawPaths = [
    for (final match in _reFileReady.allMatches(stdoutLogbook))
      match.namedGroup('path') ?? '',
  ];
  if (rawPaths.isEmpty) return null;

  final rawPath = rawPaths.lastWhere(
    (raw) => _isImagePath(_wrapSegments(raw).join()),
    orElse: () => rawPaths.last,
  );
  final candidates = _pathCandidates(rawPath);
  return ResolvedMedia(
    candidates.firstWhere(
      exists ?? (path) => File(path).existsSync(),
      orElse: () => candidates.first,
    ),
  );
}

const _partialMoviesFolder = 'partial_movie_files';
const _maxSearchDepth = 5;

/// Finds the newest video or image of [sceneName] written since [since]
/// below [roots], for renders whose log does not name the file.
Future<ResolvedMedia?> findRenderedMedia(
  Iterable<String> roots,
  String sceneName, {
  required DateTime since,
}) async {
  String? newest;
  DateTime? newestTime;
  await for (final file in _filesWrittenSince(since, roots)) {
    if (p.split(file.path).contains(_partialMoviesFolder)) continue;
    final name = p.basenameWithoutExtension(file.path);
    if (name != sceneName && !name.startsWith('${sceneName}_ManimCE_')) {
      continue;
    }
    final modified = file.statSync().modified;
    if (newestTime != null && !modified.isAfter(newestTime)) continue;
    newest = file.path;
    newestTime = modified;
  }
  return newest == null ? null : ResolvedMedia(newest);
}

/// Deletes the cached clips of [sceneName] written since [since].
///
/// Manim writes a clip straight to its place in the cache. One cut off when
/// the process was killed would be reused, and break every later render.
Future<void> deleteClipsWrittenSince(
  DateTime since,
  Iterable<String> roots,
  String sceneName,
) async {
  await for (final file in _filesWrittenSince(since, roots)) {
    final folder = p.dirname(file.path);
    final isClip = p.basename(folder) == sceneName &&
        p.basename(p.dirname(folder)) == _partialMoviesFolder;
    if (!isClip) continue;
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

Stream<File> _filesWrittenSince(
  DateTime since,
  Iterable<String> roots,
) async* {
  // Some file systems only store whole seconds.
  final earliest = since.subtract(const Duration(seconds: 1));
  final seen = <String>{};
  var level = [for (final root in roots) Directory(root)];
  for (var depth = 0; depth < _maxSearchDepth && level.isNotEmpty; depth++) {
    final next = <Directory>[];
    for (final directory in level) {
      if (!seen.add(directory.path)) continue;
      try {
        await for (final entity in directory.list(followLinks: false)) {
          if (p.basename(entity.path).startsWith('.')) continue;
          if (entity is Directory) next.add(entity);
          if (entity is! File) continue;
          final extension = p.extension(entity.path).toLowerCase();
          if (!_mediaExtensions.contains(extension)) continue;
          if (entity.statSync().modified.isBefore(earliest)) continue;
          yield entity;
        }
      } on FileSystemException {
        // Missing or not readable.
      }
    }
    level = next;
  }
}

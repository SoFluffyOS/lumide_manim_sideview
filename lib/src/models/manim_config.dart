import 'dart:convert';

import 'package:path/path.dart' as p;

/// Where Manim writes its files, from `manim.cfg` or the stored defaults.
class ManimConfig {
  const ManimConfig({
    this.mediaDir = 'media',
    this.videoDir = '{media_dir}/videos/{module_name}/{quality}',
    this.imagesDir = '{media_dir}/images/{module_name}',
  });

  factory ManimConfig.fromJson(Map<String, dynamic> json) {
    return const ManimConfig().copyWith(
      mediaDir: _nonEmpty(json['media_dir']?.toString()),
      videoDir: _nonEmpty(json['video_dir']?.toString()),
      imagesDir: _nonEmpty(json['images_dir']?.toString()),
    );
  }

  final String mediaDir;
  final String videoDir;
  final String imagesDir;

  ManimConfig copyWith({
    String? mediaDir,
    String? videoDir,
    String? imagesDir,
  }) {
    return ManimConfig(
      mediaDir: mediaDir ?? this.mediaDir,
      videoDir: videoDir ?? this.videoDir,
      imagesDir: imagesDir ?? this.imagesDir,
    );
  }

  Map<String, dynamic> toJson() => {
        'media_dir': mediaDir,
        'video_dir': videoDir,
        'images_dir': imagesDir,
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

/// Active render configuration for a Python source file and scene.
class RunningConfig {
  RunningConfig({
    required this.srcPath,
    required this.sceneName,
    required this.isUsingConfFile,
    required this.manimConfig,
    this.lastFrameOnly = false,
  });

  final String srcPath;
  String sceneName;
  bool isUsingConfFile;
  ManimConfig manimConfig;

  /// Whether to render the scene's last frame as an image, not the video.
  bool lastFrameOnly;

  String get moduleName => p.basenameWithoutExtension(srcPath);

  String get srcRootFolder => p.dirname(srcPath);

  /// The folders the scene's videos and images are written below.
  ///
  /// The quality part of a path depends on flags, `manim.cfg` and the scene
  /// itself, so a path ends before the first part that is not known.
  Set<String> get outputRoots => {
        _outputRoot(manimConfig.videoDir),
        _outputRoot(manimConfig.imagesDir),
      };

  String _outputRoot(String template) {
    final filled = template
        .replaceAll('{media_dir}', manimConfig.mediaDir)
        .replaceAll('{module_name}', moduleName)
        .replaceAll('{scene_name}', sceneName);
    final known = p.split(filled).takeWhile((part) => !part.contains('{'));
    return p.normalize(p.joinAll([srcRootFolder, ...known]));
  }
}

/// Parses `[CLI]` options from a `manim.cfg` INI file on top of [base].
///
/// Throws [FormatException] if the `[CLI]` section is missing.
ManimConfig parseManimCfgIni(String iniContent, ManimConfig base) {
  final lines = iniContent.split(RegExp(r'\r?\n'));
  var inCliSection = false;
  var foundCliSection = false;
  final options = <String, String>{};

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) {
      continue;
    }
    if (line.startsWith('[') && line.endsWith(']')) {
      final section = line.substring(1, line.length - 1).trim();
      inCliSection = section == 'CLI';
      if (inCliSection) {
        foundCliSection = true;
      }
      continue;
    }
    if (!inCliSection) continue;

    final eqIndex = line.indexOf('=');
    final colonIndex = line.indexOf(':');
    final sepIndex = switch ((eqIndex, colonIndex)) {
      (>= 0, >= 0) => eqIndex < colonIndex ? eqIndex : colonIndex,
      (>= 0, _) => eqIndex,
      (_, >= 0) => colonIndex,
      _ => -1,
    };
    if (sepIndex <= 0) continue;

    final key = line.substring(0, sepIndex).trim();
    final value = line.substring(sepIndex + 1).trim();
    options[key] = value;
  }

  if (!foundCliSection) {
    throw const FormatException('Config file is missing the [CLI] section.');
  }

  return base.copyWith(
    mediaDir: _nonEmpty(options['media_dir']),
    videoDir: _nonEmpty(options['video_dir']),
    imagesDir: _nonEmpty(options['images_dir']),
  );
}

/// Parses `manim cfg show` stdout to extract `[CLI]` configuration values.
Map<String, String> parseManimCfgShowOutput(String stdout) {
  final sections = stdout.split(RegExp(r'\r?\n\r?\n\r?\n'));
  String? cliBlock;
  for (final section in sections) {
    if (section.contains('CLI')) {
      cliBlock = section.replaceAll(RegExp(r'\r?\n'), ' ');
      break;
    }
  }
  cliBlock ??= stdout.replaceAll(RegExp(r'\r?\n'), ' ');

  final matches = RegExp(r'(\w+)\s?:\s?([^ ]+)').allMatches(cliBlock);
  final result = <String, String>{};
  for (final match in matches) {
    final key = match.group(1)?.trim();
    final value = match.group(2)?.trim();
    if (key != null && value != null && value.isNotEmpty) {
      result[key] = value;
    }
  }
  return result;
}

String? _nonEmpty(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

import 'package:path/path.dart' as p;

/// A snippet of the Mobject Gallery and the picture that shows it.
class GalleryEntry {
  const GalleryEntry({
    required this.imagePath,
    required this.code,
  });

  final String imagePath;
  final String code;
}

/// Reads the sections of a decoded `gallery_parameters.json`.
///
/// The gallery nests its sections under `plywood_content`; older versions,
/// such as the bundled one, have them at the top. Entries whose picture is
/// outside the gallery folder are left out.
Map<String, List<GalleryEntry>> parseGalleryCatalog(Object? json) {
  if (json is! Map) return const {};
  final content = json['plywood_content'];
  final sections = content is Map ? content : json;

  final catalog = <String, List<GalleryEntry>>{};
  for (final MapEntry(:key, :value) in sections.entries) {
    if (value is! List) continue;
    final entries = <GalleryEntry>[];
    for (final item in value) {
      if (item is! Map) continue;
      final imagePath = item['image_path'];
      final code = item['code'];
      if (imagePath is! String || code is! String) continue;
      if (!_isInsideGallery(imagePath)) continue;
      entries.add(GalleryEntry(imagePath: imagePath, code: _dedent(code)));
    }
    if (entries.isNotEmpty) catalog['$key'] = entries;
  }
  return catalog;
}

bool _isInsideGallery(String imagePath) {
  if (imagePath.isEmpty || imagePath.contains(r'\')) return false;
  if (p.posix.isAbsolute(imagePath) || imagePath.contains(':')) return false;
  return !p.posix.split(imagePath).contains('..');
}

/// Removes the indentation all lines of [code] share.
String _dedent(String code) {
  final lines = code.trimRight().split('\n');
  int? shared;
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final indent = line.length - line.trimLeft().length;
    if (shared == null || indent < shared) shared = indent;
  }
  final width = shared ?? 0;
  if (width == 0) return lines.join('\n');
  return [
    for (final line in lines)
      if (line.trim().isEmpty) '' else line.substring(width),
  ].join('\n');
}

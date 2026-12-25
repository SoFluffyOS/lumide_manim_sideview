/// Comments and string literals of Python source, triple-quoted ones first.
final _reCommentOrString = RegExp(
  r'"""[\s\S]*?(?:"""|$)'
  r"|'''[\s\S]*?(?:'''|$)"
  r'|"(?:\\[\s\S]|[^"\\\n])*"?'
  r"|'(?:\\[\s\S]|[^'\\\n])*'?"
  r'|#[^\n]*',
);

/// A class header up to its opening parenthesis, type parameters included.
final _reClassHeader = RegExp(
  r'^[ \t]*class\s+(\w+)\s*(?:\[[^\]]*\]\s*)?\(',
  multiLine: true,
);

/// The scene classes of Python [source] in order of appearance.
///
/// A class is a scene when a base is named like Manim's scenes (`Scene`,
/// `ThreeDScene`, manim-slides' `Slide`) or is another scene of the file.
List<String> parseSceneClasses(String source) {
  final code = _withoutCommentsAndStrings(source);
  final basesByClass = <String, List<String>>{
    for (final match in _reClassHeader.allMatches(code))
      if (match.group(1) case final name?) name: _basesAt(code, match.end),
  };

  bool isScene(String name, Set<String> visited) {
    final bases = basesByClass[name];
    if (bases == null) return _isSceneName(name);
    if (!visited.add(name)) return false;
    return bases.any((base) => switch (base == name) {
          true => _isSceneName(base),
          false => isScene(base, visited),
        });
  }

  return [
    for (final name in basesByClass.keys)
      if (isScene(name, {})) name,
  ];
}

final _reManimImport =
    RegExp(r'^[ \t]*(?:from|import)[ \t]+manim', multiLine: true);

/// Whether [source] works with Manim: it imports Manim or one of its
/// plugins, such as `manim_slides`, or has scenes.
bool isManimSource(String source) =>
    _reManimImport.hasMatch(_withoutCommentsAndStrings(source)) ||
    parseSceneClasses(source).isNotEmpty;

String _withoutCommentsAndStrings(String source) =>
    source.replaceAll('\r\n', '\n').replaceAll(_reCommentOrString, '""');

bool _isSceneName(String name) {
  // Qt's QGraphicsScene is the one well-known class that only looks like one.
  if (name == 'QGraphicsScene') return false;
  return name.endsWith('Scene') || name.endsWith('Slide');
}

/// The base class names in the list that starts at [start], without module
/// prefixes, type arguments and keywords such as `metaclass=`.
List<String> _basesAt(String code, int start) {
  final bases = <String>[];
  final current = StringBuffer();
  var depth = 0;

  void endBase() {
    final text = current.toString().trim();
    current.clear();
    if (text.isEmpty || text.contains('=')) return;
    bases.add(text.split('.').last.trim());
  }

  for (var i = start; i < code.length; i++) {
    final char = code[i];
    switch (char) {
      case ')' when depth == 0:
        endBase();
        return bases;
      case ',' when depth == 0:
        endBase();
      case '(' || '[' || '{':
        depth++;
      case ')' || ']' || '}':
        depth--;
      default:
        if (depth == 0) current.write(char);
    }
  }
  return const [];
}

/// Adjusts indentation of a Mobject Gallery snippet to match the cursor line.
String adaptiveIndent(
  String code, {
  required String linePrefixBeforeCursor,
  bool insertSpaces = true,
  int tabSize = 4,
}) {
  final tab = insertSpaces ? ' ' * tabSize : '\t';
  if (linePrefixBeforeCursor.trim().isEmpty) {
    final replaceable = '\n$tab';
    return code
        .replaceAll('\n    ', replaceable)
        .replaceAll(RegExp(r'^\t', multiLine: true), replaceable)
        .replaceAll('\n', '\n$linePrefixBeforeCursor');
  }
  return code;
}

/// Splits [input] into arguments at spaces outside quotes.
///
/// Backslashes are kept, since Windows paths are full of them.
List<String> splitCommandLine(String input) {
  final arguments = <String>[];
  final current = StringBuffer();
  String? quote;
  var started = false;

  for (var i = 0; i < input.length; i++) {
    final char = input[i];
    if (quote != null) {
      if (char == quote) {
        quote = null;
      } else {
        current.write(char);
      }
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
      started = true;
      continue;
    }
    if (char.trim().isEmpty) {
      if (started) arguments.add(current.toString());
      current.clear();
      started = false;
      continue;
    }
    current.write(char);
    started = true;
  }
  if (started) arguments.add(current.toString());
  return arguments;
}

/// The Manim options in [arguments] for rendering only the last frame.
///
/// Manim lets `--format` win over `-s`, so it is left out.
List<String> lastFrameArguments(List<String> arguments) {
  final result = <String>[];
  for (var i = 0; i < arguments.length; i++) {
    final argument = arguments[i];
    if (argument == '--format') {
      i++;
      continue;
    }
    if (argument.startsWith('--format=')) continue;
    result.add(argument);
  }
  return [...result, '-s'];
}

final _rePlaceholder = RegExp('(["\']?)\\{(\\w+)\\}\\1');

/// Fills the `{name}` placeholders of a shell command with quoted values,
/// so spaces and special characters in a path stay part of the path.
/// Quotes already around a placeholder are replaced.
String fillShellCommand(
  String template,
  Map<String, String> values, {
  required bool isWindows,
}) {
  return template.replaceAllMapped(_rePlaceholder, (match) {
    final value = values[match.group(2)];
    if (value == null) return match.group(0) ?? '';
    return shellQuote(value, isWindows: isWindows);
  });
}

String shellQuote(String value, {required bool isWindows}) {
  if (isWindows) return '"$value"';
  return "'${value.replaceAll("'", r"'\''")}'";
}

/// Keeps the end of a process's output, at most about [limit] characters.
class LogTail {
  LogTail({this.limit = 1 << 18});

  final int limit;
  StringBuffer _text = StringBuffer();

  void add(String data) {
    _text.write(data);
    if (_text.length <= limit * 2) return;
    final text = _text.toString();
    _text = StringBuffer(text.substring(text.length - limit));
  }

  @override
  String toString() => _text.toString();
}

/// Finds [text] in output that arrives in chunks, also when it is split
/// over two of them.
class ChunkMatcher {
  ChunkMatcher(this.text);

  final String text;
  String _carry = '';

  bool matches(String chunk) {
    final data = '$_carry$chunk';
    if (data.contains(text)) return true;
    final keep = text.length - 1;
    _carry = data.length <= keep ? data : data.substring(data.length - keep);
    return false;
  }
}

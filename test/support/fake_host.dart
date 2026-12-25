import 'dart:async';

import 'package:lumide_api/lumide_api.dart';

/// A Lumide host answering the calls the plugin's services make.
class FakeHost implements LumideContext {
  FakeHost({required this.storageDir});

  final String storageDir;
  final config = <String, Object?>{};

  /// Reports a saved file by its URI.
  void Function(String uri) save = (_) {};

  /// Settings that only apply to files below a folder URI.
  final folderConfig = <String, Map<String, Object?>>{};

  /// The workspace folders, as native paths.
  var folders = <String>[];

  @override
  late final FakeShell shell = FakeShell();
  @override
  late final FakeWindow window = FakeWindow();
  @override
  late final FakeHttp http = FakeHttp();
  @override
  late final LumideWorkspace workspace = _FakeWorkspace(this);
  @override
  late final FakeStatusBar statusBar = FakeStatusBar();
  @override
  late final FakeEditor editor = FakeEditor();
  @override
  late final FakeSdks sdks = FakeSdks();
  @override
  late final FakeToolbar toolbar = FakeToolbar();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeShell implements LumideShell {
  int _nextPid = 100;
  final spawned = <List<String>>[];
  final killed = <int>[];

  /// Called with the new pid before [spawn] returns it.
  void Function(int pid)? onSpawn;

  /// Called for a killed process; by default it exits right away.
  late void Function(int pid) onKill = (pid) => emitExit(pid, 130);

  final _stdout = <void Function(int, String)>[];
  final _stderr = <void Function(int, String)>[];
  final _exit = <void Function(int, int)>[];

  void emitStdout(int pid, String data) {
    for (final listener in List.of(_stdout)) {
      listener(pid, data);
    }
  }

  void emitExit(int pid, int code) {
    for (final listener in List.of(_exit)) {
      listener(pid, code);
    }
  }

  @override
  Future<int> spawn(
    String command,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    spawned.add([command, ...arguments]);
    final pid = _nextPid++;
    onSpawn?.call(pid);
    await spawnGate?.future;
    return pid;
  }

  /// Holds back the pid of new processes.
  Completer<void>? spawnGate;

  @override
  Future<ProcessResult> run(
    String command,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    String? stdin,
  }) async =>
      const ProcessResult(exitCode: 1, stdout: '', stderr: '');

  @override
  Future<bool> kill(int pid, {LumideProcessSignal? signal}) async {
    killed.add(pid);
    onKill(pid);
    return true;
  }

  @override
  LumideDisposable onStdout(void Function(int pid, String data) callback) =>
      _listen(_stdout, callback);

  @override
  LumideDisposable onStderr(void Function(int pid, String data) callback) =>
      _listen(_stderr, callback);

  @override
  LumideDisposable onExit(void Function(int pid, int exitCode) callback) =>
      _listen(_exit, callback);

  LumideDisposable _listen<T>(List<T> listeners, T callback) {
    listeners.add(callback);
    return LumideDisposable(() => listeners.remove(callback));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeWindow implements LumideWindow {
  final messages = <String>[];
  final channels = <FakeOutput>[];
  final panels = <FakePanel>[];
  final terminals = <FakeTerminal>[];

  @override
  Future<String?> showInputBox({
    String? title,
    String? prompt,
    String? value,
    String? placeHolder,
    bool password = false,
  }) async =>
      input;
  String? input;

  @override
  Future<void> showMessage(
    String message, {
    MessageType type = MessageType.info,
    String? title,
  }) async =>
      messages.add(message);

  @override
  Future<LumideOutputChannel> createOutputChannel(
    String name, {
    int? maxEntries,
  }) async {
    final channel = FakeOutput(name);
    channels.add(channel);
    return channel;
  }

  /// The labels of each menu shown, separators as `-`.
  final menus = <List<String>>[];

  /// The payload to pick; the first item without it.
  Object? pick;

  @override
  Future<QuickPickItem?> showQuickPick(
    List<QuickPickItem> items, {
    String? placeholder,
    bool matchOnDescription = true,
    bool matchOnDetail = true,
    Map<String, int>? position,
  }) async {
    menus.add([for (final item in items) item.isSeparator ? '-' : item.label]);
    return switch (pick) {
      null => items.first,
      final payload => items.firstWhere((item) => item.payload == payload),
    };
  }

  @override
  Future<LumideTerminal> createTerminal({
    String? name,
    String? shellPath,
    List<String>? shellArgs,
  }) async {
    final terminal = FakeTerminal();
    terminals.add(terminal);
    return terminal;
  }

  @override
  Future<T> withProgress<T>({
    required String title,
    String? message,
    bool cancellable = false,
    required Future<T> Function(LumideProgress progress) task,
  }) =>
      task(_FakeProgress());

  @override
  Future<LumideWebviewPanel> createWebviewPanel(
    String viewType,
    String title, {
    Map<String, dynamic>? options,
  }) async {
    final panel = FakePanel('${options?['html']}');
    panels.add(panel);
    return panel;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePanel implements LumideWebviewPanel {
  FakePanel(this.html);

  final String html;
  final posted = <Object>[];

  @override
  Future<void> postMessage(Object message) async => posted.add(message);

  @override
  LumideDisposable onDidReceiveMessage(
    void Function(Object message) callback,
  ) =>
      LumideDisposable(() {});

  @override
  Future<void> dispose() async {}
}

class FakeOutput implements LumideOutputChannel {
  FakeOutput(this.name);

  final String name;
  final text = StringBuffer();
  int appends = 0;

  /// When set, appends fail like a channel Lumide closed.
  bool closed = false;

  @override
  Future<void> append(String value) async {
    appends++;
    if (closed) throw StateError('closed');
    text.write(value);
  }

  @override
  Future<void> appendLine(String value) => append('$value\n');

  @override
  Future<void> show({bool preserveFocus = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeHttp implements LumideHttp {
  /// Response bodies by URL; other URLs answer 404.
  final bodies = <String, String>{};

  @override
  Future<HttpResponse> get(String url, {Map<String, String>? headers}) async {
    if (bodies[url] case final body?) {
      return HttpResponse(statusCode: 200, body: body);
    }
    return const HttpResponse(statusCode: 404, body: '');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProgress implements LumideProgress {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWorkspace implements LumideWorkspace {
  _FakeWorkspace(this._host);

  final FakeHost _host;

  @override
  Future<String> getPluginStorageDir() async => _host.storageDir;

  @override
  Future<String?> getRootUri() async =>
      _host.folders.isEmpty ? null : Uri.file(_host.folders.first).toString();

  @override
  Future<LumideWorkspaceFolder?> getWorkspaceFolder(String uri) async {
    for (final folder in _host.folders) {
      final folderUri = Uri.file(folder).toString();
      if (!uri.startsWith('$folderUri/')) continue;
      return LumideWorkspaceFolder.fromJson({'uri': folderUri, 'name': folder});
    }
    return null;
  }

  @override
  LumideDisposable onDidSaveTextDocument(void Function(String uri) callback) {
    _host.save = callback;
    return LumideDisposable(() {});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #getConfiguration) {
      final key = invocation.positionalArguments.first;
      final scope = '${invocation.namedArguments[#scope]}';
      for (final MapEntry(key: folder, :value) in _host.folderConfig.entries) {
        if (scope.startsWith(folder) && value.containsKey(key)) {
          return Future<Object?>.value(value[key]);
        }
      }
      return Future<Object?>.value(_host.config[key]);
    }
    return super.noSuchMethod(invocation);
  }
}

class FakeStatusBar implements LumideStatusBar {
  String? text;
  String? command;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    text = invocation.namedArguments[#text] as String? ?? text;
    command = invocation.namedArguments[#command] as String? ?? command;
    return Future<void>.value();
  }
}

class FakeTerminal implements LumideTerminal {
  final sent = <String>[];
  bool disposed = false;

  @override
  Future<void> sendText(String text, {bool addNewLine = true}) async =>
      sent.add(text);

  @override
  Future<void> dispose() async => disposed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSdks implements LumideSdks {
  /// The Python selected in Lumide, as the path of its executable.
  String? python;

  @override
  Future<LumideSdkResolution?> resolve(LumideSdkResolveRequest request) async {
    final executable = python;
    if (executable == null) return null;
    return LumideSdkResolution.fromJson({'executable': executable});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeEditor implements LumideEditor {
  String? activeUri;
  final calls = <String>[];
  void Function(String? uri)? _onActive;
  void Function(List<Map<String, dynamic>>)? _onSelections;

  void activate(String? uri) {
    activeUri = uri;
    _onActive?.call(uri);
  }

  void select(int line, int column) {
    final position = {'line': line, 'column': column};
    _onSelections?.call([
      {'anchor': position, 'focus': position},
    ]);
  }

  @override
  Future<String?> getActiveDocumentUri() async => activeUri;

  @override
  Future<void> openDocument(String uri) async {
    calls.add('open $uri');
    activate(uri);
    select(0, 0);
  }

  @override
  Future<void> setSelections(List<Map<String, dynamic>> selections) async {
    final focus = selections.first['focus'] as Map;
    calls.add('select ${focus['line']}:${focus['column']}');
  }

  @override
  Future<List<Map<String, dynamic>>> getSelections() async => [];

  @override
  Future<String?> getDocumentText(String uri) async => null;

  @override
  Future<void> insertText(String text) async => calls.add('insert $text');

  @override
  LumideDisposable onDidChangeSelections(
    void Function(List<Map<String, dynamic>> selections) callback,
  ) {
    _onSelections = callback;
    return LumideDisposable(() => _onSelections = null);
  }

  @override
  LumideDisposable onDidChangeActiveDocument(
    void Function(String? uri) callback,
  ) {
    _onActive = callback;
    return LumideDisposable(() => _onActive = null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeToolbar implements LumideToolbar {
  final items = <String>{};
  @override
  LumideDisposable onTap(
    void Function(String id, Map<String, int> position) callback,
  ) =>
      LumideDisposable(() {});

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #registerItem) {
      items.add(invocation.namedArguments[#id] as String);
    }
    if (invocation.memberName == #unregisterItem) {
      items.remove(invocation.positionalArguments.first);
    }
    return Future<void>.value();
  }
}

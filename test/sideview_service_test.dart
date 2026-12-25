import 'dart:async';
import 'dart:io';

import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  late Directory dir;
  late FakeHost host;
  late MediaServer mediaServer;
  late SideviewService service;
  late String scene;
  late String video;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('manim_sideview_test_');
    final manim = File(p.join(dir.path, 'bin', 'manim'))
      ..createSync(recursive: true);
    scene = p.join(dir.path, 'scenes.py');
    File(scene).writeAsStringSync('class Demo(Scene):\n    pass\n');
    video = p.join(dir.path, 'Demo.mp4');
    File(video).writeAsBytesSync([1, 2, 3]);

    host = FakeHost(storageDir: p.join(dir.path, 'storage'))
      ..config[confDefaultManimPath] = manim.path;
    mediaServer = MediaServer();
    service = SideviewService(
      context: host,
      mediaServer: mediaServer,
      log: (_) {},
    );
    await service.initialize();
  });

  tearDown(() async {
    await mediaServer.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> waitFor(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(condition(), isTrue);
  }

  void finish(int pid) {
    host.shell
      ..emitStdout(pid, "File ready at '$video'\n")
      ..emitExit(pid, 0);
  }

  String output() =>
      host.window.channels.firstWhere((c) => c.name == 'manim').text.toString();

  test('shows the preview when the render ends', () async {
    host.shell.onSpawn = (pid) => Future<void>.delayed(
          const Duration(milliseconds: 10),
          () => finish(pid),
        );
    await service.cmdRun(srcPath: scene);

    expect(host.window.panels, hasLength(1));
    expect(output(), contains('File ready at'));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('handles a process that ends before its pid is known', () async {
    host.shell.onSpawn = finish;
    await service.cmdRun(srcPath: scene);

    expect(host.window.panels, hasLength(1));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('a new render ends the running one and shows its own result', () async {
    final first = service.cmdRun(srcPath: scene);
    await waitFor(() => host.shell.spawned.length == 1);

    final second = service.cmdRun(srcPath: scene);
    await waitFor(() => host.shell.spawned.length == 2);
    expect(host.shell.killed, [100]);
    await first;
    expect(host.window.panels, isEmpty);

    finish(101);
    await second;
    expect(host.window.panels, hasLength(1));
    expect(host.window.messages, isEmpty);
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('stop ends the render without an error message', () async {
    final run = service.cmdRun(srcPath: scene);
    await waitFor(() => host.shell.spawned.isNotEmpty);
    await Future<void>.delayed(Duration.zero);

    await service.cmdStop();
    await run;

    expect(host.shell.killed, [100]);
    expect(host.window.panels, isEmpty);
    expect(host.window.messages, isEmpty);
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('stops when Manim asks for a scene that does not exist', () async {
    host.shell.onSpawn = (pid) =>
        host.shell.emitStdout(pid, '1: Other\n$manimInteractiveChoicePrompt\n');
    await service.cmdRun(srcPath: scene);

    expect(host.shell.killed, [100]);
    expect(host.window.messages.single, contains('does not exist'));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('outputToTerminal off keeps Manim output out of the channel', () async {
    host.config[confOutputToTerminal] = false;
    host.shell.onSpawn = finish;
    await service.cmdRun(srcPath: scene);

    expect(output(), isNot(contains('File ready at')));
    expect(output(), contains('code=0'));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('a second render waits for one that is still starting', () async {
    final gate = host.shell.spawnGate = Completer<void>();
    final first = service.cmdRun(srcPath: scene);
    await waitFor(() => host.shell.spawned.length == 1);
    final second = service.cmdRun(srcPath: scene);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(host.shell.spawned, hasLength(1));

    host.shell.spawnGate = null;
    gate.complete();
    await waitFor(() => host.shell.spawned.length == 2);
    expect(host.shell.killed, [100]);
    finish(101);
    await Future.wait([first, second]);
    expect(host.window.panels, hasLength(1));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('an old video is not shown when Manim wrote nothing', () async {
    File(p.join(dir.path, 'media', 'videos', 'scenes', '480p15', 'Demo.mp4'))
      ..createSync(recursive: true)
      ..setLastModifiedSync(DateTime(2020));
    host.shell.onSpawn = (pid) => host.shell.emitExit(pid, 0);
    await service.cmdRun(srcPath: scene);

    expect(host.window.panels, isEmpty);
    expect(host.window.messages.single, contains('without a video'));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('passes quoted arguments, also with a manim.cfg', () async {
    File(p.join(dir.path, 'manim.cfg')).writeAsStringSync('[CLI]\n');
    host.config[confCommandLineArgs] = '-ql --media_dir "my renders"';
    host.shell.onSpawn = finish;
    await service.cmdRun(srcPath: scene);

    expect(
      host.shell.spawned.single.skip(2),
      ['-ql', '--media_dir', 'my renders', 'Demo'],
    );
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('the post-render command gets a new terminal each time', () async {
    host.config[confTerminalCommand] = 'open {outputPath}';
    host.shell.onSpawn = finish;
    await service.cmdRun(srcPath: scene);
    await service.cmdRun(srcPath: scene);

    final [first, second] = host.window.terminals;
    expect(first.disposed, isTrue);
    expect(second.sent, ["cd '${dir.path}'", "open '$video'"]);
  }, timeout: const Timeout(Duration(seconds: 5)), testOn: 'posix');

  group('Manim lookup', () {
    late ManimLocator locator;

    String create(String path) {
      final file = File(p.join(dir.path, path))..createSync(recursive: true);
      return file.path;
    }

    setUp(() {
      host.config.clear();
      host.folders = [p.join(dir.path, 'one'), p.join(dir.path, 'two')];
      locator = ManimLocator(host);
    });

    test('uses the environment of the folder holding the file', () async {
      create('one/.venv/bin/manim');
      final manim = create('two/.venv/bin/manim');
      final source = create('two/src/scenes/a.py');
      expect((await locator.locate(srcPath: source)).executable, manim);
    });

    test('uses the Python selected in Lumide', () async {
      final manim = create('envs/x/bin/manim');
      host.sdks.python = p.join(dir.path, 'envs/x/bin/python');
      final source = create('two/a.py');
      expect((await locator.locate(srcPath: source)).executable, manim);
    });

    test('reads the setting of the folder', () async {
      final manim = create('custom/manim');
      host.folderConfig[Uri.file(host.folders.last).toString()] = {
        confDefaultManimPath: manim,
      };
      final source = create('two/a.py');
      expect((await locator.locate(srcPath: source)).executable, manim);
    });

    test('says what to do when there is none', () async {
      host.config[confDefaultManimPath] = p.join(dir.path, 'missing');
      expect(locator.locate(), throwsA(isA<ManimNotFoundException>()));
    });
  }, testOn: 'posix');

  group('gallery insertion', () {
    const readme = 'file:///w/README.md';
    const python = 'file:///w/a.py';

    test('refuses when no Python file was used', () async {
      host.editor.activate(readme);
      await service.galleryService.insertCode('Square()');
      expect(host.editor.calls, isEmpty);
      expect(host.window.messages.single, contains('Python file'));
    });

    test('returns to the cursor in the Python file', () async {
      host.editor
        ..activate(python)
        ..select(7, 8)
        ..activate(readme)
        ..select(1, 1);
      await service.galleryService.insertCode('Square()');
      expect(
        host.editor.calls,
        ['open $python', 'select 7:8', 'insert Square()'],
      );
    });
  });

  group('last frame', () {
    setUp(() => host.shell.onSpawn = finish);

    test('renders with -s, whatever format is set', () async {
      host.config[confCommandLineArgs] = '-ql --format gif --format=mov';
      await service.cmdRun(srcPath: scene, lastFrameOnly: true);
      expect(host.shell.spawned.single.skip(2), ['-ql', '-s', 'Demo']);
    });

    test('saving repeats it until the video is rendered', () async {
      host.config[confRunOnSave] = true;
      await service.cmdRun(srcPath: scene, lastFrameOnly: true);
      host.save(fileUriOf(scene));
      await waitFor(() => host.shell.spawned.length == 2);
      expect(host.shell.spawned.last, contains('-s'));
      await waitFor(() => host.window.panels.first.posted.length == 1);

      await service.cmdRun(srcPath: scene, lastFrameOnly: false);
      expect(host.shell.spawned.last, isNot(contains('-s')));
    });
  });

  group('menu', () {
    setUp(() => host.editor.activeUri = fileUriOf(scene));

    test('renders a new file right away, without asking for its only scene',
        () async {
      host.shell.onSpawn = finish;
      await service.showMenu();
      expect(host.window.menus, isEmpty);
      expect(host.shell.spawned.single, contains('Demo'));
      expect(host.statusBar.text, 'Demo');
      expect(host.statusBar.command, cmdShowMenu);
    });

    test('offers only what applies', () async {
      host.shell.onSpawn = finish;
      await service.cmdRun(srcPath: scene);
      host.window.pick = 'lastFrame';
      await service.showMenu();
      expect(host.shell.spawned.last, contains('-s'));

      host.shell.onSpawn = null;
      final run = service.cmdRun(srcPath: scene);
      await waitFor(() => host.shell.spawned.length == 3);
      expect(host.statusBar.text, 'Rendering Demo');
      host.window.pick = 'stop';
      await service.showMenu();
      await run;

      expect(host.window.menus, [
        [
          'Render Video',
          'Render Last Frame',
          'Switch Scene...',
          '-',
          'Mobject Gallery',
        ],
        ['Stop Rendering', 'Switch Scene...', '-', 'Mobject Gallery'],
      ]);
    });
  });

  group('toolbar button', () {
    String write(String name, String source) {
      final file = File(p.join(dir.path, name))..writeAsStringSync(source);
      return fileUriOf(file.path);
    }

    test('shows only for files that work with Manim', () async {
      host.editor.activate(write('server.py', '# manim\nimport flask\n'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(host.toolbar.items, isEmpty);

      host.editor.activate(write('intro.py', 'from manim import *\n'));
      await waitFor(() => host.toolbar.items.isNotEmpty);

      host.editor.activate(write('server.py', 'import flask\n'));
      await waitFor(() => host.toolbar.items.isEmpty);
    });

    test('appears when a saved file starts to use Manim', () async {
      final uri = write('new.py', '');
      host.editor.activate(uri);
      write('new.py', 'import manim as mn\n');
      host.save(uri);
      await waitFor(() => host.toolbar.items.isNotEmpty);
    });
  });
}

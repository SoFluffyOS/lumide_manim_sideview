import 'dart:io';

import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('parseSceneClasses', () {
    test('extracts Scene and subclass definitions in order', () {
      const source = '''
from manim import *

class SquareToCircle(Scene):
    def construct(self):
        pass

class CameraMove(MovingCameraScene):
    pass

class ThreeDExample(
    ThreeDScene
):
    pass

class Helper:
    pass
''';
      expect(
        parseSceneClasses(source),
        ['SquareToCircle', 'CameraMove', 'ThreeDExample'],
      );
    });

    test('deduplicates repeated scene names', () {
      const source = '''
class Demo(Scene):
    pass
class Demo(Scene):
    pass
''';
      expect(parseSceneClasses(source), ['Demo']);
    });
  });

  group('parseSceneClasses on real-world code', () {
    void check(String name, String source, List<String> scenes) =>
        test(name, () => expect(parseSceneClasses(source), scenes));

    check('follows bases within the file',
        'class Base(Scene):\n  pass\nclass Intro(Base):\n  pass', [
      'Base',
      'Intro',
    ]);
    check('metaclass and generics',
        'class A(Scene, metaclass=M):\n  pass\nclass B[T](Scene):\n  pass', [
      'A',
      'B',
    ]);
    check('comment inside the bases',
        'class A(\n  Scene,  # two-part (x)\n):\n  pass', ['A']);
    check('module prefix and slides',
        'class A(m.ThreeDScene):\n  pass\nclass B(Slide):\n  pass', [
      'A',
      'B',
    ]);
    check(
        'ignores comments, strings and Qt',
        '# class Old(Scene):\n"""\nclass Doc(Scene):\n"""\n'
            "x = 'it\\'s # not'\nclass Q(QGraphicsScene):\n  pass",
        []);
    check('survives a class that inherits from itself',
        'class A(B):\n  pass\nclass B(A):\n  pass', []);
  });

  group('command lines', () {
    test('splits at spaces outside quotes', () {
      expect(
        splitCommandLine(r'-ql  --media_dir "/tmp/my renders" C:\a "" '),
        ['-ql', '--media_dir', '/tmp/my renders', r'C:\a', ''],
      );
    });

    test('quotes placeholder values', () {
      expect(
        fillShellCommand(
          'open {outputPath} "{sceneName}" {unknown}',
          {'outputPath': r"/Bob's/$(x).mp4", 'sceneName': 'A'},
          isWindows: false,
        ),
        r"open '/Bob'\''s/$(x).mp4' 'A' {unknown}",
      );
    });
  });

  test('LogTail keeps the end of the output', () {
    final tail = LogTail(limit: 4)
      ..add('abcdef')
      ..add('ghi');
    expect('$tail', 'fghi');
  });

  test('ChunkMatcher finds text split over chunks', () {
    final matcher = ChunkMatcher('prompt');
    expect([
      for (final c in ['a pro', 'm', 'pt b']) matcher.matches(c)
    ], [
      false,
      false,
      true
    ]);
  });

  group('parseMediaOutputFromLog', () {
    test('takes last File ready at entry for videos', () {
      const log = '''
INFO     File ready at '/tmp/partial_0.mp4'
INFO     File ready at '/tmp/media/videos/scene/1080p60/MyScene.mp4'
''';
      final resolved = parseMediaOutputFromLog(log);
      expect(resolved, isNotNull);
      expect(resolved!.isImage, isFalse);
      expect(resolved.mediaPath, '/tmp/media/videos/scene/1080p60/MyScene.mp4');
    });

    test('prefers png image entry when present', () {
      const log = '''
INFO     File ready at '/tmp/media/images/scene/MyScene.png'
INFO     File ready at '/tmp/media/videos/scene/1080p60/MyScene.mp4'
''';
      final resolved = parseMediaOutputFromLog(log);
      expect(resolved, isNotNull);
      expect(resolved!.isImage, isTrue);
      expect(resolved.mediaPath, '/tmp/media/images/scene/MyScene.png');
    });

    test('reconstructs wrapped rich console paths using exists callback', () {
      const log = '''
INFO     File ready at '/Users/me/My
         Projects/media/videos/Demo.mp4'
''';
      const actualPath = '/Users/me/My Projects/media/videos/Demo.mp4';
      final resolved = parseMediaOutputFromLog(
        log,
        exists: (candidate) => candidate == actualPath,
      );
      expect(resolved, isNotNull);
      expect(resolved!.mediaPath, actualPath);
    });
  });

  group('parseMediaOutputFromLog edge cases', () {
    test('keeps an apostrophe in the path', () {
      final media = parseMediaOutputFromLog(
        "INFO  File ready at '/a/Bob's demo/S.png'   scene_file_writer.py:12\n",
      );
      expect(media?.mediaPath, "/a/Bob's demo/S.png");
      expect(media?.isImage, isTrue);
    });

    test('shows a GIF as an image', () {
      final media = parseMediaOutputFromLog(
        "File ready at '/a/partial.mp4'\nFile ready at '/a/S.gif'\n",
      );
      expect(media?.mediaPath, '/a/S.gif');
      expect(media?.isImage, isTrue);
    });
  });

  group('files on disk', () {
    late Directory root;
    final now = DateTime.now();
    final old = now.subtract(const Duration(minutes: 5));

    File write(String path, DateTime modified) => File(p.join(root.path, path))
      ..createSync(recursive: true)
      ..setLastModifiedSync(modified);

    setUp(() {
      root = Directory.systemTemp.createTempSync('manim_media_test_');
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('finds the file of this render at any quality', () async {
      write('480p15/Wave.mp4', old);
      write('200p10/partial_movie_files/Wave/1.mp4', now);
      write('200p10/Waves.mp4', now);
      final video = write('200p10/Wave.mp4', now);
      final media = await findRenderedMedia([root.path], 'Wave', since: now);
      expect(media?.mediaPath, video.path);
    });

    test('does not return the result of an earlier render', () async {
      write('480p15/Wave.mp4', old);
      expect(
        await findRenderedMedia([root.path], 'Wave', since: now),
        isNull,
      );
    });

    test('deletes only clips the killed render wrote', () async {
      final cut = write('480p15/partial_movie_files/Wave/2.mp4', now);
      final kept = [
        write('480p15/partial_movie_files/Wave/1.mp4', old),
        write('480p15/partial_movie_files/Other/1.mp4', now),
        write('480p15/Wave.mp4', now),
        write('Wave/2.mp4', now),
      ];
      await deleteClipsWrittenSince(now, [root.path], 'Wave');
      expect(cut.existsSync(), isFalse);
      expect(kept.every((file) => file.existsSync()), isTrue);
    });
  });

  group('ManimConfig & manim.cfg parsing', () {
    test('parses [CLI] options from manim.cfg', () {
      const ini = '''
[CLI]
quality = low_quality
frame_rate = 15
media_dir = ./out
''';
      final parsed = parseManimCfgIni(ini, const ManimConfig());
      expect(parsed.mediaDir, './out');
    });

    test('throws FormatException when [CLI] section is missing', () {
      expect(
        () => parseManimCfgIni(
            '[OTHER]\nquality = low_quality', const ManimConfig()),
        throwsFormatException,
      );
    });

    test('output folders end before the part that is not known', () {
      final running = RunningConfig(
        srcPath: '/proj/demo.py',
        sceneName: 'Wave',
        isUsingConfFile: false,
        manimConfig: const ManimConfig(
          mediaDir: '/out',
          imagesDir: 'img/{scene_name}/{other}/x',
        ),
      );
      expect(running.outputRoots, {'/out/videos/demo', '/proj/img/Wave'});
    });

    test('parses manim cfg show output', () {
      const output = '''
CLI
media_dir : media
quality : high_quality
frame_rate : 60
''';
      final parsed = parseManimCfgShowOutput(output);
      expect(parsed['media_dir'], 'media');
      expect(parsed['quality'], 'high_quality');
      expect(parsed['frame_rate'], '60');
    });
  });

  group('resolveManimNextToPython & buildSpawnEnv', () {
    test('resolves manim.exe under Scripts on Windows conda layout', () {
      final resolved = resolveManimNextToPython(
        r'C:\envs\manim',
        'manim',
        isWindows: true,
        fileExists: (path) => path == r'C:\envs\manim\Scripts\manim.exe',
      );
      expect(resolved.manim, r'C:\envs\manim\Scripts\manim.exe');
      expect(resolved.binDir, r'C:\envs\manim\Scripts');
    });

    test('prepends binDir to PATH in buildSpawnEnv', () {
      final env = buildSpawnEnv(
        '/venv/bin/manim',
        baseEnv: {'PATH': '/usr/bin'},
        isWindows: false,
      );
      expect(env['PYTHONIOENCODING'], 'utf-8');
      expect(env['PATH'], '/venv/bin:/usr/bin');
    });
  });

  group('adaptiveIndent', () {
    test('indents multiline snippet to match cursor prefix', () {
      final indented = adaptiveIndent(
        'Square(\n    color=BLUE\n)',
        linePrefixBeforeCursor: '        ',
        insertSpaces: true,
        tabSize: 4,
      );
      expect(indented, 'Square(\n            color=BLUE\n        )');
    });
  });

  group('JobManager', () {
    test('adds, retrieves, and removes jobs by source path', () {
      final manager = JobManager();
      final config = RunningConfig(
        srcPath: '/proj/scene.py',
        sceneName: 'Demo',
        isUsingConfFile: false,
        manimConfig: const ManimConfig(),
      );

      final job = manager.addJob(config);
      expect(job.status, JobStatus.newJob);
      expect(manager.hasJob('/proj/scene.py'), isTrue);
      expect(manager.getJob('/proj/scene.py')?.config.sceneName, 'Demo');

      manager.removeJob('/proj/scene.py');
      expect(manager.isEmpty, isTrue);
    });
  });
}

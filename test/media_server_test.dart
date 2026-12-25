import 'dart:io';
import 'dart:typed_data';

import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late MediaServer server;
  late Directory tempDir;

  setUp(() {
    server = MediaServer();
    tempDir = Directory.systemTemp.createTempSync('manim_media_server_test_');
  });

  tearDown(() async {
    await server.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('serves registered mp4 file with 200 and Range 206 support', () async {
    final videoFile = File(p.join(tempDir.path, 'demo.mp4'));
    final bytes = Uint8List.fromList(List.generate(100, (i) => i));
    videoFile.writeAsBytesSync(bytes);

    final url = await server.registerMedia(videoFile.path);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    // Full request
    final req = await client.getUrl(Uri.parse(url));
    final res = await req.close();
    expect(res.statusCode, HttpStatus.ok);
    expect(res.headers.value('content-type'), 'video/mp4');
    expect(res.headers.value('cache-control'), 'no-store');
    final fullBody = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(fullBody, bytes);

    // Range request
    final rangeReq = await client.getUrl(Uri.parse(url));
    rangeReq.headers.set('Range', 'bytes=10-19');
    final rangeRes = await rangeReq.close();
    expect(rangeRes.statusCode, HttpStatus.partialContent);
    expect(rangeRes.headers.value('content-range'), 'bytes 10-19/100');
    final rangeBody =
        await rangeRes.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(rangeBody, bytes.sublist(10, 20));
  });

  test('serves mobject gallery assets and blocks traversal', () async {
    final mobjDir = Directory(p.join(tempDir.path, 'mobjects'))..createSync();
    final img = File(p.join(mobjDir.path, 'square.png'))
      ..writeAsBytesSync([137, 80, 78, 71]);
    final outside = File(p.join(tempDir.path, 'secret.txt'))
      ..writeAsStringSync('secret');

    server.setMobjectRoots([mobjDir.path]);
    final baseUrl = await server.mobjectsBaseUrl();

    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final okReq = await client.getUrl(Uri.parse('$baseUrl/square.png'));
    final okRes = await okReq.close();
    expect(okRes.statusCode, HttpStatus.ok);
    expect(okRes.headers.value('content-type'), 'image/png');
    await okRes.drain<void>();

    // Path traversal attempt
    final badUri = Uri.parse(baseUrl).replace(
      pathSegments: ['mobjects', '..', p.basename(outside.path)],
    );
    final badReq = await client.getUrl(badUri);
    final badRes = await badReq.close();
    expect(badRes.statusCode, HttpStatus.notFound);
    await badRes.drain<void>();
    expect(img.existsSync(), isTrue);
  });

  test('serves other files while a client holds a video open', () async {
    final video = File(p.join(tempDir.path, 'large.mp4'))
      ..writeAsBytesSync(Uint8List(32 * 1024 * 1024));
    final image = File(p.join(tempDir.path, 'next.png'))
      ..writeAsBytesSync([1, 2, 3]);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    // The body is never read, like a paused video.
    final paused = await client
        .getUrl(Uri.parse(await server.registerMedia(video.path)))
        .then((request) => request.close());
    expect(paused.statusCode, HttpStatus.ok);

    final next = await client
        .getUrl(Uri.parse(await server.registerMedia(image.path)))
        .then((request) => request.close())
        .timeout(const Duration(seconds: 3));
    expect(await next.expand((chunk) => chunk).toList(), [1, 2, 3]);
  });
}

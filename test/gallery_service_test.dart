import 'dart:convert';
import 'dart:io';

import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  Map<String, Object> entry(String image, String code) =>
      {'image_path': image, 'code': code};

  group('parseGalleryCatalog', () {
    test('reads the bundled gallery', () {
      final catalog = parseGalleryCatalog(
        jsonDecode(File(assetMobjectsParams).readAsStringSync()),
      );
      expect(catalog.keys, contains('Basic Shapes'));
      for (final item in catalog.values.expand((entries) => entries)) {
        expect(
          File(p.join(assetMobjectsDir, item.imagePath)).existsSync(),
          isTrue,
          reason: item.imagePath,
        );
      }
    });

    test('reads nested sections and removes shared indentation', () {
      final catalog = parseGalleryCatalog({
        'plywood_metadata': {'version': '1'},
        'plywood_content': {
          'Shapes': [entry('a/b.png', '        x = 1\n          y\n  ')],
        },
      });
      expect(catalog.keys, ['Shapes']);
      expect(catalog['Shapes']!.single.code, 'x = 1\n  y');
    });

    test('leaves out pictures outside the gallery folder', () {
      final catalog = parseGalleryCatalog({
        'Shapes': [
          entry('../x.png', 'x'),
          entry('/etc/x.png', 'x'),
          entry(r'..\x.png', 'x'),
          entry('C:/x.png', 'x'),
        ],
      });
      expect(catalog, isEmpty);
    });
  });

  group('synchronize', () {
    late Directory dir;
    late HttpServer images;
    late FakeHost host;
    late GalleryService service;
    var imageStatus = 200;

    setUp(() async {
      imageStatus = 200;
      dir = Directory.systemTemp.createTempSync('manim_gallery_test_');
      images = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      images.listen((request) {
        request.response
          ..statusCode = imageStatus
          ..add([1, 2])
          ..close();
      });
      host = FakeHost(storageDir: dir.path);
      host.http.bodies.addAll({
        mobjectGalleryEntryUrl: 'user_content_version: 9.9\n'
            'gallery_parameters_path: gallery_assets/params.json\n',
        '${mobjectGalleryRootUrl}gallery_assets/params.json': jsonEncode({
          'plywood_content': {
            'Shapes': [entry('gallery_assets/a.png', 'a')],
          },
        }),
      });
      service = GalleryService(
        context: host,
        mediaServer: MediaServer(),
        logInfo: (_) {},
        logError: (_) {},
        imageBaseUrl: Uri.parse('http://127.0.0.1:${images.port}/'),
      );
    });

    tearDown(() async {
      await images.close(force: true);
      dir.deleteSync(recursive: true);
    });

    File stored(String path) => File(p.join(dir.path, 'mobjects', path));

    test('stores the pictures, the catalog and the version', () async {
      await service.synchronize();

      expect(stored('gallery_assets/a.png').readAsBytesSync(), [1, 2]);
      expect(stored('gallery_parameters.json').existsSync(), isTrue);
      expect(stored('mobject_version.txt').readAsStringSync(), '9.9');
      expect(host.window.messages.single, contains('updated successfully'));
    });

    test('keeps the current gallery when a picture fails', () async {
      imageStatus = 500;
      await service.synchronize();

      expect(stored('gallery_parameters.json').existsSync(), isFalse);
      expect(stored('mobject_version.txt').existsSync(), isFalse);
      expect(host.window.messages.single, contains('Could not update'));
    });
  });
}

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Local HTTP server for streaming rendered media (with Range support) and
/// serving Mobject Gallery assets to Lumide webview panels.
class MediaServer {
  HttpServer? _server;
  int _nextToken = 0;
  final Map<String, String> _registeredMedia = {};
  final List<String> _mobjectRoots = [];

  int? get port => _server?.port;

  /// Ensures the server is bound on `127.0.0.1` and returns its port.
  Future<int> ensureStarted() async {
    if (_server case final server?) {
      return server.port;
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    unawaited(_serve(server));
    return server.port;
  }

  /// Registers directories searched (in order) for `/mobjects/<relativePath>`.
  void setMobjectRoots(List<String> roots) {
    _mobjectRoots
      ..clear()
      ..addAll(roots.map(p.normalize));
  }

  /// Registers [filePath] and returns a cache-busted `http://127.0.0.1` URL.
  Future<String> registerMedia(String filePath) async {
    final port = await ensureStarted();
    final token = 'm${++_nextToken}';
    _registeredMedia[token] = p.normalize(filePath);
    // Keep only the latest 16 media entries to bound memory.
    if (_registeredMedia.length > 16) {
      final oldestKey = _registeredMedia.keys.first;
      _registeredMedia.remove(oldestKey);
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final ext = p.extension(filePath);
    return 'http://127.0.0.1:$port/media/$token$ext?t=$ts';
  }

  /// Returns the local HTTP base URL for Mobject Gallery assets.
  Future<String> mobjectsBaseUrl() async {
    final port = await ensureStarted();
    return 'http://127.0.0.1:$port/mobjects';
  }

  Future<void> dispose() async {
    await _server?.close(force: true);
    _server = null;
    _registeredMedia.clear();
  }

  Future<void> _serve(HttpServer server) async {
    await for (final request in server) {
      // Not awaited: a paused video can hold its request open for minutes.
      unawaited(_answer(request));
    }
  }

  Future<void> _answer(HttpRequest request) async {
    try {
      await _handleRequest(request);
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    response.headers.set('Access-Control-Allow-Origin', '*');

    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }

    final segments = request.uri.pathSegments;
    if (segments.length == 2 && segments[0] == 'media') {
      final rawToken = segments[1];
      final dotIndex = rawToken.indexOf('.');
      final token = dotIndex >= 0 ? rawToken.substring(0, dotIndex) : rawToken;
      final filePath = _registeredMedia[token];
      if (filePath == null) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      await _serveFile(request, File(filePath), noStore: true);
      return;
    }

    if (segments.length >= 2 && segments[0] == 'mobjects') {
      final relPath = p.joinAll(segments.skip(1));
      final file = _resolveMobjectFile(relPath);
      if (file == null) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      await _serveFile(request, file, noStore: false);
      return;
    }

    response.statusCode = HttpStatus.notFound;
    await response.close();
  }

  File? _resolveMobjectFile(String relPath) {
    for (final root in _mobjectRoots) {
      final candidate = p.normalize(p.join(root, relPath));
      if (!p.isWithin(root, candidate)) continue;
      final file = File(candidate);
      if (file.existsSync()) return file;
    }
    return null;
  }

  Future<void> _serveFile(
    HttpRequest request,
    File file, {
    required bool noStore,
  }) async {
    final response = request.response;
    if (!file.existsSync()) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }

    final length = file.lengthSync();
    final contentType = _contentTypeFor(file.path);
    response.headers.set('Content-Type', contentType);
    response.headers.set('Accept-Ranges', 'bytes');
    if (noStore) {
      response.headers.set('Cache-Control', 'no-store');
    }

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final spec = rangeHeader.substring('bytes='.length).split(',').first;
      final parts = spec.split('-');
      if (parts.length == 2) {
        final start = int.tryParse(parts[0]) ?? 0;
        final end = parts[1].isEmpty
            ? length - 1
            : (int.tryParse(parts[1]) ?? length - 1);
        if (start >= 0 && start <= end && end < length) {
          response.statusCode = HttpStatus.partialContent;
          response.headers.set('Content-Range', 'bytes $start-$end/$length');
          response.contentLength = end - start + 1;
          if (request.method == 'HEAD') {
            await response.close();
            return;
          }
          await response.addStream(file.openRead(start, end + 1));
          await response.close();
          return;
        }
      }
    }

    response.statusCode = HttpStatus.ok;
    response.contentLength = length;
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    await response.addStream(file.openRead());
    await response.close();
  }

  static String _contentTypeFor(String filePath) {
    return switch (p.extension(filePath).toLowerCase()) {
      '.mp4' => 'video/mp4',
      '.webm' => 'video/webm',
      '.mov' => 'video/quicktime',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.gif' => 'image/gif',
      '.svg' => 'image/svg+xml',
      '.webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }
}

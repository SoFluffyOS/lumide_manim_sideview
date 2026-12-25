import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/constants.dart';
import 'package:lumide_manim_sideview/src/models/models.dart';
import 'package:lumide_manim_sideview/src/services/gallery_html.dart';
import 'package:lumide_manim_sideview/src/services/media_server.dart';
import 'package:lumide_manim_sideview/src/services/plugin_paths.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Manages the Mobject Gallery webview panel, snippet insertion, and asset sync.
class GalleryService {
  GalleryService({
    required this.context,
    required this.mediaServer,
    required this.logInfo,
    required this.logError,
    Uri? imageBaseUrl,
  }) : imageBaseUrl = imageBaseUrl ?? Uri.parse(mobjectGalleryRootUrl);

  final LumideContext context;
  final MediaServer mediaServer;

  /// Where the gallery's pictures are downloaded from.
  final Uri imageBaseUrl;
  final void Function(String message) logInfo;
  final void Function(String message) logError;

  LumideWebviewPanel? _panel;

  /// The Python file used last, and the cursor in it.
  String? _pythonUri;
  List<Map<String, dynamic>> _pythonSelections = const [];
  bool _isPythonActive = false;
  LumideDisposable? _selectionListener;

  void activeDocumentChanged(String? uri) {
    _isPythonActive = uri != null && uri.endsWith('.py');
    if (!_isPythonActive || uri == _pythonUri) return;
    _pythonUri = uri;
    _pythonSelections = const [];
  }

  /// Remembers the cursor of the Python file, to insert there after another
  /// file was opened.
  void trackSelections() {
    _selectionListener ??= context.editor.onDidChangeSelections((selections) {
      if (_isPythonActive) _pythonSelections = selections;
    });
  }

  /// Opens the Mobject Gallery panel in the right pane.
  Future<void> show() async {
    final storageDir = await _storageMobjectsDir();
    final bundledDir = pluginFile(assetMobjectsDir);
    mediaServer.setMobjectRoots([storageDir, bundledDir]);
    final baseUrl = await mediaServer.mobjectsBaseUrl();

    final paramsFile = _pickExistingFile(
      p.join(storageDir, 'gallery_parameters.json'),
      pluginFile(assetMobjectsParams),
    );
    final versionFile = _pickExistingFile(
      p.join(storageDir, 'mobject_version.txt'),
      pluginFile(assetMobjectsVersion),
    );

    if (!paramsFile.existsSync()) {
      await context.window.showMessage(
        'Mobject gallery assets were not found.',
        type: MessageType.error,
        title: pluginName,
      );
      return;
    }

    final sections = parseGalleryCatalog(
      jsonDecode(await paramsFile.readAsString()),
    );

    final version =
        versionFile.existsSync() ? await versionFile.readAsString() : '1.0.0';

    final html = buildGalleryHtml(
      sections: sections,
      mobjectsBaseUrl: baseUrl,
      version: version,
    );

    await _panel?.dispose();
    final panel = await context.window.createWebviewPanel(
      galleryViewType,
      'Mobject Gallery',
      options: {
        'html': html,
        'placement': 'right',
      },
    );
    _panel = panel;

    panel.onDidReceiveMessage((raw) {
      unawaited(_handleMessage(panel, raw));
    });
  }

  /// Synchronizes Mobject Gallery assets from GitHub into plugin storage.
  Future<void> synchronize({bool forceDownload = false}) async {
    final storageDir = await _storageMobjectsDir();
    final localVersionFile = _pickExistingFile(
      p.join(storageDir, 'mobject_version.txt'),
      pluginFile(assetMobjectsVersion),
    );
    final localVersion = localVersionFile.existsSync()
        ? (await localVersionFile.readAsString()).trim()
        : '';

    final entryResponse = await context.http.get(mobjectGalleryEntryUrl);
    if (entryResponse.statusCode != 200) {
      await context.window.showMessage(
        'Failed to check Mobject Gallery updates (HTTP ${entryResponse.statusCode}).',
        type: MessageType.error,
        title: pluginName,
      );
      return;
    }

    final yamlDoc = loadYaml(entryResponse.body);
    final newVersion =
        yamlDoc is YamlMap ? yamlDoc['user_content_version']?.toString() : null;
    final galleryParamsPath = yamlDoc is YamlMap
        ? yamlDoc['gallery_parameters_path']?.toString()
        : null;

    if (!forceDownload) {
      if (newVersion == null || newVersion.isEmpty) {
        await context.window.showMessage(
          'Version descriptor in remote location is missing. Please try again later.',
          type: MessageType.error,
          title: pluginName,
        );
        return;
      }
      if (newVersion == localVersion) {
        await context.window.showMessage(
          "You're already up to date!",
          title: pluginName,
        );
        return;
      }
    }

    if (galleryParamsPath == null || galleryParamsPath.isEmpty) {
      await context.window.showMessage(
        'Remote gallery parameters path is missing.',
        type: MessageType.error,
        title: pluginName,
      );
      return;
    }

    try {
      await context.window.withProgress<void>(
        title: 'Syncing Mobject Gallery',
        message: 'Downloading gallery assets...',
        task: (_) => _download(
          galleryParamsPath,
          storageDir: storageDir,
          version: newVersion ?? localVersion,
        ),
      );
    } catch (error) {
      logError('Mobject Gallery sync failed: $error');
      await context.window.showMessage(
        'Could not update the Mobject Gallery. Please try again later.',
        type: MessageType.error,
        title: pluginName,
      );
      return;
    }

    await context.window.showMessage(
      'Mobject Gallery updated successfully.',
      title: pluginName,
    );
    if (_panel != null) {
      await show();
    }
  }

  /// Inserts [code] into the active Python editor at the cursor position.
  Future<void> insertCode(String code) async {
    var activeUri = await context.editor.getActiveDocumentUri();
    if (activeUri == null || !activeUri.endsWith('.py')) {
      activeUri = _pythonUri;
      if (activeUri == null) {
        await context.window.showMessage(
          'Place your cursor in a Python file before inserting a Mobject snippet.',
          type: MessageType.warning,
          title: pluginName,
        );
        return;
      }
      // Opening a file moves its cursor to the top.
      final selections = _pythonSelections;
      await context.editor.openDocument(activeUri);
      if (selections.isNotEmpty) {
        await context.editor.setSelections(selections);
      }
    }

    var prefix = '';
    try {
      final selections = await context.editor.getSelections();
      final text = await context.editor.getDocumentText(activeUri);
      if (selections.isNotEmpty && text != null) {
        final focus = selections.first['focus'];
        if (focus is Map) {
          final line = focus['line'] as int? ?? 0;
          final col = focus['column'] as int? ?? 0;
          final lines = text.split('\n');
          if (line >= 0 && line < lines.length) {
            final lineStr = lines[line];
            final clampedCol = col.clamp(0, lineStr.length);
            prefix = lineStr.substring(0, clampedCol);
          }
        }
      }
    } catch (_) {
      // Fallback to unprefixed insertion if selection lookup fails.
    }

    final indented = adaptiveIndent(
      code,
      linePrefixBeforeCursor: prefix,
    );
    await context.editor.insertText(indented);
  }

  Future<void> dispose() async {
    _selectionListener?.dispose();
    _selectionListener = null;
    final panel = _panel;
    _panel = null;
    await panel?.dispose();
  }

  Future<void> _handleMessage(LumideWebviewPanel panel, dynamic raw) async {
    final Map<String, dynamic> msg;
    if (raw is Map) {
      msg = Map<String, dynamic>.from(raw);
    } else if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) return;
        msg = Map<String, dynamic>.from(decoded);
      } catch (_) {
        return;
      }
    } else {
      return;
    }

    if (msg['lumideEvent'] == 'webviewDisposed') {
      if (_panel == panel) {
        _panel = null;
      }
      return;
    }

    final command = msg['command']?.toString();
    if (command == 'update' || command == 'download-again') {
      await synchronize(forceDownload: command == 'download-again');
      return;
    }

    final code = msg['code']?.toString();
    if (code != null && code.isNotEmpty) {
      await insertCode(code);
    }
  }

  Future<String> _storageMobjectsDir() async {
    final base = await context.workspace.getPluginStorageDir();
    return p.join(base, 'mobjects');
  }

  File _pickExistingFile(String preferredPath, String fallbackPath) {
    final preferred = File(preferredPath);
    if (preferred.existsSync()) return preferred;
    return File(fallbackPath);
  }

  /// Downloads every picture first and the catalog last, so a failed sync
  /// leaves the current gallery working.
  Future<void> _download(
    String catalogPath, {
    required String storageDir,
    required String version,
  }) async {
    final response =
        await context.http.get('$mobjectGalleryRootUrl$catalogPath');
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode} for $catalogPath');
    }
    final sections = parseGalleryCatalog(jsonDecode(response.body));
    if (sections.isEmpty) {
      throw const FormatException('The gallery catalog has no snippets.');
    }

    final imagePaths = {
      for (final entries in sections.values)
        for (final entry in entries) entry.imagePath,
    }.toList();
    final client = HttpClient();
    try {
      for (var i = 0; i < imagePaths.length; i += _parallelDownloads) {
        await Future.wait([
          for (final path in imagePaths.skip(i).take(_parallelDownloads))
            _downloadImage(client, path, storageDir),
        ]);
      }
    } finally {
      client.close(force: true);
    }

    await File(p.join(storageDir, 'gallery_parameters.json'))
        .writeAsString(response.body);
    if (version.isNotEmpty) {
      await File(p.join(storageDir, 'mobject_version.txt'))
          .writeAsString(version);
    }
  }

  static const _parallelDownloads = 8;

  Future<void> _downloadImage(
    HttpClient client,
    String imagePath,
    String storageDir,
  ) async {
    final request =
        await client.getUrl(imageBaseUrl.resolve(Uri.encodeFull(imagePath)));
    final response = await request.close();
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode} for $imagePath');
    }
    final file = File(p.join(storageDir, imagePath));
    await file.parent.create(recursive: true);
    await response.pipe(file.openWrite());
  }
}

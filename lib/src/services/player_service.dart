import 'dart:async';
import 'dart:convert';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/constants.dart';
import 'package:lumide_manim_sideview/src/models/models.dart';
import 'package:lumide_manim_sideview/src/services/media_server.dart';
import 'package:lumide_manim_sideview/src/services/player_html.dart';
import 'package:lumide_manim_sideview/src/services/plugin_paths.dart';
import 'package:lumide_manim_sideview/src/services/settings.dart';

/// Manages the Manim Sideview webview player panel.
class PlayerService {
  PlayerService({
    required this.context,
    required this.mediaServer,
    required this.onRunNewScene,
    required this.logInfo,
    required this.logError,
  });

  final LumideContext context;
  final MediaServer mediaServer;
  final Future<void> Function(String? srcPath) onRunNewScene;
  final void Function(String message) logInfo;
  final void Function(String message) logError;

  late final Settings _settings = Settings(context.workspace);
  LumideWebviewPanel? _panel;

  /// Plays or reloads [media] in the right-side Manim Sideview panel.
  Future<void> playMedia({
    required ResolvedMedia media,
    required RunningConfig config,
  }) async {
    final ResolvedMedia(:mediaPath, :isImage) = media;
    final srcPath = config.srcPath;
    final resourceUrl = await mediaServer.registerMedia(mediaPath);
    final autoPlay = await _settings.flag(
      confPreviewAutoPlay,
      defaultPreviewAutoPlay,
      srcPath: srcPath,
    );

    if (_panel case final panel?) {
      logInfo('Reloading media preview for "$mediaPath"');
      await panel.postMessage(
        jsonEncode({
          'command': 'reload',
          'isImage': isImage,
          'resource': resourceUrl,
          'outputFile': mediaPath,
          'sourceFile': config.srcPath,
          'moduleName': config.sceneName,
          'autoPlay': autoPlay,
        }),
      );
      return;
    }

    final looping = await _settings.flag(
      confPreviewLooping,
      defaultPreviewLooping,
      srcPath: srcPath,
    );
    final showProgressOnIdle = await _settings.flag(
      confPreviewShowProgressOnIdle,
      defaultPreviewShowProgressOnIdle,
      srcPath: srcPath,
    );
    final progressColor = await _settings.text(
      confPreviewProgressColor,
      defaultPreviewProgressColor,
      srcPath: srcPath,
    );
    final checkeredBackground = await _settings.flag(
      confCheckeredBackground,
      defaultCheckeredBackground,
      srcPath: srcPath,
    );

    final html = buildPlayerHtml(
      PlayerHtmlOptions(
        resourceUrl: resourceUrl,
        isImage: isImage,
        outputFile: mediaPath,
        sourceFile: config.srcPath,
        sceneName: config.sceneName,
        autoPlay: autoPlay,
        looping: looping,
        showProgressOnIdle: showProgressOnIdle,
        progressColor: progressColor,
        checkeredBackground: checkeredBackground,
      ),
    );

    logInfo('Opening Manim Sideview panel for "$mediaPath"');
    final panel = await context.window.createWebviewPanel(
      playerViewType,
      pluginName,
      options: {
        'html': html,
        'placement': 'right',
      },
    );
    _panel = panel;

    panel.onDidReceiveMessage((raw) {
      unawaited(_handleWebviewMessage(panel, raw));
    });
  }

  Future<void> dispose() async {
    final panel = _panel;
    _panel = null;
    await panel?.dispose();
  }

  Future<void> _handleWebviewMessage(
    LumideWebviewPanel panel,
    dynamic raw,
  ) async {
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

    switch (msg['command']) {
      case 'executeSelfCommand':
        if (msg['name'] == 'renderNewScene') {
          final args = msg['args'];
          final srcPath =
              args is List && args.isNotEmpty ? args.first?.toString() : null;
          await onRunNewScene(srcPath);
        }
      case 'openSource':
        final targetPath = msg['path']?.toString();
        if (targetPath != null && targetPath.isNotEmpty) {
          await context.editor.openDocument(fileUriOf(targetPath));
        }
      case 'errorMessage':
        final text = msg['text']?.toString();
        if (text != null && text.isNotEmpty) {
          logError(text);
          await context.window.showMessage(
            text,
            type: MessageType.error,
            title: pluginName,
          );
        }
    }
  }
}

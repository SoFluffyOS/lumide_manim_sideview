/// Manim Sideview plugin for Lumide IDE.
library;

import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/commands.dart';
import 'package:lumide_manim_sideview/src/constants.dart';
import 'package:lumide_manim_sideview/src/services/services.dart';

export 'src/commands.dart';
export 'src/constants.dart';
export 'src/models/models.dart';
export 'src/services/services.dart';

/// Lumide plugin entrypoint for Manim Sideview.
class ManimSideviewPlugin extends LumidePlugin {
  MediaServer? _mediaServer;
  SideviewService? _sideview;
  LumideContext? _context;

  @override
  Future<void> onActivate(LumideContext context) async {
    _context = context;
    final mediaServer = MediaServer();
    _mediaServer = mediaServer;

    final sideview = SideviewService(
      context: context,
      mediaServer: mediaServer,
      log: log,
    );
    _sideview = sideview;
    await sideview.initialize();

    await _registerCommand(
      context,
      cmdRun,
      () => sideview.cmdRun(lastFrameOnly: false),
    );
    await _registerCommand(
      context,
      cmdRenderLastFrame,
      () => sideview.cmdRun(lastFrameOnly: true),
    );
    await context.commands.registerCommand(
      id: cmdShowMenu,
      title: manimCommandTitles[cmdShowMenu] ?? cmdShowMenu,
      category: manimCategory,
      callback: ([args]) => _guard(
        cmdShowMenu,
        () => sideview.showMenu(
          position: switch (args?['position']) {
            final Map position => position.cast<String, int>(),
            _ => null,
          },
        ),
      ),
    );
    await _registerCommand(
      context,
      cmdStop,
      () => sideview.cmdStop(),
    );
    await _registerCommand(
      context,
      cmdRemoveAllJobs,
      () => sideview.cmdRemoveAllJobs(),
    );
    await _registerCommand(
      context,
      cmdRemoveCurrentJob,
      () => sideview.cmdRemoveJob(),
    );
    await _registerCommand(
      context,
      cmdRenderNewScene,
      () => sideview.cmdRenderNewScene(),
    );
    await _registerCommand(
      context,
      cmdShowMobjectGallery,
      () => sideview.galleryService.show(),
    );
    await _registerCommand(
      context,
      cmdSyncMobjectGallery,
      () => sideview.galleryService.synchronize(forceDownload: true),
    );
    await _registerCommand(
      context,
      cmdUpdateDefaultManimConfig,
      () => sideview.cmdUpdateDefaultManimConfig(),
    );
    await _registerCommand(
      context,
      cmdShowOutputChannel,
      () => sideview.cmdShowOutputChannel(),
    );
    await _registerCommand(
      context,
      cmdShowExtensionManimConfig,
      () => sideview.cmdShowExtensionManimConfig(),
    );
    await _registerCommand(
      context,
      cmdShowManimExecTerminal,
      () => sideview.cmdShowManimExecTerminal(),
    );

    log('Manim Sideview activated.');
  }

  @override
  Future<void> onDeactivate() async {
    await _sideview?.dispose();
    await _mediaServer?.dispose();
    _sideview = null;
    _mediaServer = null;
    _context = null;
  }

  Future<void> _registerCommand(
    LumideContext context,
    String id,
    Future<void> Function() handler,
  ) {
    final title = manimCommandTitles[id] ?? id;
    return context.commands.registerCommand(
      id: id,
      title: title,
      category: manimCategory,
      callback: ([_]) => _guard(id, handler),
    );
  }

  Future<void> _guard(String commandId, Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stack) {
      log('[ERROR] Command $commandId failed: $error\n$stack');
      try {
        await _context?.window.showMessage(
          'Manim Sideview error ($commandId): $error',
          type: MessageType.error,
          title: pluginName,
        );
      } catch (_) {}
    }
  }
}

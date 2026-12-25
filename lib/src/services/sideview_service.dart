import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/src/constants.dart';
import 'package:lumide_manim_sideview/src/models/models.dart';
import 'package:lumide_manim_sideview/src/services/gallery_service.dart';
import 'package:lumide_manim_sideview/src/services/manim_locator.dart';
import 'package:lumide_manim_sideview/src/services/media_server.dart';
import 'package:lumide_manim_sideview/src/services/output_writer.dart';
import 'package:lumide_manim_sideview/src/services/player_service.dart';
import 'package:lumide_manim_sideview/src/services/plugin_paths.dart';
import 'package:lumide_manim_sideview/src/services/process_hub.dart';
import 'package:lumide_manim_sideview/src/services/settings.dart';
import 'package:path/path.dart' as p;

/// A render that did not give a video or image; the message is for the user.
class RenderException implements Exception {
  const RenderException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The Manim process of a render, from the moment it is being started.
class _ActiveRender {
  _ActiveRender(this.process);

  final Future<HostProcess> process;
  final _ended = Completer<void>();

  /// Completes when the process exited and its broken files are gone.
  Future<void> get ended => _ended.future;
}

/// Core orchestrator for Manim Sideview commands, process lifecycle, and UI.
class SideviewService {
  SideviewService({
    required this.context,
    required this.mediaServer,
    required this.log,
  }) {
    playerService = PlayerService(
      context: context,
      mediaServer: mediaServer,
      onRunNewScene: (srcPath) =>
          _guard(() => cmdRenderNewScene(srcPath: srcPath)),
      logInfo: _logInfo,
      logError: _logError,
    );
    galleryService = GalleryService(
      context: context,
      mediaServer: mediaServer,
      logInfo: _logInfo,
      logError: _logError,
    );
  }

  final LumideContext context;
  final MediaServer mediaServer;
  final void Function(String message) log;

  late final PlayerService playerService;
  late final GalleryService galleryService;
  late final ProcessHub _processes = ProcessHub(context.shell);
  late final ManimLocator _locator = ManimLocator(context);
  late final Settings _settings = Settings(context.workspace);

  final JobManager _jobManager = JobManager();
  final Map<String, String> _previousSceneNames = {};
  final List<LumideDisposable> _disposables = [];

  LumideOutputChannel? _pluginLogChannel;
  LumideOutputChannel? _manimOutputChannel;
  LumideTerminal? _execTerminal;

  ManimConfig _defaultConfig = const ManimConfig();
  _ActiveRender? _active;
  String? _runningSrcPath;

  /// Identifies the newest render. A render that finds a newer number was
  /// stopped or replaced, and must not touch the job or the preview.
  int _renderId = 0;
  bool _statusBarCreated = false;
  bool _toolbarVisible = false;
  String? _toolbarPath;

  /// Initializes default config, status bar, shell listeners, and editor hooks.
  Future<void> initialize() async {
    _pluginLogChannel = await context.window.createOutputChannel(pluginName);
    await _loadDefaultConfig();

    _disposables.add(
      context.workspace.onDidSaveTextDocument((uri) {
        unawaited(_guard(() => _onDidSave(uri)));
      }),
    );

    _disposables.add(
      context.editor.onDidChangeActiveDocument((uri) {
        unawaited(_guard(() => _onDidChangeActiveDocument(uri)));
      }),
    );

    _disposables.add(
      context.toolbar.onTap((id, position) {
        if (id == toolbarRunId) {
          unawaited(_guard(() => showMenu(position: position)));
        }
      }),
    );

    galleryService.trackSelections();
    final activeUri = await context.editor.getActiveDocumentUri();
    await _onDidChangeActiveDocument(activeUri);
  }

  /// Reports what [action] throws; it was not started by a command, so
  /// nothing else does.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stack) {
      log('$stack');
      await _showError('$error');
    }
  }

  /// Renders the scene of [srcPath] or the active file.
  ///
  /// Without [lastFrameOnly], it renders what it rendered last: the video or
  /// the last frame.
  Future<void> cmdRun({
    String? srcPath,
    bool autoRun = false,
    bool? lastFrameOnly,
    Map<String, int>? position,
  }) async {
    var activeJob = srcPath != null ? _jobManager.getJob(srcPath) : null;

    if (autoRun && activeJob == null) {
      _logInfo(
        'Ignoring auto-run of $srcPath for lack of a first-time manual run.',
      );
      return;
    }

    final String targetPath;
    if (activeJob != null) {
      targetPath = activeJob.config.srcPath;
    } else if (srcPath != null) {
      targetPath = srcPath;
    } else {
      final activeUri = await context.editor.getActiveDocumentUri();
      if (activeUri == null || !activeUri.endsWith('.py')) {
        if (!autoRun) {
          await _showError('You need to select a valid Python source file.');
        }
        return;
      }
      targetPath = filePathOf(activeUri);
      activeJob = _jobManager.getJob(targetPath);
    }

    final cfgResult = await _loadManimConfigForFile(targetPath);
    final manimConfig = cfgResult.config;
    final isConfFile = cfgResult.isFromFile;

    if (isConfFile &&
        (activeJob == null || !activeJob.config.isUsingConfFile)) {
      _logInfo('Loaded manim.cfg from working directory.');
      await context.window.showMessage(
        'Loaded manim.cfg configuration from the working directory.',
        title: pluginName,
      );
    }

    final RunningConfig runningConfig;
    if (activeJob != null) {
      activeJob.config.manimConfig = manimConfig;
      activeJob.config.isUsingConfFile = isConfFile;
      runningConfig = activeJob.config;
    } else {
      final sceneName = await _pickSceneName(
        targetPath,
        position: position,
        askForOnlyScene: false,
      );
      if (sceneName == null) return;

      runningConfig = RunningConfig(
        srcPath: targetPath,
        sceneName: sceneName,
        isUsingConfFile: isConfFile,
        manimConfig: manimConfig,
      );
    }

    if (lastFrameOnly != null) runningConfig.lastFrameOnly = lastFrameOnly;
    await _render(runningConfig);
  }

  /// Shows what can be done with the active file, or renders it when it was
  /// not rendered before.
  Future<void> showMenu({Map<String, int>? position}) async {
    final targetPath = await _activePythonPath();
    if (targetPath == null) {
      await _showError('Open a Python file with a Manim scene first.');
      return;
    }
    if (!_jobManager.hasJob(targetPath)) {
      await cmdRun(
        srcPath: targetPath,
        lastFrameOnly: false,
        position: position,
      );
      return;
    }

    final pick = await context.window.showQuickPick(
      [
        if (_runningSrcPath == targetPath)
          const QuickPickItem(
            label: 'Stop Rendering',
            icon: iconStop,
            payload: 'stop',
          )
        else ...const [
          QuickPickItem(
            label: 'Render Video',
            icon: iconRender,
            payload: 'video',
          ),
          QuickPickItem(
            label: 'Render Last Frame',
            tooltip: 'Much faster than the video. Good for layouts.',
            icon: iconLastFrame,
            payload: 'lastFrame',
          ),
        ],
        const QuickPickItem(
          label: 'Switch Scene...',
          icon: iconSwitchScene,
          payload: 'switch',
        ),
        const QuickPickItem(label: '', isSeparator: true),
        const QuickPickItem(
          label: 'Mobject Gallery',
          icon: iconGallery,
          payload: 'gallery',
        ),
      ],
      position: position,
    );

    switch (pick?.payload) {
      case 'stop':
        await cmdStop();
      case 'video':
        await cmdRun(srcPath: targetPath, lastFrameOnly: false);
      case 'lastFrame':
        await cmdRun(srcPath: targetPath, lastFrameOnly: true);
      case 'switch':
        await cmdRenderNewScene(srcPath: targetPath, position: position);
      case 'gallery':
        await galleryService.show();
    }
  }

  /// Terminates the currently running Manim process, if any.
  Future<void> cmdStop() async {
    final srcPath = _runningSrcPath;
    _renderId++;
    if (srcPath == null) return;
    _runningSrcPath = null;
    _jobManager.getJob(srcPath)?.status = JobStatus.error;
    await _refreshStatusBar();
    await _stopRunning();
  }

  /// Ends the current Manim process, also one that is still starting.
  Future<void> _stopRunning() async {
    final active = _active;
    if (active == null) return;
    final HostProcess process;
    try {
      process = await active.process;
    } catch (_) {
      // It never started; its render reports why.
      return;
    }
    await process.stop(timeout: const Duration(seconds: 6));
    await active.ended.timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// Clears all active Manim jobs.
  Future<void> cmdRemoveAllJobs() async {
    await cmdStop();
    _jobManager.removeAll();
    await _refreshStatusBar();
  }

  /// Cancels and removes the active job for [srcPath] or the active Python file.
  Future<void> cmdRemoveJob({String? srcPath}) async {
    final targetPath = srcPath ?? await _activePythonPath();
    if (targetPath == null) return;
    final job = _jobManager.getJob(targetPath);
    if (job == null) return;

    if (_runningSrcPath == targetPath) {
      await cmdStop();
    }
    _jobManager.removeJob(targetPath);
    await _refreshStatusBar();
  }

  /// Prompts for a different scene in the current file and renders it.
  Future<void> cmdRenderNewScene({
    String? srcPath,
    Map<String, int>? position,
  }) async {
    final targetPath = srcPath ?? await _activePythonPath();
    if (targetPath == null) {
      await _showError('Open a Python file with a Manim scene first.');
      return;
    }
    final job = _jobManager.getJob(targetPath);
    if (job == null) {
      await cmdRun(srcPath: targetPath, position: position);
      return;
    }

    final newScene = await _pickSceneName(
      job.config.srcPath,
      position: position,
    );
    if (newScene == null) return;

    job.config.sceneName = newScene;
    await cmdRun(srcPath: job.config.srcPath);
  }

  /// Syncs the fallback `manim.cfg.json` using `manim cfg show`.
  Future<void> cmdUpdateDefaultManimConfig() async {
    await context.window.showMessage(
      'Syncing fallback Manim configuration...',
      title: pluginName,
    );
    final manim = await _locator.locate();
    final result = await context.shell.run(
      manim.executable,
      const ['cfg', 'show'],
      environment: buildSpawnEnv(manim.executable, binDir: manim.binDir),
    );
    if (result.exitCode != 0) {
      await _showError(
        'Failed to run "manim cfg show" (exit code ${result.exitCode}).',
      );
      return;
    }

    final parsed = parseManimCfgShowOutput(result.stdout);
    _defaultConfig = _defaultConfig.copyWith(
      mediaDir: parsed['media_dir'],
      videoDir: parsed['video_dir'],
      imagesDir: parsed['images_dir'],
    );
    await _saveDefaultConfig(_defaultConfig);
    await context.window.showMessage(
      'Successfully updated internal defaults from local Manim executable.',
      title: pluginName,
    );
  }

  /// Shows the plugin diagnostic output channel.
  Future<void> cmdShowOutputChannel() async {
    _pluginLogChannel ??= await context.window.createOutputChannel(pluginName);
    await _pluginLogChannel!.show();
  }

  /// Opens the internal `manim.cfg.json` defaults file in the editor.
  Future<void> cmdShowExtensionManimConfig() async {
    final storageCfg = File(await _storageConfigPath());
    final target = storageCfg.existsSync()
        ? storageCfg
        : File(pluginFile(assetManimCfgJson));
    if (!target.existsSync()) {
      await _showError('Internal Manim config file not found.');
      return;
    }
    await context.editor.openDocument(fileUriOf(target.path));
  }

  /// Shows the post-render execution terminal if open.
  Future<void> cmdShowManimExecTerminal() async {
    final term = _execTerminal;
    if (term == null) {
      await _showError('There is no internal execution terminal open.');
      return;
    }
    await term.show();
  }

  Future<void> dispose() async {
    _renderId++;
    _runningSrcPath = null;
    await _stopRunning();
    _processes.dispose();
    for (final d in _disposables) {
      d.dispose();
    }
    _disposables.clear();
    await playerService.dispose();
    await galleryService.dispose();
    if (_statusBarCreated) {
      await context.statusBar.disposeItem(statusBarJobId);
    }
    if (_toolbarVisible) {
      await context.toolbar.unregisterItem(toolbarRunId);
    }
  }

  // --- Process Execution ---

  Future<void> _render(RunningConfig config) async {
    final srcPath = config.srcPath;
    final ResolvedManim manim;
    try {
      manim = await _locator.locate(srcPath: srcPath);
    } on ManimNotFoundException catch (error) {
      await _showError('$error');
      return;
    }

    // From here on this render replaces the one before it.
    final renderId = ++_renderId;
    bool isCurrent() => renderId == _renderId;
    final replacedPath = _runningSrcPath;
    if (replacedPath != null && replacedPath != srcPath) {
      _jobManager.getJob(replacedPath)?.status = JobStatus.error;
    }
    _runningSrcPath = srcPath;
    final job = _jobManager.getJob(srcPath) ?? _jobManager.addJob(config);
    job.status = JobStatus.running;

    ResolvedMedia? media;
    try {
      if (_toolbarPath == srcPath) await _setToolbarVisible(true);
      await _refreshStatusBar();
      // One render at a time: the previous one ends before this one starts,
      // so two processes never write the same media files.
      await _stopRunning();
      if (!isCurrent()) return;
      media = await _runManim(manim, config, isCurrent);
      if (!isCurrent()) return;
    } on RenderException catch (error) {
      if (isCurrent()) await _showError('$error');
    } finally {
      if (isCurrent()) {
        _runningSrcPath = null;
        job.status = media == null ? JobStatus.error : JobStatus.active;
        await _refreshStatusBar();
      }
    }
    if (media == null) return;

    if (await _settings.flag(confPreview, defaultPreview, srcPath: srcPath)) {
      await playerService.playMedia(media: media, config: config);
    }
    await _runPostRenderCommand(media.mediaPath, config);
  }

  /// Renders the scene and returns the file Manim wrote, or null when the
  /// render was stopped or replaced.
  Future<ResolvedMedia?> _runManim(
    ResolvedManim manim,
    RunningConfig config,
    bool Function() isCurrent,
  ) async {
    final srcPath = config.srcPath;
    final sceneName = config.sceneName.trim();
    final lastFrameOnly = config.lastFrameOnly;
    final channel = await _ensureManimOutputChannel();
    final streamOutput = await _settings.flag(
      confOutputToTerminal,
      defaultOutputToTerminal,
      srcPath: srcPath,
    );
    final focusOutput = await _settings.flag(
      confFocusOutputOnRun,
      defaultFocusOutputOnRun,
      srcPath: srcPath,
    );
    final userArguments = await _settings.text(
      confCommandLineArgs,
      defaultCommandLineArgs,
      srcPath: srcPath,
    );
    if (focusOutput) await channel.show();
    if (!isCurrent()) return null;

    final options = splitCommandLine(userArguments);
    final arguments = [
      srcPath,
      ...switch (lastFrameOnly) {
        true => lastFrameArguments(options),
        false => options,
      },
      sceneName,
    ];
    final writer = OutputWriter(channel)
      ..add('"${manim.executable}" ${arguments.join(' ')}\n');
    final startedAt = DateTime.now();
    final active = _ActiveRender(
      _processes.spawn(
        manim.executable,
        arguments,
        workingDirectory: config.srcRootFolder,
        environment: buildSpawnEnv(manim.executable, binDir: manim.binDir),
      ),
    );
    _active = active;

    final stdoutLog = LogTail();
    final prompt = ChunkMatcher(manimInteractiveChoicePrompt);
    var sceneIsMissing = false;
    final int exitCode;
    try {
      final process = await active.process;
      final outputDone = Future.wait([
        process.stdout.forEach((data) {
          stdoutLog.add(data);
          if (streamOutput) writer.add(data);
          if (sceneIsMissing || !prompt.matches(data)) return;
          // Manim now waits for an answer nobody can give it.
          sceneIsMissing = true;
          unawaited(process.stop());
        }),
        process.stderr.forEach((data) {
          if (streamOutput) writer.add(data);
        }),
      ]);
      exitCode = await process.exitCode;
      await outputDone;
      if (process.wasForced) {
        await deleteClipsWrittenSince(startedAt, config.outputRoots, sceneName);
      }
      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
      writer.add(
        '[${process.pid}] Execution returned code=$exitCode '
        'in ${(elapsed / 1000).toStringAsFixed(2)}s\n',
      );
    } finally {
      if (identical(_active, active)) _active = null;
      active._ended.complete();
      await writer.close();
    }
    if (!isCurrent()) return null;

    if (sceneIsMissing) {
      _jobManager.removeJob(srcPath);
      throw RenderException(
        'Scene "$sceneName" does not exist in the source file.',
      );
    }
    if (exitCode != 0) {
      throw RenderException(
        'Error rendering "$sceneName" (exit code $exitCode). '
        'Check the Manim output for details.',
      );
    }

    final logged = parseMediaOutputFromLog('$stdoutLog');
    if (logged != null) {
      final path = p.join(config.srcRootFolder, logged.mediaPath);
      if (File(path).existsSync()) return ResolvedMedia(path);
    }
    final written = await findRenderedMedia(
      config.outputRoots,
      sceneName,
      since: startedAt,
    );
    if (written != null) return written;
    throw RenderException(
      'Manim finished without a video or image for "$sceneName". '
      'Check the Manim output for details.',
    );
  }

  Future<void> _runPostRenderCommand(
    String outputPath,
    RunningConfig config,
  ) async {
    final template = await _settings.text(
      confTerminalCommand,
      defaultTerminalCommand,
      srcPath: config.srcPath,
    );
    if (template.trim().isEmpty) return;

    final isWindows = Platform.isWindows;
    final command = fillShellCommand(
      template,
      {
        'outputPath': outputPath,
        'sourcePath': config.srcPath,
        'sceneName': config.sceneName,
      },
      isWindows: isWindows,
    );

    // A terminal the user closed takes text without an error, so each
    // command gets its own, in place of the last one.
    try {
      await _execTerminal?.dispose();
    } catch (_) {
      // The user closed it.
    }
    final terminal = await context.window.createTerminal(name: 'manim-exec');
    _execTerminal = terminal;
    final folder = shellQuote(config.srcRootFolder, isWindows: isWindows);
    await terminal.sendText('cd $folder');
    await terminal.sendText(command);
  }

  // --- Scene & Config Helpers ---

  Future<String?> _pickSceneName(
    String srcPath, {
    Map<String, int>? position,
    bool askForOnlyScene = true,
  }) async {
    final file = File(srcPath);
    if (!file.existsSync()) {
      await context.window.showMessage(
        'Source file "$srcPath" does not exist.',
        type: MessageType.warning,
        title: pluginName,
      );
      return null;
    }

    final source = await file.readAsString();
    final scenes = parseSceneClasses(source);
    final prev = _previousSceneNames[srcPath];

    if (scenes case [final scene] when !askForOnlyScene) {
      _previousSceneNames[srcPath] = scene;
      return scene;
    }

    if (scenes.isNotEmpty) {
      final ordered = <String>[
        ...scenes.where((s) => s != prev),
        if (prev != null && scenes.contains(prev)) prev,
      ];

      final items = <QuickPickItem>[
        for (final scene in ordered)
          QuickPickItem(
            label: scene,
            description: scene == prev ? 'Last rendered' : null,
            icon: iconRender,
            payload: scene,
          ),
        const QuickPickItem(
          label: 'Other Scene...',
          icon: iconOther,
          payload: '__custom__',
        ),
      ];

      final pick = await context.window.showQuickPick(
        items,
        placeholder: 'Manim Sideview: Pick your scene name',
        position: position,
      );
      if (pick == null) return null;

      if (pick.payload != '__custom__') {
        final selected = pick.payload?.toString() ?? pick.label;
        _previousSceneNames[srcPath] = selected;
        return selected;
      }
    }

    final input = await context.window.showInputBox(
      title: 'Manim Sideview',
      prompt: 'Input the name of your scene',
      value: prev,
    );
    final trimmed = input?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;

    _previousSceneNames[srcPath] = trimmed;
    return trimmed;
  }

  Future<({ManimConfig config, bool isFromFile})> _loadManimConfigForFile(
    String srcPath,
  ) async {
    final cfgFile = File(p.join(p.dirname(srcPath), 'manim.cfg'));
    if (!cfgFile.existsSync()) {
      return (config: _defaultConfig, isFromFile: false);
    }

    try {
      final content = await cfgFile.readAsString();
      final parsed = parseManimCfgIni(content, _defaultConfig);
      return (config: parsed, isFromFile: true);
    } catch (e) {
      await _showError(
        'Error parsing manim.cfg, ignoring it: $e',
      );
      return (config: _defaultConfig, isFromFile: false);
    }
  }

  Future<void> _loadDefaultConfig() async {
    final storageFile = File(await _storageConfigPath());
    final bundledFile = File(pluginFile(assetManimCfgJson));
    final file = storageFile.existsSync() ? storageFile : bundledFile;
    if (!file.existsSync()) return;

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        _defaultConfig = ManimConfig.fromJson(decoded);
      }
    } catch (e) {
      _logError('Failed to load default manim.cfg.json: $e');
    }
  }

  Future<void> _saveDefaultConfig(ManimConfig config) async {
    final file = File(await _storageConfigPath());
    await file.parent.create(recursive: true);
    await file.writeAsString(config.toPrettyJson());
  }

  Future<String> _storageConfigPath() async {
    final dir = await context.workspace.getPluginStorageDir();
    return p.join(dir, 'manim.cfg.json');
  }

  // --- Editor, Status Bar & Toolbar Listeners ---

  Future<void> _onDidSave(String uri) async {
    final path = filePathOf(uri);
    if (path == await _activePythonPath()) await _updateToolbar(path);
    if (!_jobManager.hasJob(path)) return;
    final runOnSave = await _settings.flag(
      confRunOnSave,
      defaultRunOnSave,
      srcPath: path,
    );
    if (!runOnSave) return;
    await cmdRun(srcPath: path, autoRun: true);
  }

  Future<void> _onDidChangeActiveDocument(String? uri) async {
    galleryService.activeDocumentChanged(uri);
    final path = switch (uri) {
      final uri? when uri.endsWith('.py') => filePathOf(uri),
      _ => null,
    };
    await _updateToolbar(path);
    await _refreshStatusBar();
  }

  /// Shows the button only while the file at [path] works with Manim: the
  /// toolbar is shared by all plugins.
  Future<void> _updateToolbar(String? path) async {
    _toolbarPath = path;
    final isManim =
        path != null && (_jobManager.hasJob(path) || await _isManimFile(path));
    // Another file was opened while this one was read.
    if (_toolbarPath != path) return;
    await _setToolbarVisible(isManim);
  }

  Future<bool> _isManimFile(String path) async {
    try {
      return isManimSource(await File(path).readAsString());
    } catch (_) {
      // Not saved yet, or not text.
      return false;
    }
  }

  Future<void> _setToolbarVisible(bool visible) async {
    if (visible == _toolbarVisible) return;
    _toolbarVisible = visible;
    if (visible) {
      await context.toolbar.registerItem(
        id: toolbarRunId,
        icon: iconManim,
        tooltip: 'Render Manim Scene',
        alignment: ToolbarItemAlignment.right,
        priority: 10,
      );
    } else {
      await context.toolbar.unregisterItem(toolbarRunId);
    }
  }

  /// Shows the job of the active file, whichever file is rendering.
  Future<void> _refreshStatusBar() async {
    final targetPath = await _activePythonPath();
    final job = targetPath != null ? _jobManager.getJob(targetPath) : null;

    if (job == null) {
      if (_statusBarCreated) {
        await context.statusBar.hide(statusBarJobId);
      }
      return;
    }

    final scene = job.config.sceneName;
    final (text, iconName, color) = switch (job.status) {
      JobStatus.newJob => (scene, iconManim, null),
      JobStatus.running => ('Rendering $scene', iconRunning, '#4fc1ff'),
      JobStatus.active => (scene, iconDone, '#4fc1ff'),
      JobStatus.error => ('$scene not rendered', iconFailed, '#f14c4c'),
    };

    if (!_statusBarCreated) {
      _statusBarCreated = true;
      await context.statusBar.createItem(
        id: statusBarJobId,
        text: text,
        tooltip: 'Manim',
        command: cmdShowMenu,
        iconName: iconName,
        color: color,
        alignment: 'left',
        priority: 5,
      );
    } else {
      await context.statusBar.updateItem(
        statusBarJobId,
        text: text,
        iconName: iconName,
        color: color,
      );
      await context.statusBar.show(statusBarJobId);
    }
  }

  Future<String?> _activePythonPath() async {
    final uri = await context.editor.getActiveDocumentUri();
    if (uri == null || !uri.endsWith('.py')) return null;
    return filePathOf(uri);
  }

  Future<LumideOutputChannel> _ensureManimOutputChannel() async {
    return _manimOutputChannel ??=
        await context.window.createOutputChannel('manim');
  }

  void _logInfo(String msg) {
    final line = '[INFO] $msg';
    log(line);
    unawaited(_pluginLogChannel?.appendLine(line));
  }

  void _logError(String msg) {
    final line = '[ERROR] $msg';
    log(line);
    unawaited(_pluginLogChannel?.appendLine(line));
  }

  Future<void> _showError(String msg) async {
    _logError(msg);
    await context.window.showMessage(
      msg,
      type: MessageType.error,
      title: pluginName,
    );
  }
}

import 'package:lumide_manim_sideview/src/constants.dart';

/// Public command titles, kept in sync with `plugin.yaml`.
const manimCommandTitles = <String, String>{
  cmdRun: 'Manim: Render Scene',
  cmdRenderLastFrame: 'Manim: Render Last Frame',
  cmdStop: 'Manim: Stop Rendering',
  cmdRemoveAllJobs: 'Manim: Clear All Active Jobs',
  cmdRemoveCurrentJob: 'Manim: Cancel Active Job of Current File',
  cmdRenderNewScene: 'Manim: Switch Scene',
  cmdShowMenu: 'Manim: Show Menu',
  cmdShowMobjectGallery: 'Manim: Open Mobject Gallery',
  cmdSyncMobjectGallery: 'Manim: Find Mobject Gallery Updates',
  cmdUpdateDefaultManimConfig:
      'Manim: Sync Internal Manim Config with Local Executable',
  cmdShowOutputChannel: 'Manim: Show Output Channel',
  cmdShowExtensionManimConfig: 'Manim: Show Internal Manim Config',
  cmdShowManimExecTerminal: 'Manim: Show Internal Execution Terminal',
};

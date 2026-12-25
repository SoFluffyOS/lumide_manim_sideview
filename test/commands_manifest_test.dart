import 'dart:io';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';
import 'package:test/test.dart';

void main() {
  final manifest = LumideManifest.fromYaml(
    File('plugin.yaml').readAsStringSync(),
  );

  test('plugin.yaml lists every command with its runtime title', () {
    final manifestTitles = {
      for (final command in manifest.commands) command.id: command.title,
    };
    expect(manifestTitles, manimCommandTitles);
  });

  test('commands are in the Manim category', () {
    for (final command in manifest.commands) {
      expect(command.category, manimCategory);
    }
  });

  test('onCommand activation events name listed commands', () {
    for (final event in manifest.activationEvents) {
      if (!event.startsWith('onCommand:')) continue;
      expect(
        manimCommandTitles,
        contains(event.substring('onCommand:'.length)),
      );
    }
  });

  test('requests webview ui capability', () {
    expect(manifest.uiCapabilities, contains('webview'));
  });

  test('configuration defaults match constants', () {
    final defaults = {
      for (final prop in manifest.configuration) prop.key: prop.defaultValue,
    };
    expect(defaults[confDefaultManimPath], defaultManimPath);
    expect(defaults[confCommandLineArgs], defaultCommandLineArgs);
    expect(defaults[confRunOnSave], defaultRunOnSave);
    expect(defaults[confFocusOutputOnRun], defaultFocusOutputOnRun);
    expect(
      defaults[confPreviewShowProgressOnIdle],
      defaultPreviewShowProgressOnIdle,
    );
    expect(defaults[confPreviewProgressColor], defaultPreviewProgressColor);
    expect(defaults[confPreviewAutoPlay], defaultPreviewAutoPlay);
    expect(defaults[confPreviewLooping], defaultPreviewLooping);
    expect(defaults[confOutputToTerminal], defaultOutputToTerminal);
    expect(defaults[confTerminalCommand], defaultTerminalCommand);
    expect(defaults[confPreview], defaultPreview);
    expect(defaults[confCheckeredBackground], defaultCheckeredBackground);
  });
}

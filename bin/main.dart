/// Entry point for the Manim Sideview Lumide plugin.
library;

import 'dart:async';
import 'dart:io';

import 'package:lumide_manim_sideview/lumide_manim_sideview.dart';

void main() {
  runZonedGuarded(
    () => ManimSideviewPlugin().run(),
    (error, stack) {
      stderr.writeln('[lumide_manim_sideview] Uncaught error: $error\n$stack');
    },
  );
}

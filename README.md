# Manim Sideview for Lumide

[![pub package](https://img.shields.io/pub/v/lumide_manim_sideview.svg)](https://pub.dev/packages/lumide_manim_sideview)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Powered by SoFluffy](https://img.shields.io/badge/Powered%20by-SoFluffy-orange)](https://sofluffy.io)

Live video and image previews, scene runner, and Mobject snippet gallery for **[Manim](https://github.com/ManimCommunity/manim)** in [Lumide IDE](https://lumide.dev). A port of the VS Code extension [Manim Sideview](https://github.com/Rickaym/manim-sideview) by Rickaym.

## Highlights

- **Live Sideview Preview**: Renders your Manim scene and streams the resulting video or image in a right-hand sideview panel with play/pause, scrubbing, volume, loop, playback speed (`0.5x`–`2x`), Picture-in-Picture, and checkered background support.
- **Scene Auto-Detection**: Scans Python files for `Scene` subclasses (including `MovingCameraScene`, `ThreeDScene`, and your own base classes) and remembers your last rendered scene per file.
- **Render Last Frame**: See the end of your scene as an image, without waiting for the whole video.
- **Run on Save**: Optionally re-render a previously run scene automatically whenever you save the `.py` file.
- **`manim.cfg` Support**: Uses the `manim.cfg` next to your scene. The preview finds your video at any quality, resolution or frame rate.
- **Mobject Gallery**: Browse categorized Manim objects and click any preview image to insert its snippet at your cursor with adaptive indentation, plus online sync with [kolibril13/mobject-gallery](https://github.com/kolibril13/mobject-gallery).
- **Finds Your Manim**: Looks in your project's `.venv` or `venv` first, then the Python you picked in Lumide, then your `PATH`. Or set `manim-sideview.defaultManimPath`.

## Requirements

- **Lumide 0.25.0** or later.
- **Manim Community** installed on `PATH` or in a project virtual environment (or configured via `manim-sideview.defaultManimPath`).

## Commands

| Command | Title | Shortcut |
| --- | --- | --- |
| `manim-sideview.run` | Manim: Render Scene | `Ctrl+Alt+R` |
| `manim-sideview.renderLastFrame` | Manim: Render Last Frame | — |
| `manim-sideview.stop` | Manim: Stop Rendering | `Ctrl+Alt+X` |
| `manim-sideview.renderNewScene` | Manim: Switch Scene | `Ctrl+Alt+C` |
| `manim-sideview.removeCurrentJob` | Manim: Cancel Active Job of Current File | — |
| `manim-sideview.removeAllJobs` | Manim: Clear All Active Jobs | — |
| `manim-sideview.showMenu` | Manim: Show Menu | — |
| `manim-sideview.showMobjectGallery` | Manim: Open Mobject Gallery | — |
| `manim-sideview.syncMobjectGallery` | Manim: Find Mobject Gallery Updates | — |
| `manim-sideview.updateDefaultManimConfig` | Manim: Sync Internal Manim Config with Local Executable | — |
| `manim-sideview.showOutputChannel` | Manim: Show Output Channel | — |
| `manim-sideview.showExtensionManimConfig` | Manim: Show Internal Manim Config | — |
| `manim-sideview.showManimExecTerminal` | Manim: Show Internal Execution Terminal | — |

## Settings

| Key | Default | Description |
| --- | --- | --- |
| `manim-sideview.defaultManimPath` | `'manim'` | Executable name or absolute path to Manim. |
| `manim-sideview.commandLineArgs` | `''` | Extra Manim arguments, such as `-ql`. They win over `manim.cfg`. Quote values with spaces. |
| `manim-sideview.runOnSave` | `false` | Re-render a previously run `.py` file on save. |
| `manim-sideview.focusOutputOnRun` | `true` | Show the Manim output channel when rendering starts. |
| `manim-sideview.previewShowProgressOnIdle` | `true` | Keep the player progress bar visible while idle. |
| `manim-sideview.previewProgressColor` | `'#4fc1ff'` | Hex color for the player progress bar. |
| `manim-sideview.previewAutoPlay` | `true` | Automatically start video playback when ready. |
| `manim-sideview.previewLooping` | `true` | Loop video playback continuously. |
| `manim-sideview.outputToTerminal` | `true` | Stream Manim render output to the Manim output channel. |
| `manim-sideview.terminalCommand` | `''` | Command to run after each render, with `{outputPath}`, `{sourcePath}`, and `{sceneName}`. Values are quoted for you. |
| `manim-sideview.preview` | `true` | Open/update the sideview preview after rendering. |
| `manim-sideview.checkeredBackground` | `true` | Show a checkered background behind the preview. |

## Tips

- **Render faster while you work:** set `manim-sideview.commandLineArgs` to `-ql`.
- **Work on a layout:** pick **Render Last Frame** once and turn on `manim-sideview.runOnSave`. Every save now shows the last frame. **Render Video** goes back to the video.
- **Render a part of a long scene:** add `-n 3,7` to `manim-sideview.commandLineArgs` for animations 3 to 7.
- **OpenGL:** use `--renderer=opengl --write_to_movie`.

## Getting Started

1. Install the plugin in Lumide: **Plugins** → search for **Manim Sideview**.
2. Open a Python file with a Manim scene.
3. Click the film button in the toolbar or press `Ctrl+Alt+R`, and pick your scene.

That's it. The preview opens next to your code.

The button shows up in files that import Manim. Once a scene is rendered, the button and the scene's name in the status bar open the same small menu.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

It includes work by other people, under their own licenses: Manim Sideview, Mobject Gallery, OpenMoji, Twemoji, Bootstrap Icons and icons from Flaticon. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

---

Built with ❤️ by [SoFluffy](https://sofluffy.io).

## Happy Coding 🦊

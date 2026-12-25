# Manim Sideview for Lumide

[![pub package](https://img.shields.io/pub/v/lumide_manim_sideview.svg)](https://pub.dev/packages/lumide_manim_sideview) [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT) [![Powered by SoFluffy](https://img.shields.io/badge/Powered%20by-SoFluffy-orange)](https://sofluffy.io)

Render your [Manim](https://www.manim.community) scenes in [Lumide IDE](https://lumide.dev) and watch them right next to your code.

No more jumping between the editor, the terminal and a video player.

> **TL;DR**
>
> 1. Install **Manim Sideview** from the **Plugins** pane in Lumide.
> 2. Open a Python file with a Manim scene.
> 3. Press `Ctrl+Alt+R`. That's it.

## 🚀 Your first render

You need **Lumide 0.25.0** or later, and [Manim Community](https://docs.manim.community/en/stable/installation.html) in your project's virtual environment or on your `PATH`.

Save this as `scenes.py`:

```python
from manim import *


class SquareToCircle(Scene):
    def construct(self):
        square = Square()
        self.play(Create(square))
        self.play(Transform(square, Circle()))
```

Now click the film button in the toolbar, or press `Ctrl+Alt+R`. The video opens on the right when it's ready.

More than one scene in the file? Pick the one you want.

Click the button again, or the scene's name in the status bar, for the menu: render the video, render the last frame, switch scene, or open the gallery.

## 💎 What you get

- **Preview next to your code**: videos, GIFs and images, with scrubbing, loop, speed and Picture-in-Picture.
- **Render Last Frame**: check a layout without waiting for the whole video.
- **Render on save**: save the file, see the result.
- **Mobject Gallery**: click a picture, get its code at your cursor.
- **The right Manim**: your project's `.venv` or `venv` first, then the Python you picked in Lumide, then your `PATH`.
- **Your `manim.cfg`**: put it next to your scene. Any quality, resolution or frame rate works.

## 🔑 Tips

**Render faster while you work.** Set `manim-sideview.commandLineArgs` to `-ql`.

**Work on a layout.** Turn on `manim-sideview.runOnSave` and pick **Render Last Frame** once. Every save now shows the last frame. Pick **Render Video** to go back.

**Render a part of a long scene.** Add `-n 3,7` to `manim-sideview.commandLineArgs`. Manim counts animations from 0.

**Use OpenGL.** Add `--renderer=opengl`. Older Manim versions also need `--write_to_movie`.

**Do something with each render.** Set `manim-sideview.terminalCommand`, such as `cp {outputPath} ~/Desktop`. You can use `{outputPath}`, `{sourcePath}` and `{sceneName}`, and they are quoted for you.

**Can't see the button?** It shows up in files that import Manim. `Ctrl+Alt+R` works in any Python file.

**Manim is not found?** Set `manim-sideview.defaultManimPath` to its full path.

## 📦 Commands

Use the Command Palette (`Cmd+Shift+P` / `Ctrl+Shift+P`).

| Command | What it does | Shortcut |
| --- | --- | --- |
| **Manim: Render Scene** | Render the video | `Ctrl+Alt+R` |
| **Manim: Render Last Frame** | Render only the last frame, as an image | |
| **Manim: Switch Scene** | Pick another scene of the file | `Ctrl+Alt+C` |
| **Manim: Stop Rendering** | Stop the running render | `Ctrl+Alt+X` |
| **Manim: Show Menu** | Open the menu of the toolbar button | |
| **Manim: Open Mobject Gallery** | Browse and insert snippets | |
| **Manim: Find Mobject Gallery Updates** | Download the latest gallery | |
| **Manim: Cancel Active Job of Current File** | Forget the file's scene, and stop rendering it | |
| **Manim: Clear All Active Jobs** | Do that for every file | |
| **Manim: Show Output Channel** | Show the plugin's log | |
| **Manim: Show Internal Execution Terminal** | Show the terminal of `terminalCommand` | |
| **Manim: Sync Internal Manim Config with Local Executable** | Read the default output folders from your Manim | |
| **Manim: Show Internal Manim Config** | Open those defaults | |

## 🛠 Settings

All keys start with `manim-sideview.`

| Key | Default | Description |
| --- | --- | --- |
| `defaultManimPath` | `manim` | Name or full path of the Manim executable |
| `commandLineArgs` | | Extra Manim arguments. They win over `manim.cfg` |
| `runOnSave` | `false` | Render again when you save a file you rendered before |
| `terminalCommand` | | Command to run after each render |
| `preview` | `true` | Open the preview after a render |
| `previewAutoPlay` | `true` | Play the video when it's ready |
| `previewLooping` | `true` | Loop the video |
| `previewShowProgressOnIdle` | `true` | Keep the progress bar bright when the mouse is elsewhere |
| `previewProgressColor` | `#4fc1ff` | Color of the progress bar |
| `checkeredBackground` | `true` | Show a checkered background behind the preview |
| `focusOutputOnRun` | `true` | Show Manim's output when a render starts |
| `outputToTerminal` | `true` | Write Manim's output to its output channel |

## 🤝 Credits

This is a port of [Manim Sideview](https://github.com/Rickaym/manim-sideview) for VS Code by Rickaym. The snippets come from [Mobject Gallery](https://github.com/kolibril13/mobject-gallery) by kolibril13. Thank you both!

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for everything included and its licenses.

## License

MIT. See [LICENSE](LICENSE).

---

Built with ❤️ by [SoFluffy](https://sofluffy.io).

## Happy Coding 🦊

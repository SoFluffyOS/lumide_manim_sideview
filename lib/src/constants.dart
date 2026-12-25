/// Constants for command IDs, configuration keys, defaults, and assets.
library;

const pluginId = 'lumide_manim_sideview';
const pluginName = 'Manim Sideview';
const manimCategory = 'Manim';

// Command IDs
const cmdRun = 'manim-sideview.run';
const cmdStop = 'manim-sideview.stop';
const cmdRemoveAllJobs = 'manim-sideview.removeAllJobs';
const cmdRemoveCurrentJob = 'manim-sideview.removeCurrentJob';
const cmdRenderLastFrame = 'manim-sideview.renderLastFrame';
const cmdShowMenu = 'manim-sideview.showMenu';
const cmdRenderNewScene = 'manim-sideview.renderNewScene';
const cmdShowMobjectGallery = 'manim-sideview.showMobjectGallery';
const cmdSyncMobjectGallery = 'manim-sideview.syncMobjectGallery';
const cmdUpdateDefaultManimConfig = 'manim-sideview.updateDefaultManimConfig';
const cmdShowOutputChannel = 'manim-sideview.showOutputChannel';
const cmdShowExtensionManimConfig = 'manim-sideview.showExtensionManimConfig';
const cmdShowManimExecTerminal = 'manim-sideview.showManimExecTerminal';

// Toolbar & Status Bar IDs
const toolbarRunId = 'manim-sideview.toolbar.run';
const statusBarJobId = 'manim-sideview.jobStatus';

// Icons, by their names in Lumide
const iconManim = 'film';
const iconRender = 'play';
const iconLastFrame = 'image';
const iconStop = 'square';
const iconSwitchScene = 'repeat';
const iconGallery = 'shapes';
const iconOther = 'pencil';
const iconDone = 'check';
const iconRunning = 'loader';
const iconFailed = 'circle-alert';

// Webview View Types
const playerViewType = 'manim-sideview.player';
const galleryViewType = 'manim-sideview.gallery';

// Configuration Keys
const confDefaultManimPath = 'manim-sideview.defaultManimPath';
const confCommandLineArgs = 'manim-sideview.commandLineArgs';
const confRunOnSave = 'manim-sideview.runOnSave';
const confFocusOutputOnRun = 'manim-sideview.focusOutputOnRun';
const confPreviewShowProgressOnIdle =
    'manim-sideview.previewShowProgressOnIdle';
const confPreviewProgressColor = 'manim-sideview.previewProgressColor';
const confPreviewAutoPlay = 'manim-sideview.previewAutoPlay';
const confPreviewLooping = 'manim-sideview.previewLooping';
const confOutputToTerminal = 'manim-sideview.outputToTerminal';
const confTerminalCommand = 'manim-sideview.terminalCommand';
const confPreview = 'manim-sideview.preview';
const confCheckeredBackground = 'manim-sideview.checkeredBackground';

// Configuration Defaults
const defaultManimPath = 'manim';
const defaultCommandLineArgs = '';
const defaultRunOnSave = false;
const defaultFocusOutputOnRun = true;
const defaultPreviewShowProgressOnIdle = true;
const defaultPreviewProgressColor = '#4fc1ff';
const defaultPreviewAutoPlay = true;
const defaultPreviewLooping = true;
const defaultOutputToTerminal = true;
const defaultTerminalCommand = '';
const defaultPreview = true;
const defaultCheckeredBackground = true;

// Asset Paths (relative to plugin root)
const assetManimCfgJson = 'assets/local/manim.cfg.json';
const assetMobjectsDir = 'assets/mobjects';
const assetMobjectsVersion = 'assets/mobjects/mobject_version.txt';
const assetMobjectsParams = 'assets/mobjects/gallery_parameters.json';

// Remote Mobject Gallery URLs
const mobjectGalleryRootUrl =
    'https://raw.githubusercontent.com/kolibril13/mobject-gallery/main/';
const mobjectGalleryEntryUrl =
    'https://raw.githubusercontent.com/kolibril13/mobject-gallery/main/gallery_config.yaml';

// Manim interactive prompt that indicates scene name was not found
const manimInteractiveChoicePrompt =
    'Choose number corresponding to desired scene/arguments.';

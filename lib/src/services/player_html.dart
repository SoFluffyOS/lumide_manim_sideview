import 'dart:convert';

/// Options for rendering the Manim Sideview player webview HTML.
class PlayerHtmlOptions {
  const PlayerHtmlOptions({
    required this.resourceUrl,
    required this.isImage,
    required this.outputFile,
    required this.sourceFile,
    required this.sceneName,
    required this.autoPlay,
    required this.looping,
    required this.showProgressOnIdle,
    required this.progressColor,
    required this.checkeredBackground,
  });

  final String resourceUrl;
  final bool isImage;
  final String outputFile;
  final String sourceFile;
  final String sceneName;
  final bool autoPlay;
  final bool looping;
  final bool showProgressOnIdle;
  final String progressColor;
  final bool checkeredBackground;
}

/// Sanitizes [color] to prevent CSS/HTML injection in inline styles.
String sanitizeProgressColor(String? color) {
  if (color == null || color.trim().isEmpty) {
    return '#4fc1ff';
  }
  final trimmed = color.trim();
  if (trimmed.contains(';') ||
      trimmed.contains('"') ||
      trimmed.contains("'") ||
      trimmed.contains('<') ||
      trimmed.contains('>')) {
    return '#4fc1ff';
  }
  if (!trimmed.startsWith('#')) {
    return '#4fc1ff';
  }
  return trimmed;
}

/// Builds the self-contained HTML for the Manim Sideview player webview.
String buildPlayerHtml(PlayerHtmlOptions options) {
  const esc = HtmlEscape();
  final videoUrl = options.isImage ? '' : esc.convert(options.resourceUrl);
  final imageUrl = options.isImage ? esc.convert(options.resourceUrl) : '';
  final videoHidden = options.isImage ? 'hidden' : '';
  final imageHidden = options.isImage ? '' : 'hidden';
  final bgClass = options.checkeredBackground ? 'checkered-bg' : '';
  final idleClass = options.showProgressOnIdle ? '' : 'hidden-controls';
  final progressColor = sanitizeProgressColor(options.progressColor);
  final loopAttr = options.looping ? 'loop' : '';

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Manim Sideview</title>
  <style>
    :root {
      --bg-color: #1e1e1e;
      --fg-color: #cccccc;
      --muted-fg: #8c8c8c;
      --border-color: #333333;
      --panel-bg: #252526;
      --accent-color: $progressColor;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 12px;
      background: var(--bg-color);
      color: var(--fg-color);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      font-size: 13px;
      user-select: none;
    }
    .media-container {
      position: relative;
      width: 100%;
      border-radius: 6px;
      overflow: hidden;
      background: #111;
      border: 1px solid var(--border-color);
    }
    .checkered-bg {
      background-image:
        linear-gradient(45deg, #1b1b1b 25%, transparent 25%),
        linear-gradient(-45deg, #1b1b1b 25%, transparent 25%),
        linear-gradient(45deg, transparent 75%, #1b1b1b 75%),
        linear-gradient(-45deg, transparent 75%, #1b1b1b 75%);
      background-size: 20px 20px;
      background-position: 0 0, 0 10px, 10px -10px, -10px 0;
      background-color: #141414;
    }
    .media-player {
      display: flex;
      justify-content: center;
      align-items: center;
      width: 100%;
      min-height: 180px;
    }
    .media-player[hidden] { display: none; }
    video, img {
      max-width: 100%;
      max-height: 70vh;
      display: block;
      outline: none;
    }
    .controls-container {
      position: relative;
      background: rgba(20, 20, 22, 0.92);
      border-top: 1px solid var(--border-color);
      padding: 6px 10px 8px;
    }
    .progress-bar {
      position: relative;
      height: 6px;
      width: 100%;
      cursor: pointer;
      margin-bottom: 8px;
      border-radius: 3px;
      background: rgba(255, 255, 255, 0.14);
      overflow: hidden;
      transition: opacity 0.2s ease, height 0.15s ease;
    }
    .progress-bar:hover { height: 8px; }
    .progress-bar.hidden-controls { opacity: 0.2; }
    .media-container:hover .progress-bar.hidden-controls { opacity: 1; }
    .color-fill {
      height: 100%;
      width: 0%;
      background-color: var(--accent-color);
      border-radius: 3px;
      pointer-events: none;
    }
    .controls {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 8px;
    }
    .controls-left, .controls-right {
      display: flex;
      align-items: center;
      gap: 6px;
    }
    .control-button {
      background: transparent;
      border: none;
      color: var(--fg-color);
      cursor: pointer;
      padding: 4px 6px;
      border-radius: 4px;
      display: inline-flex;
      align-items: center;
      justify-content: center;
      font-size: 12px;
    }
    .control-button:hover { background: rgba(255, 255, 255, 0.1); color: #fff; }
    .control-button.active { color: var(--accent-color); }
    .volume-container {
      display: flex;
      align-items: center;
      gap: 4px;
    }
    #volume-slider {
      width: 60px;
      accent-color: var(--accent-color);
      cursor: pointer;
    }
    #time-display {
      font-variant-numeric: tabular-nums;
      font-size: 11px;
      color: var(--muted-fg);
      margin-left: 4px;
    }
    .playback-speed-container {
      position: relative;
    }
    .speed-options {
      display: none;
      position: absolute;
      bottom: 100%;
      right: 0;
      margin: 0 0 6px 0;
      padding: 4px 0;
      list-style: none;
      background: var(--panel-bg);
      border: 1px solid var(--border-color);
      border-radius: 6px;
      z-index: 20;
      min-width: 64px;
    }
    .speed-options.open { display: block; }
    .speed-options li {
      padding: 4px 10px;
      cursor: pointer;
      font-size: 12px;
    }
    .speed-options li:hover, .speed-options li.active {
      background: rgba(255, 255, 255, 0.1);
      color: #fff;
    }
    .info-section {
      margin-top: 12px;
      padding: 10px 12px;
      background: var(--panel-bg);
      border: 1px solid var(--border-color);
      border-radius: 6px;
    }
    .module-header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      margin-bottom: 6px;
    }
    .module-name {
      font-weight: 600;
      font-size: 14px;
      color: #fff;
    }
    .details-summary {
      cursor: pointer;
      color: var(--muted-fg);
      font-size: 12px;
      outline: none;
    }
    .details-content {
      margin-top: 8px;
      display: flex;
      flex-direction: column;
      gap: 6px;
    }
    .info-line {
      display: flex;
      align-items: baseline;
      gap: 6px;
      font-size: 12px;
      word-break: break-all;
    }
    .info-label { color: var(--muted-fg); flex-shrink: 0; }
    .file-path {
      color: var(--accent-color);
      cursor: pointer;
      text-decoration: underline;
    }
  </style>
</head>
<body>
  <div class="media-container $bgClass">
    <div $videoHidden id="video-media-player" class="media-player">
      <video $loopAttr id="video-preview" src="$videoUrl" tabindex="0"></video>
    </div>
    <div $imageHidden id="image-media-player" class="media-player">
      <img src="$imageUrl" id="image-preview" alt="Rendered Manim Scene" />
    </div>

    <div class="controls-container" id="controls-bar">
      <div class="progress-bar $idleClass" id="progress-bar">
        <div class="color-fill" id="progress-fill"></div>
      </div>
      <div class="controls">
        <div class="controls-left">
          <button class="control-button" id="play-pause-button" title="Play/Pause (Space)">
            <svg id="play-icon" width="14" height="14" viewBox="0 0 32 32"><path fill="currentColor" d="M7 28a1 1 0 0 1-1-1V5a1 1 0 0 1 1.482-.876l20 11a1 1 0 0 1 0 1.752l-20 11A1 1 0 0 1 7 28"/></svg>
            <svg id="pause-icon" width="14" height="14" viewBox="0 0 32 32" style="display:none"><path fill="currentColor" d="M12 28a1 1 0 0 1-1-1V5a1 1 0 0 1 2 0v22a1 1 0 0 1-1 1m8 0a1 1 0 0 1-1-1V5a1 1 0 0 1 2 0v22a1 1 0 0 1-1 1"/></svg>
          </button>
          <div class="volume-container">
            <button class="control-button" id="volume-button" title="Mute (M)">
              <svg id="volume-high-icon" width="14" height="14" viewBox="0 0 32 32"><path fill="currentColor" d="M19.733 4.067a1.44 1.44 0 0 0-2.033.016L10.3 11.44H4.8a1.44 1.44 0 0 0-1.44 1.44v6.24a1.44 1.44 0 0 0 1.44 1.44H10.3l7.4 7.357a1.44 1.44 0 0 0 2.033.017a1.42 1.42 0 0 0 .575-1.2V5.267a1.42 1.42 0 0 0-.575-1.2"/></svg>
              <svg id="volume-muted-icon" width="14" height="14" viewBox="0 0 32 32" style="display:none"><path fill="currentColor" d="M19.733 4.067a1.44 1.44 0 0 0-2.033.016L10.3 11.44H4.8a1.44 1.44 0 0 0-1.44 1.44v6.24a1.44 1.44 0 0 0 1.44 1.44H10.3l7.4 7.357a1.44 1.44 0 0 0 2.033.017a1.42 1.42 0 0 0 .575-1.2V5.267a1.42 1.42 0 0 0-.575-1.2m8.823 6.11l-2.036 2.037l2.037 2.036a1.44 1.44 0 1 1-2.037 2.037l-2.036-2.037l-2.037 2.037a1.44 1.44 0 0 1-2.037-2.037l2.037-2.036l-2.037-2.036a1.44 1.44 0 0 1 2.037-2.037l2.037 2.037l2.036-2.037a1.44 1.44 0 1 1 2.037 2.037"/></svg>
            </button>
            <input type="range" id="volume-slider" min="0" max="1" step="0.01" value="1" title="Volume" />
          </div>
          <span id="time-display">0:00 / 0:00</span>
        </div>
        <div class="controls-right">
          <button class="control-button" id="render-button" title="Render a New Scene">
            <svg width="14" height="14" viewBox="0 0 32 32"><path fill="currentColor" d="M8.707 3.293a1 1 0 0 1 0 1.414L5.414 8H17.5C23.299 8 28 12.701 28 18.5S23.299 29 17.5 29S7 24.299 7 18.5a1 1 0 1 1 2 0a8.5 8.5 0 1 0 8.5-8.5H5.414l3.293 3.293a1 1 0 1 1-1.414 1.414l-5-5a1 1 0 0 1 0-1.414l5-5a1 1 0 0 1 1.414 0"/></svg>
          </button>
          <button class="control-button" id="pip-button" title="Picture in Picture">PiP</button>
          <button class="control-button" id="loop-button" title="Loop (L)">Loop</button>
          <div class="playback-speed-container">
            <button class="control-button" id="speed-button" title="Playback Speed">1x</button>
            <ul class="speed-options" id="speed-options-list">
              <li data-value="0.5">0.5x</li>
              <li data-value="0.75">0.75x</li>
              <li data-value="1" class="active">1x</li>
              <li data-value="1.5">1.5x</li>
              <li data-value="2">2x</li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  </div>

  <section class="info-section">
    <div class="module-header">
      <span id="module-name" class="module-name">${esc.convert(options.sceneName)}</span>
    </div>
    <details class="file-details" open>
      <summary class="details-summary">File Information</summary>
      <div class="details-content">
        <div class="info-line">
          <span class="info-label">Output:</span>
          <span id="output-file" class="info-value">${esc.convert(options.outputFile)}</span>
        </div>
        <div class="info-line">
          <span class="info-label">Source:</span>
          <span id="source-file" class="info-value file-path" title="Click to open file">${esc.convert(options.sourceFile)}</span>
        </div>
      </div>
    </details>
  </section>

  <script>
    (function () {
      const video = document.getElementById('video-preview');
      const image = document.getElementById('image-preview');
      const videoPlayer = document.getElementById('video-media-player');
      const imagePlayer = document.getElementById('image-media-player');
      const controlsBar = document.getElementById('controls-bar');
      const playPauseBtn = document.getElementById('play-pause-button');
      const playIcon = document.getElementById('play-icon');
      const pauseIcon = document.getElementById('pause-icon');
      const volumeBtn = document.getElementById('volume-button');
      const volumeHighIcon = document.getElementById('volume-high-icon');
      const volumeMutedIcon = document.getElementById('volume-muted-icon');
      const volumeSlider = document.getElementById('volume-slider');
      const timeDisplay = document.getElementById('time-display');
      const progressBar = document.getElementById('progress-bar');
      const progressFill = document.getElementById('progress-fill');
      const loopBtn = document.getElementById('loop-button');
      const pipBtn = document.getElementById('pip-button');
      const speedBtn = document.getElementById('speed-button');
      const speedList = document.getElementById('speed-options-list');
      const renderBtn = document.getElementById('render-button');
      const moduleNameEl = document.getElementById('module-name');
      const outputFileEl = document.getElementById('output-file');
      const sourceFileEl = document.getElementById('source-file');

      function postToPlugin(payload) {
        if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
          window.flutter_inappwebview.callHandler('postMessage', JSON.stringify(payload));
        }
      }

      function formatTime(secs) {
        if (!isFinite(secs) || secs < 0) return '0:00';
        const m = Math.floor(secs / 60);
        const s = Math.floor(secs % 60);
        return m + ':' + (s < 10 ? '0' : '') + s;
      }

      function syncPlayIcons() {
        const paused = video.paused;
        playIcon.style.display = paused ? '' : 'none';
        pauseIcon.style.display = paused ? 'none' : '';
      }

      function syncVolumeIcons() {
        const muted = video.muted || video.volume === 0;
        volumeHighIcon.style.display = muted ? 'none' : '';
        volumeMutedIcon.style.display = muted ? '' : 'none';
      }

      function syncLoopState() {
        loopBtn.classList.toggle('active', video.loop);
      }

      // Sound first; a webview that does not allow it still plays muted.
      function autoPlay() {
        video.play().catch(() => {
          video.muted = true;
          syncVolumeIcons();
          video.play().catch(() => {});
        });
      }

      function reportBrokenMedia(element) {
        if (!element.getAttribute('src')) return;
        postToPlugin({
          command: 'errorMessage',
          text: 'The preview could not open ' + outputFileEl.textContent
        });
      }

      video.addEventListener('error', () => reportBrokenMedia(video));
      image.addEventListener('error', () => reportBrokenMedia(image));

      function togglePlay() {
        if (videoPlayer.hasAttribute('hidden')) return;
        if (video.paused) {
          video.play().catch(() => {});
        } else {
          video.pause();
        }
      }

      playPauseBtn.addEventListener('click', togglePlay);
      video.addEventListener('click', togglePlay);
      video.addEventListener('play', syncPlayIcons);
      video.addEventListener('pause', syncPlayIcons);
      video.addEventListener('ended', syncPlayIcons);

      video.addEventListener('timeupdate', () => {
        const dur = video.duration || 0;
        const cur = video.currentTime || 0;
        const pct = dur > 0 ? (cur / dur) * 100 : 0;
        progressFill.style.width = pct + '%';
        timeDisplay.textContent = formatTime(cur) + ' / ' + formatTime(dur);
      });

      video.addEventListener('loadedmetadata', () => {
        timeDisplay.textContent = '0:00 / ' + formatTime(video.duration || 0);
      });

      progressBar.addEventListener('click', (e) => {
        const rect = progressBar.getBoundingClientRect();
        const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
        if (isFinite(video.duration)) {
          video.currentTime = ratio * video.duration;
        }
      });

      volumeBtn.addEventListener('click', () => {
        video.muted = !video.muted;
        syncVolumeIcons();
      });

      volumeSlider.addEventListener('input', () => {
        video.volume = parseFloat(volumeSlider.value);
        video.muted = video.volume === 0;
        syncVolumeIcons();
      });

      loopBtn.addEventListener('click', () => {
        video.loop = !video.loop;
        syncLoopState();
      });

      pipBtn.addEventListener('click', async () => {
        if (document.pictureInPictureElement) {
          await document.exitPictureInPicture().catch(() => {});
        } else if (video.requestPictureInPicture) {
          await video.requestPictureInPicture().catch(() => {});
        }
      });

      speedBtn.addEventListener('click', () => {
        speedList.classList.toggle('open');
      });

      speedList.addEventListener('click', (e) => {
        const li = e.target.closest('li[data-value]');
        if (!li) return;
        const val = parseFloat(li.dataset.value);
        video.playbackRate = val;
        // Kept when the next render is loaded.
        video.defaultPlaybackRate = val;
        speedBtn.textContent = val + 'x';
        speedList.querySelectorAll('li').forEach((el) => el.classList.remove('active'));
        li.classList.add('active');
        speedList.classList.remove('open');
      });

      renderBtn.addEventListener('click', () => {
        postToPlugin({
          command: 'executeSelfCommand',
          name: 'renderNewScene',
          args: [sourceFileEl.textContent]
        });
      });

      sourceFileEl.addEventListener('click', () => {
        postToPlugin({
          command: 'openSource',
          path: sourceFileEl.textContent
        });
      });

      document.addEventListener('keydown', (e) => {
        if (e.code === 'Space') {
          e.preventDefault();
          togglePlay();
        } else if (e.key === 'm' || e.key === 'M') {
          video.muted = !video.muted;
          syncVolumeIcons();
        } else if (e.key === 'l' || e.key === 'L') {
          video.loop = !video.loop;
          syncLoopState();
        }
      });

      window.addEventListener('message', (event) => {
        let msg = event.data;
        if (typeof msg === 'string') {
          try { msg = JSON.parse(msg); } catch (_) { return; }
        }
        if (!msg || msg.command !== 'reload') return;

        moduleNameEl.textContent = msg.moduleName || '';
        outputFileEl.textContent = msg.outputFile || '';
        sourceFileEl.textContent = msg.sourceFile || '';

        if (msg.isImage) {
          video.pause();
          videoPlayer.setAttribute('hidden', '');
          imagePlayer.removeAttribute('hidden');
          controlsBar.style.display = 'none';
          image.src = msg.resource;
        } else {
          imagePlayer.setAttribute('hidden', '');
          videoPlayer.removeAttribute('hidden');
          controlsBar.style.display = '';
          video.src = msg.resource;
          video.load();
          if (msg.autoPlay !== false) {
            autoPlay();
          }
        }
      });

      if (${options.isImage}) {
        controlsBar.style.display = 'none';
      } else if (${options.autoPlay}) {
        autoPlay();
      }
      syncPlayIcons();
      syncVolumeIcons();
      syncLoopState();
    })();
  </script>
</body>
</html>''';
}

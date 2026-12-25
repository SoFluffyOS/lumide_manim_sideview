import 'dart:convert';

import 'package:lumide_manim_sideview/src/models/models.dart';

/// Builds the self-contained HTML for the Mobject Gallery webview.
String buildGalleryHtml({
  required Map<String, List<GalleryEntry>> sections,
  required String mobjectsBaseUrl,
  required String version,
}) {
  const esc = HtmlEscape();
  final bodyBuffer = StringBuffer();

  for (final section in sections.entries) {
    bodyBuffer.writeln('<section class="gallery-section">');
    bodyBuffer.writeln('<h2>${esc.convert(section.key)}</h2>');
    bodyBuffer.writeln('<div class="gallery-grid">');
    for (final entry in section.value) {
      final imgUrl = esc.convert('$mobjectsBaseUrl/${entry.imagePath}');
      final codeAttr = esc.convert(entry.code);
      bodyBuffer.writeln(
        '<button class="image-button" type="button" data-code="$codeAttr" '
        'title="Click to insert snippet">'
        '<img src="$imgUrl" loading="lazy" alt="Mobject snippet" />'
        '</button>',
      );
    }
    bodyBuffer.writeln('</div></section>');
  }

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Mobject Gallery</title>
  <style>
    :root {
      --bg: #1e1e1e;
      --fg: #d4d4d4;
      --card-bg: #252526;
      --border: #333333;
      --accent: #4fc1ff;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 12px 14px 28px;
      background: var(--bg);
      color: var(--fg);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      font-size: 13px;
    }
    .toolbar {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      justify-content: space-between;
      gap: 8px;
      padding-bottom: 10px;
      margin-bottom: 12px;
      border-bottom: 1px solid var(--border);
      position: sticky;
      top: 0;
      background: var(--bg);
      z-index: 10;
    }
    .toolbar-actions {
      display: flex;
      align-items: center;
      gap: 6px;
    }
    .version-badge {
      font-size: 11px;
      color: #9e9e9e;
    }
    .btn {
      background: var(--card-bg);
      color: var(--fg);
      border: 1px solid var(--border);
      border-radius: 4px;
      padding: 4px 8px;
      cursor: pointer;
      font-size: 12px;
    }
    .btn:hover { border-color: var(--accent); color: #fff; }
    .search-input {
      flex: 1;
      min-width: 140px;
      background: var(--card-bg);
      color: var(--fg);
      border: 1px solid var(--border);
      border-radius: 4px;
      padding: 5px 8px;
      font-size: 12px;
      outline: none;
    }
    .search-input:focus { border-color: var(--accent); }
    h2 {
      font-size: 14px;
      font-weight: 600;
      margin: 16px 0 8px;
      color: #fff;
    }
    .gallery-grid {
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(110px, 1fr));
      gap: 8px;
    }
    .image-button {
      background: #000;
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 4px;
      cursor: pointer;
      display: flex;
      align-items: center;
      justify-content: center;
      transition: border-color 0.15s ease, transform 0.1s ease;
    }
    .image-button:hover {
      border-color: var(--accent);
      transform: translateY(-1px);
    }
    .image-button img {
      max-width: 100%;
      height: auto;
      display: block;
      border-radius: 4px;
    }
    .image-button.hidden { display: none; }
  </style>
</head>
<body>
  <div class="toolbar">
    <input id="search" class="search-input" type="search" placeholder="Filter snippets..." />
    <div class="toolbar-actions">
      <span class="version-badge">${esc.convert(version.trim())}</span>
      <button class="btn" id="btn-update" type="button">Check Updates</button>
      <button class="btn" id="btn-redownload" type="button">Re-download</button>
    </div>
  </div>
  $bodyBuffer
  <script>
    (function () {
      function postToPlugin(payload) {
        if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
          window.flutter_inappwebview.callHandler('postMessage', JSON.stringify(payload));
        }
      }

      document.addEventListener('click', (e) => {
        const card = e.target.closest('.image-button');
        if (card) {
          postToPlugin({ command: 'insert', code: card.dataset.code || '' });
          return;
        }
      });

      document.getElementById('btn-update').addEventListener('click', () => {
        postToPlugin({ command: 'update' });
      });

      document.getElementById('btn-redownload').addEventListener('click', () => {
        postToPlugin({ command: 'download-again' });
      });

      const searchEl = document.getElementById('search');
      searchEl.addEventListener('input', () => {
        const q = searchEl.value.trim().toLowerCase();
        document.querySelectorAll('.image-button').forEach((btn) => {
          const code = (btn.dataset.code || '').toLowerCase();
          btn.classList.toggle('hidden', q !== '' && !code.includes(q));
        });
      });
    })();
  </script>
</body>
</html>''';
}

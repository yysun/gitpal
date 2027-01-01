# File viewer previews

## Summary

Markdown opens in Preview with Text available for the source. GitPal displays local PNG, JPEG and WebP images in Markdown and as standalone files. When an image changes size, the viewer keeps the same paragraph in view. The README now uses a screenshot of GitPal inspecting its own history.

Open in browser serves local HTML through a temporary loopback server. The default browser runs the page. The server closes after 15 minutes without a successful request, when another page opens, when the repository reloads or when GitPal exits.

## Verification

- On Windows with Node.js 26.15.1, all five tests in `test/preview.test.mjs` passed. Headless Chrome loaded parent-relative JavaScript, root-relative CSS and JSON. A shortened timeout verified timer renewal and automatic shutdown.
- Godot 4.8 passed the headless live repository scenarios for refresh, file navigation and previews. The preview scenario covered switching views, formatted text around an image in a table, replacing and deleting the README image, restoring it, damaged files and server shutdown.
- Visually checked the rendered README and standalone screenshot in GitPal. The automated browser button check intercepted the URL. The operating system's default browser handoff and macOS remain unverified.
- These were focused checks. The full test suite and a formal verification review did not run.

## Notes

Markdown uses `markdown-it` and Godot rich text. The reader checks image dimensions with `image-size` before decoding. Remote, staged and historical Markdown images use descriptions. Only open trusted HTML pages. The [README](../../../../../README.md) describes the asset boundaries and preview limits.

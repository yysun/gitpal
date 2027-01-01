# File viewer previews

## Summary

Markdown opens in Preview with Text available for the source. GitPal displays local PNG, JPEG and WebP images in Markdown and as standalone files. When an image changes size, the viewer keeps the same paragraph in view. The README now uses a screenshot of GitPal inspecting its own history.

Markdown diffs offer Preview directly from Changes. The external-link icon opens Markdown or HTML in the default browser while keeping the current view in GitPal. Browser previews render Markdown as styled HTML. Staged and committed Markdown include referenced images from the same index or commit, even when the working copy is missing.

The temporary loopback server closes after 15 minutes without a successful request, when another page opens, when the repository reloads or when GitPal exits.

## Verification

- On Windows with Node.js 26.15.1, all 14 tests in `test/preview.test.mjs` and `test/repository.test.mjs` passed with headless Chrome enabled. Coverage included Markdown rendering and reload, HTML assets, Git reads, path restrictions and idle shutdown with a shortened timeout.
- Godot 4.8 passed the headless live repository scenarios for refresh, file navigation and previews before the browser follow-up. The expanded preview scenario passed afterward. It opened a Markdown diff from Changes, switched views and decoded images over HTTP for working-tree, staged and committed versions. The staged and committed checks ran with the working-tree image deleted.
- Visually checked the README, standalone image, Diff header icon and tooltip in GitPal. Headless Chrome showed the screenshot in both the local and committed README. Both image responses matched `docs/gitpal.png` byte for byte.
- The automated browser button check intercepted the URL. The operating system's default browser handoff and macOS remain unverified.
- These were focused checks. The full test suite and a formal verification review did not run.

## Notes

Markdown uses `markdown-it` and Godot rich text. The reader checks image dimensions with `image-size` before decoding. The in-app preview uses descriptions for remote, staged and historical Markdown images. Browser snapshots capture up to 8 MiB of referenced Git images. Only open trusted HTML pages. The [README](../../../../../README.md) describes the asset boundaries and preview limits.

# VS Code theme discovery

Base b4b9ec68a6f749a6bec0b5b1fc6608da5bad84c5. Preserve the existing saved format and user choices. No one-way change.

## Phased Tasks

### 1. Discover local palettes

- [x] Probe installed Windows manifests and inherited palettes with the phase 4 reader. Require readable labels and both Modern palettes before UI work.
- [x] Add discovery to the Node reader and theme modules. Scan Windows user and system installs including versioned folders, macOS Applications and user Applications bundles and both platforms' user extensions, honoring a local VSCODE_EXTENSIONS override. Resolve manifest labels, bound reads, reject escapes and links, isolate invalid entries and handle duplicates. Use test/theme.test.mjs or dedicated Node fixtures for both layouts, malformed and unsafe files, versions and empty results.

### 2. Pick and preview

- [x] Add asynchronous discovery independent of the modal worker in app/workspace.gd and a focused menu control. Show searchable scrolling swatches. Keep preview separate from saved state and reuse palette application. Guard dismiss, restart, failed saves, refresh and manual import. Add headless Godot coverage and update docs/theme-mapping.md.
- [x] Run focused Node and Godot theme, session and navigation checks plus test-vscode-theme-discovery.md. Inspect rendered UI at normal and minimum size on Windows. Validate macOS layout via fixtures.

08cd081 passed six focused Node checks. Installed Windows manifests yielded 19 readable themes including inherited Dark Modern and Light Modern. Simulated both Windows and macOS standard paths and custom extensions.

28284a2 passed all eight focused Node and headless Godot tests. The first render exposed mixed preview and picker colors. Keeping the saved menu theme fixed restored heading contrast. The final Windows scan showed all 19 contributions, including a sparse high contrast palette.

Windows Godot 4.8 passed standalone session, theme mapping, engine and workspace tests plus 5,076 navigation checks each at normal and doubled density. Rendered the installed picker at 1280×800 and 560×360 (510×315 dialog), scrolled to the final row, filtered Modern, previewed Light Modern and restored Original via Escape. Headless interaction coverage included rapid reopen, active diff selection and draft, cancel, outside click, manual selection cancellation, failed save, filter then click, preference reload without extension, reset and missing reader. The macOS tests used directories on Windows, without native macOS execution.

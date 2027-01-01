# Settings window

Base b322b4e3c12e74a9490527621db70dcfb79c4ba6. No migrations, new dependencies or one-way changes. User expanded scope to all GitPal settings including background images.

## Phased Tasks

### 1. Project a settings surface

- [x] Probe the existing orbit projection and rendered viewport with a camera-relative tilted plane at normal and minimum sizes. Require accurate pointer round trips and visibility in front of the workspace before integration.
- [x] Implement app/settings_window.gd and connect app/workspace.gd. Keep settings on a camera-relative SubViewport quad separate from ordinary dialogs. Use active palette styles, a stable navigation column and responsive body, route pointer, keyboard, scroll and dismissal exclusively to visible settings. Keep existing actions and appearance controls, including live preview, discoverability, font size and reduced motion. Handle viewport teardown, focus, resize and stale requests.

### 2. Configure the workspace

Serialize image selection with the existing visible modal reader. Keep background and motion saves independent so changing one cannot overwrite the other from a stale window. Validate dimensions and size on restore.

- [x] Add a background page with Earth, Alpine, solid and local image choices, plus global reduced motion. Use the existing bounded image preview reader for PNG, JPEG and WebP. Store the selected image data locally for restart with a replace-on-success preference independent of themes and folder sessions. Apply changes only after successful saves and keep invalid settings recoverable. Wire app/main.gd, workspace and bin/reader.mjs. Preserve existing command and settings access, including shortcuts, reminders and auto-fetch.

### 3. Verify workflows

- [x] Inline all three shortcut destinations on the Workspace page per user clarification. Update the existing README instructions and test/live.gd shortcuts flow. Keep action handlers and availability unchanged.
- [x] Remove swatches in app/theme_picker.gd per user request, update guide and test text-only rows and active indication.

- [x] Update design-dependent tests for projected positions and button discovery. Add focused settings interactions, image bounds and persistence tests and update docs/theme-mapping.md. Verify with Godot at normal, minimum and doubled density and check imported and default colors.
- [x] Run npm test with GITPAL_TEST_ENGINE after redesign, standalone session, theme, navigation and idle checks plus test-settings-window.md. Inspect any failures and retry in isolation where appropriate.

Windows Godot 4.8 hidden probe at 1280×800 and 560×360 showed the foreground viewport and mapped the sampled pixel (255,155) exactly through the tilted quad at both sizes.

1410e75 passed headless settings interactions, cross-window persistence, image error handling, theme import and session tests. The Windows rendered Workspace lists all three destinations. Full suite and doubled density pending.

2a0f485 passed ten focused settings and theme tests. Text-only results retain their saved indicator while a different row previews.

Final verification on Windows with Godot 4.8. Full npm test rerun passed all 75 with zero skips. During the first run the refresh case hit its 60 s timeout and the separate idle focus probe failed. Both passed separately with unchanged assertions and limits. The rerun included live shortcuts and refresh (58.7 s). Session, mapping, engine, workspace, two navigation runs (5,076 checks each), and idle passed. Rendered at 1280×800, 560×360 and 1600×1100 with doubled density. Verified the active checkmark, installed themes, all shortcut rows, projected Background tab, font, preview, and default and light colors. Key injection filtered Dark Modern without moving the workspace, and changing pages restored Original. Headless scenarios used temporary preferences and native picker callbacks, including a two-window restore in both write orders. No native macOS run.

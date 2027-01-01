# Theme engine

Base ca17b152c4b14bb134e3ebadefdf351a088387c6. Optional versioned user-data JSON stores only the active selection and normalized known color strings, independently of session data. Replace via unique sibling temporary file. Restore before workspace setup. No migration or one-way change. Existing unrelated docs and import drafts stay separate.

## Phased Tasks

Godot 4.8 exposes no arbitrary RichTextLabel selection setter. A headless probe preserved selected text while updating a static RichTextEffect and default color in place. Use a non-animated inline effect for links and quotes, disable its continuous processing, and verify selection and original appearance without rebuilding Markdown on switches.

### 1. Resolve and remember themes

- [x] Add app/theme_engine.gd. Build isolated palettes from design_tokens and vscode_theme. Keep exact Original, a light base, dark fallbacks, alpha-aware surface composition, readable text and picker borders, distinct accents and consistent graph and diff aggregates.
- [x] Save validated named choices, restore defensively and reset. Exercise representative inputs, failure paths and an actual replacement in test/theme_engine.gd headless before UI integration. Stop integration if defaults change or failed saves affect state.

### 2. Apply without replacing the workspace

- [x] Restore in main.gd, add selection and reset in workspace.gd. Use active colors in panel.gd, history_menu.gd and commit.gd. Restyle existing controls, highlights and markup while retaining data, selection and reading position. Probe RichTextLabel selection restoration before rebuilding markup. Close stale popups.
- [x] Document engine behavior in docs/theme-mapping.md. Exercise test-theme-engine.md, focused headless mapping, workspace and session tests, and rendered original/light comparisons. Defer full suite until all phases finish.

6df73e4 passed the headless preference and resolution probe. 27c3857 passed focused workspace and session tests and restored 13 unchanged reference renders. ac81ce9 passed the selected-row contrast regression and minimum-window check. Both themes matched their cold-start zoomed preview after switching and reset.
56d64aa passed actual Tree hover/selection contrast checks and final renders. d24e898 passed the engine and workspace tests with malformed version cases and clean logs.

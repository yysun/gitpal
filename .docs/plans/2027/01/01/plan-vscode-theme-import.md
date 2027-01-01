# VS Code theme import

Phase 4 base 5f7dfb7206e90da017c9198aa1c6e8031b7a93a9. Earlier drafts predate phases 1–3. Reuse the current engine and reader. No migration, new dependencies or one-way change. Exclude unrelated concurrent work.

## Phased Tasks

### 1. Read safe theme data

- [x] Add bin/theme.mjs and a theme action in bin/reader.mjs. Parse UTF-8 JSONC with string-safe comments and trailing commas. Limit to eight regular local JSON/JSONC files and 2 MiB total. Reject links, escapes and cycles. Merge base first, require usable colors and use a safe fallback title. Test malformed, unsafe and partial inputs in test/theme.test.mjs.
- [x] Probe actual installed Dark Modern and Light Modern before UI integration. Require editor colors from both and correct inheritance.

### 2. Import through the existing theme menu

- [x] Add a native file chooser in app/workspace.gd, reusing modal worker and engine. Avoid repository side effects and stale callbacks. Preserve active choice on cancellation or failure, disambiguate reserved names. Test via headless Godot in test/theme_import.gd with temporary preferences and a real reader.
- [x] Update docs/theme-mapping.md. Run npm test with GITPAL_TEST_ENGINE, standalone headless session and theme checks plus rendered navigation and test-vscode-theme-import.md. Inspect for unrelated failures and retry affected checks in isolation as needed.

635a920 passed all three reader tests and both installed Modern probes. Dark and Light inherited editorIndentGuide.activeBackground1 (#707070 and #939393) with matching editor pairs.

4019f47 passed the real-reader headless import test with both built-in and custom persistence, including error and cancellation paths.

### 3. Remove the built-in Light choice per user feedback

- [x] Remove the named preset in app/theme_engine.gd and app/workspace.gd. Keep fallback colors for sparse light imports. Update the guide and theme tests. Verify a legacy empty Light preference resets, the menu omits Light, imported light colors persist and Original still resets. Repeat the full suite and affected rendering checks on the final implementation.

aabbc42 passed the headless session, mapping, engine, workspace and import tests. Old empty Light settings load Original. An imported light theme named GitPal Original gets the VS Code suffix and survives restart. Both Modern themes rendered with a single built-in reset choice. Navigation passed 5,076 checks at each scale and the idle probe passed.

Final npm test with GITPAL_TEST_ENGINE on Windows and Godot 4.8 passed 69/69 with no skips. ET covered the file dialog callbacks, state retention, safety, persistence and reset. Inspected both installed Modern themes at 1280×800. HUD, graph, branch and worktree menus, Commit, diff and Markdown matched the pre-removal imports byte for byte. The revised menu shows the imported name and only Original, import and cancel. Native OS chrome was not automated.

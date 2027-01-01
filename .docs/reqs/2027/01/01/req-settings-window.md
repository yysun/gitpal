# Settings window

Redesign the ••• menu and its appearance settings together before running the full suite.

- [x] Open one genuine 3D settings surface from •••. Provide clear section navigation, grouped workspace commands and stateful appearance controls for Theme, file viewer font and reduced motion. Reuse GitPal tokens and active theme, including light imports.
- [x] Retain available actions and conditions, hotkey isolation, dismissal, font and motion behavior, live theme discovery, hover rollback, file import and save. Keep underlying work intact. Other dialogs keep their existing presentation.
- [x] Keep settings readable, projected pointer targets accurate and all controls reachable at minimum 560×360 and larger windows, with scrolling and doubled density. Avoid needless motion.
- [x] Verify the redesign visually and run the full suite with Godot enabled after implementation. Update docs/theme-mapping.md as needed.

- [x] Include GitPal configuration in this window. Expose the existing auto-fetch, reminders and shortcut configuration alongside appearance. Add backgrounds with Earth as default, Alpine, solid theme color and local image selection. Remember the chosen background and reduced motion across launches, handle cancel, bad data and failed saves safely. Preserve existing per-folder font and auto-fetch behavior.

- [x] List Desktop, Codex toolbar (current project) and Claude Code under Add GitPal to directly in settings, retaining the existing project requirement for Codex.

- [x] Remove the color images before VS Code theme names. Keep hover preview and the active choice visible.

Scope is GitPal user-facing settings. Existing shortcut actions run only on explicit choice. No superseded documents.

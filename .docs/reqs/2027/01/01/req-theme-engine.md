# Theme engine

Phase 3 makes the centralized colors switchable while preserving the current design.

- [x] Ship GitPal Original as the immutable, always available default using the same palette structure as custom themes. Preserve native appearance except the menu entry.
- [x] Offer Theme in the main menu, show the current name, allow switching to GitPal Light and restoring the default. Apply immediately to panels, pickers, HUD, dialogs, Commit, viewer, Markdown, graph and diff.
- [x] Accept named, resolved VS Code color dictionaries internally. Fill missing colors coherently for light and dark surfaces. Guard primary panel, editor, menu and picker text at 4.5:1 and resting picker edges at 3:1 on non-original themes. Preserve distinct branch and worktree cues.
- [x] Remember the current choice across launches and repositories independently of source files. Missing, corrupt or unsupported preferences fall back to Original. Failed save or invalid selection keeps the prior theme and reports failure.
- [x] Keep open content, viewer zoom, text selection and scroll, graph state, in-progress draft and Git data intact.

No import picker or theme file parsing, live sync, extensions, browser styling or full test suite. No superseded documents or blocking questions. Update docs/theme-mapping.md for the engine boundary.

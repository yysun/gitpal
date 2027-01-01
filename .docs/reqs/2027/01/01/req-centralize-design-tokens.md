# Centralize design tokens

Repeated native colors and component-local styling make the palette easy to change inconsistently. Establish a single static source of truth.

- [x] Give shared colors, typography, radii, state opacity and shadows semantic names. Follow VS Code workbench names where roles match, with GitPal-specific roles for graph, branches, worktrees and projected panels.
- [x] Use the tokens across HUD, dialogs, panels, dropdowns, reminders, Commit, editor, diffs and in-app Markdown. Retain exact color values including alpha, lane order, type measurements and interactive states.
- [x] Preserve rendered appearance and behavior, including the icon-only worktree destination and tooltip. No public, persistence, Git or settings changes.

No import, switching, new theme UI, layout refactor, browser CSS, asset changes or changes to the separate import drafts. No superseded documents, living doc changes or open decisions.

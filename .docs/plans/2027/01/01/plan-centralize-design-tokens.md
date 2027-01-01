# Centralize design tokens

Base 74efd919209a503d297d0eccd077bc27b210e859. Reversible static refactor. Use preload and typed constants rather than runtime lookups. Keep motion, layout, native font resources and engine settings intact.

## Phased Tasks

### 1. Preserve appearance while moving shared styles

- [x] Render baseline fixtures first. Add app/design_tokens.gd with workbench-style identifiers in GDScript convention and separate GitPal roles. Reference it directly in panel.gd, commit.gd, workspace.gd and history_menu.gd. Match measurement and painting sizes.
- [x] Use semantic link and quote markup from bin/preview.mjs and resolve it to the original colors in panel.gd before BBCode rendering. Keep escaping, heading sizes and zoom behavior. Cover formatting in test/preview.test.mjs.
- [x] Check the diff for stray literals and coupling. Run affected Node and headless Godot checks, rendered navigation and the before/after scenarios in test-centralize-design-tokens.md.

Milestone 1d9b741 passed all 14 image comparisons, focused tests and navigation checks. The full suite is deferred until all phases finish at the user's request.

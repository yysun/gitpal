# History picker contrast

Base 4d7864570cf90dacdccb9595d453df67d7f6e3a9. Existing unrelated reminder edits remain separate. Reversible presentation changes only. Keep native Tree selection and projection. Avoid clipping and stale focus after motion.

## Phased Tasks

Milestone c63db33 rendered both menus. Keyboard events reached the Tree but Down left the first row selected. Hover appeared only after notifying the projected viewport of pointer entry. Forward pointer entry and exit and move the native selection explicitly for vertical arrows. Check both through workspace input.

Milestone 4c88b0e passed projected input and live repository checks. Follow-up feedback calls for quieter highlights. Use a thinner, muted accent outline and inspect both menus again.

### 1. Make History controls and panel focus legible

- [x] Apply the proposed palette and type scale to panel.gd and history_menu.gd, distinguish cursor from current and improve menu space within panel bounds.
- [x] Share colors with workspace.gd and soften inactive frames when orbit.gd settles focus, independently of resize.
- [x] Check contrast numerically and run npm test with GITPAL_TEST_ENGINE for headless integration.
- [x] Render and exercise test-history-picker-contrast.md in Godot 4.8 using sample data and existing live switching coverage.

Milestone c2c527a passed rendered hover, selection and dismissal checks with quieter borders.

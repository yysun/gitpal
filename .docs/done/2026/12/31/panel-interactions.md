# Panel interactions

## Summary

Panels can now be rearranged and the view turned freely, as in the old experiments. Commit 9360ee5 and the one that adds this note.

- **Swap.** Dragging a header to another position swaps the two panels live, including size and direction. A position owns both. The Viewer has a narrow layout for the sides.
- **Title click.** Clicking a side panel's title trades its place with the Viewer in the usual order. Clicking the Viewer's title restores that order. A second click of a double-click faces the panel, or returns to the overview if it was already faced.
- **Content.** Opening a file, diff or search result, Jump to HEAD and Back bring the Viewer to the middle.
- **Rotation and motion.** A turned view stays where it is left. Moves glide to rest, wheel scrolling eases and the overview leans toward the pointer.
- **Window.** It opens at up to 1440 × 900 and follows the display scale.

Decided with the user on 2026-12-31. `[1]`, `[2]` and `[3]` still belong to their panels.

## Verification

Direct work: no requirements, plan or VR.

- Navigation: 3,293 checks pass at normal and doubled pixel density. Repository (8) and launcher (5) tests pass, the latter with `TMPDIR` resolved.
- Screenshots showed the swap midway and at rest.
- An independent review of the title click found five defects, all from the second press of a double-click or from content opened mid-action. They are fixed, and the new checks fail without the fixes. The final version was not reviewed again, and 9360ee5 had no independent review.

## Notes

- `test/idle.gd` last passed before the live swap was added. Since then it stops with "Focus did not render" on this Mac, as did 333ee8a at the time. A covered test window is the likely cause, not confirmed.
- Tested with simulated input on macOS. No trackpad or Windows test.
- The panel order is not saved. A title click discards an order made by dragging.
- Left as is: a fast triple-click on a side title can bring the Viewer back, dragging a title while facing a panel can swap it, and facing a panel resets the turned view.
- No swap was found in the old viewer. The live swap follows the merge scene in `gitpal-old/experiments/space`.

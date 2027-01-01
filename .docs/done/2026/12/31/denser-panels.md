# Denser panels

Fill is superseded by [full-width-mode](full-width-mode.md).

## Summary

The overview shows more at once, on a new background. Requested step by step by the user on 2026-12-31.

- **Background.** `app/earth.png`, a picture the user supplied, replaces the mountains.
- **Text.** Regular weight system fonts replace Godot's semibold default. List text is 14 instead of 17 and rows are 24 instead of 32. Side positions draw text 12% smaller, because their angle enlarges it, so it looks the same size as in the middle.
- **Code.** Files, diffs and commit hashes use SF Mono, then Menlo, Cascadia Mono or Consolas. Digits and symbols on uncolored lines were black on the dark background and are now visible.
- **Header.** The bottom bar is gone. Its controls are in the header, with the current view highlighted. Below 900 wide they show only their shortcut keys.
- **Height.** Panels fit the window, from the header to the bottom edge. At 1440 × 900 the overview shows 32 graph rows, up from 18.
- **Focus and fill.** The overview leaves no height to spare, so these enlarge text by about 15% and 25% and show fewer rows.
- **Rotation.** Dragging a panel's list turns the view, as the background does. A header still swaps panels, and open text still selects.

## Verification

Direct work: no requirements, plan, VR or independent review.

- Navigation: 3,310 checks pass headless at normal and doubled pixel density. New ones cover the header at minimum width, pointer positions against the camera's projection, 32 rows, and dragging each list.
- Repository tests with Godot (lane layout and live repositories) pass on the final code. The five launcher tests passed before list dragging was added, which does not touch the launcher.
- Screenshots at 1440 × 900, 1000 × 650 and 560 × 360 showed the overview; focus and fill were checked at 1440 × 900.

## Notes

- Not tested on Windows, with a trackpad, or by hand. `test/idle.gd` was not run, so idle drawing was not measured again.
- The camera uses an off-center frustum to center panels below the header. `Camera3D` ray projection was not relied on for this, so `orbit.gd` maps pointer positions itself.
- Text shrinks with the window. At 1000 × 650 list text is about 9 pixels in the overview.
- A row near the bottom of the overview can need a scroll after focusing. Jump to HEAD and search allow for this.
- `app/alpine.png` is kept at the user's request but nothing uses it. It adds 2.3 MB to the package.
- Rendered navigation tests fail if their window loses focus, because that cancels a camera move. Headless runs avoid this.

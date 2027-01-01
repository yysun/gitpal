# Panning

## Summary

A zoomed History was wider than the window and nothing could bring its cut-off side into view except zooming again with the pointer near it. Changed on 2026-12-31 with the user.

- **Drag.** Cmd+drag on macOS, Ctrl+drag on Windows or middle-drag pans the zoomed panel. Plain and right drags still rotate, and a header still swaps.
- **Keys.** Holding W, A, S or D moves the view, and a tap moves it 40 pixels. R straightens and recenters the faced panel at its usual size and keeps full width. In the overview it resets the overview.
- **Space replaces D** for switching between text and diff, because D now moves right.

Panning changes the anchor that zooming already used. Zoom, rotation and full width therefore stay, a rotation pivots on the spot that was panned to, and the panel stops at its edges. Ctrl+drag is not used on macOS, where Ctrl+click is a right-click.

## Verification

Direct work: no requirements, plan or VR.

- Navigation: 11,616 checks pass headless at normal and doubled pixel density. They cover both drags and all four keys, straight and turned, at full width, moving while rotating, Escape, and a key released after a dialog opened or the window lost focus.
- `npm test`: all 17 tests pass with the Godot engine set, including the lane and live repository checks.
- Not checked: the feel in a real window, a physical trackpad or mouse, and Windows. No independent review.

## Notes

- Nothing moves in the overview, or in a direction where the panel already fits. Files fits across even at the largest zoom in a 1000 pixel wide window.
- The edges are worked out for a straight view, so a strongly rotated panel can still be cut off slightly.
- The speed of 900 pixels per second and the 40 pixel step are first guesses, `PACE` and `STEP` in `app/workspace.gd`.
- Keys go by letter, not position, so W A S D is not a block on an AZERTY keyboard.

# Panning

## Summary

WASD, Ctrl-drag, Cmd-drag and middle-drag share the same camera movement in the overview, on focused panels and at full width. Space switches between text and diff. R resets the view.

A panel that fit the window used to leave no room to pan. The camera now moves up to half the available window on each axis where the panel fits. Where it overflows, the view still stops at the panel edges. Dragging left looks right, like pressing D.

## Verification

- Godot 4.8 on Windows passed 5,050 headless navigation checks at each of two pixel densities, with animation enabled and disabled. Cases included 1 then A and D, 3 then D, full width, all four keys at 2× zoom in History and File, and simulated Ctrl and Command drags.
- The earlier npm test run failed in the Commit recovery scenario. Its deliberately broken Git config caused staging to fail before the expected read failure. The full suite was not rerun after the drag changes.
- Physical mouse and macOS input remain unverified. Check both modifiers on a Mac using the [navigation scenarios](../../../../tests/test-3d-navigation.md).

## Notes

The navigation suite checks drift after one trip through the panels. It scans for neighboring panels once per panel and window size. Each full-width transition still checks focus, alignment and width.

This was direct work. No formal verification review ran.

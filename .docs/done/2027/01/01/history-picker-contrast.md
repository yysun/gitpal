# History picker contrast

## Summary

Raised field and menu contrast, widened menus within panel bounds and distinguished the current checkmark from hover and keyboard selection. The final one-pixel focus line blends 36% accent into the shared border. Inactive panel outlines dim independently of resizing.

## Verification

Godot 4.8 on Windows. The working-tree npm suite passed 58 tests outside the sandbox. The isolated implementation passed 5,076 navigation checks. All five live scenarios passed, with refresh retried alone after the parallel timeout. Rendered both menus again after the final border adjustment. Resting border contrast measured 3.50:1 on fields and 3.87:1 on cards.

At 1280×800, hovering the third row and pressing Down moved focus to the second while keeping the first checked. Escape dismissed both. The 314-unit side slot fit a 286-unit card and double-digit counts, retaining the full branch hint. At 900×1400 the outline updated both ways at constant panel dimensions.

- AR risk: low — local styling and existing Tree interaction. AR review round: 2; reviewer: not applicable. AR passed: no blocking architecture flaws
- SA risk: low — resize-independent focus added to the checks. SA review round: 2; reviewer: reused. SA passed: no blocking scenario gaps
- CR risk: low — scoped diff and live interaction checks. CR review round: 2; reviewer: not applicable. CR fixed: projected hover and keyboard selection; rerun result passed
- VR risk: low — criteria covered by measurements, screenshots and live tests. VR review round: 1; reviewer: not applicable. VR passed: all acceptance criteria complete

## Notes

Implementation commits c63db33, 4c88b0e and c2c527a. Existing reminder edits were excluded. A concurrent working-tree change replaces the search field, so its committed palette change is visible only when that field is present.

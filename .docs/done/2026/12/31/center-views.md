# Center views

## Summary

The center shows one view at a time: History (the graph) or File (the open file). Commits 9dd89a7, a2ee452, 7a83a32 and 9d57ef5.

- **Keys.** 1 Files, 2 History, 3 Changes, 4 File. A hidden view comes in without changing the framing. Pressing its key again faces it.
- **File stays open.** It keeps its place and names its own commit while the graph shows or another commit is selected.
- **Previous and next.** `[`, `]` and header arrows walk the Changes list that the file came from. Files that are committed or added meanwhile are handled.
- **Text and Diff.** `D` or the header switches. Changed files in the working tree now open as a diff. Before, they opened as text and had no diff at all.
- **Back.** Goes to History, or list by list at full width. The stack of opened files is gone.

Decided with the user on 2026-12-31. Moving History to a side and stacking it above Changes were considered and declined. Text and Diff was added during the work.

## Verification

`VR passed: all acceptance criteria complete`

- Navigation: 10,540 checks pass headless at normal and doubled pixel density. Repository, live and launcher tests pass (17 in all). The scenarios in `test-center-views.md` ran through these tests, not by hand.
- Zero frames drawn in two idle seconds with History and with File open.
- Screenshots at 1440 x 900 showed both views, both sides of File and a narrow File. At 560 x 360 they showed the views before the Text and Diff switch was added.
- An independent scenario review before coding found four gaps that would have broken the agreed behavior. Three rounds of independent code review found eight defects, all fixed. The worst: reading a working tree diff could rewrite the Git index.
- Ten diff reads took 36 to 42 ms here.

## Notes

- Not tested by hand, with a trackpad or on Windows. On keyboard layouts without direct `[` and `]` keys, use the arrows.
- Input is ignored during a read. A read slower than 300 ms says so.
- After `git rm --cached` the graph's count includes the file twice, as before, while Changes lists it once. Its diff shows only the deletion.
- `test/repository.test.mjs` runs the live checks in two parts side by side, because one part came close to its time limit.

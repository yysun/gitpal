# Commit in the last panel

## Summary

Three panels, three numbers. A number faces its panel, and pressed again there it switches what the panel shows: 2 History and File, 3 Changes and Commit. The header of each has the name of the other view to click. Keys 4 and 5 and the full-window Source Control view are gone.

- **Commit** is the message, the Commit button and the staged and unstaged files of the former view. Its diffs open in the center as **Staged** or **Unstaged**, with Text and Diff, previous and next like any other file. In the overview, list and diff are side by side.
- **History decides.** Clicking a commit shows Changes, and clicking the uncommitted row shows Commit. Pressing 3 twice still shows either for the working tree. GitPal starts with Changes.
- **Changes** is as it was, as the user asked for on the same day.
- Typing goes to the message until Escape or a click elsewhere.
- Cmd/Ctrl+Enter never commits a list that is out of sight. It faces Commit first, and pressed again it commits.

Asked for by the user on 2026-12-31: 4 does not make sense because files open by a click, and 5 is not needed when 3 holds both views.

## How it works

`app/commit.gd` is a control in the viewport of the last panel, as the text editor is in the center. Pointer events reach it through the same projection, and `take()` passes keys on only while the message or the list has the focus. An open file now has a `side`. That replaced the second diff, its refresh field and its stale-text rules.

## Changed on purpose

- Showing the hidden center view from the overview by key takes two presses, because the first faces the panel. A click in the header takes one and keeps the framing.
- A new file is shown as all additions instead of plain text. Space shows the text.
- Rows have no tooltips, which would appear in the wrong place on a turned panel. The header of the diff has the full path. The message box has no context menu for the same reason.
- Another worktree keeps Commit open, as it keeps the framing.
- Left and Right turn the panels and no longer fold groups. Click a group's title.

## Verification

- `test/source.test.mjs`: 17 helper tests and ten window scenarios driven by pointer and key events through the projection, all passing. The `view` scenario was rewritten for the new layout and covers both number keys, the header names, typing, History deciding what shows, and full width.
- Repository and live tests (12) and launcher tests (5) pass. Navigation: 11,748 checks pass headless at normal and doubled pixel density.
- A rendered window drew no frames in two idle seconds with Commit and a diff open, also with the cursor in the message. Screenshots at 1440 x 900 showed Commit in the overview, faced and at full width, and at 560 x 360 in the overview.
- Independent code review of b21c33c, two rounds. It found no lost data and no diff under a wrong name. Its main findings were a commit from a list that was out of sight and arrow keys in History that moved the Commit list. Both are fixed, as are presses lost or undone while a file was read. The second round called the result fit to merge.
- Two side effects found in that round (a question from Commit that closed when a read ended, and a row that did not open during a read) and a button that stayed lit were fixed afterwards. They have checks in the `quick` scenario, but the reviewer has not seen those last fixes.
- VR has not run. This was direct work without requirements of its own.

## Later the same day

Asked for by the user after delivery:

- The top bar has no view buttons and shows no keys. 0 to 3 and F work as before, and the headers of the panels have their numbers. What remains fits the smallest window, so the separate layout for narrow windows is gone.
- Text in File is 12 instead of 13, and long lines wrap. The place in a file is now kept as a line, because rows depend on the width. Text wraps once for the width that a panel is moving to. Wrapping a 512 KiB file took 110 to 180 ms.

Navigation now has 11,760 checks. These changes had no independent review.

## Notes

- The user typed Chinese in the message box and confirmed that it works. The tests cannot cover input methods.
- In a narrow panel, long folder names are cut at the end, so files of one name in similar folders can look alike until one is opened.
- Not checked on Windows.
- The check on 2027-01-07 stays: if commits are still made elsewhere, remove the write actions and keep the diffs.

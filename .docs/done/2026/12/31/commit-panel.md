# Commit in the last panel

**Open:** an independent code review was still running when this was committed. Its result belongs here.

## Summary

Three panels, three numbers. A number faces its panel, and pressed again there it switches what the panel shows: 2 History and File, 3 Changes and Commit. The header of each has the name of the other view to click. Keys 4 and 5 and the full-window Source Control view are gone.

- **Commit** is the message, the Commit button and the staged and unstaged files of the former view. Its diffs open in the center as **Staged** or **Unstaged**, with Text and Diff, previous and next like any other file. In the overview, list and diff are side by side.
- **History decides.** Clicking a commit shows Changes, and clicking the uncommitted row shows Commit. Pressing 3 twice still shows either for the working tree. GitPal starts with Changes.
- **Changes** is as it was, as the user asked for on the same day.
- Typing goes to the message until Escape or a click elsewhere.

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

- `test/source.test.mjs`: 17 helper tests and nine window scenarios driven by pointer and key events through the projection, all passing. The `view` scenario was rewritten for the new layout and covers both number keys, the header names, typing, History deciding what shows, and full width.
- Repository and live tests (12) and launcher tests (5) pass. Navigation: 11,748 checks pass headless at normal and doubled pixel density.
- A rendered window drew no frames in two idle seconds with Commit and a diff open, also with the cursor in the message. Screenshots at 1440 x 900 showed Commit in the overview, faced and at full width, and at 560 x 360 in the overview.
- VR has not run. This was direct work without requirements of its own.

## Notes

- **Not checked: typing with an input method such as Pinyin.** The engine switches it on for the box, and GitPal corrects where the candidates appear, but that needs a person at the window. If it fails, the way back is the former flat view, opened with 3.
- Not checked on Windows.
- The check on 2027-01-07 stays: if commits are still made elsewhere, remove the write actions and keep the diffs.

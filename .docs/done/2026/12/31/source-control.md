# Source Control view

## Summary

Press 5 to review uncommitted work, stage it and commit it, as in the Git view of VS Code. Merge Changes, Staged Changes and Changes are listed with a message box and a diff. Files, Viewer and Changes are as they were. The view is in `app/commit.gd`, and the Git writes are in `write()` in `bin/repo.mjs`. Branch `source-control`, commits from 961f614 on.

## Verification

- `test/source.test.mjs`: 17 helper tests and six window scenarios driven by pointer and key events. The launcher, repository and navigation suites pass unchanged.
- VS Code's own Git extension and GitPal listed the same files and letters in every group through the same six steps. Idle windows drew no frames. Figures and method are in the [plan](../../../../plans/2026/12/31/plan-source-control.md).
- Independent code review in six rounds and verification in four. They found, among others, commits refused for a file that was deleted and created again, reads that wrote the index, a commit that could take in another program's files, and recorded commits reported as failed.

Verification result, round 4, at 574fb43:

> Criterion 12: complete. 1–11 and 13: complete.
>
> Scenarios not performed: none of the 14 is outstanding. Scenario 14 was done through VS Code's extension API, not by eye side by side. Windows and input methods such as Pinyin remain unchecked, as the plan states.
>
> VR passed: all acceptance criteria complete

After that check, two review remarks were fixed: a test that did not wait for the conflict list, and the text shown when Node cannot start. All suites passed again, the window scenarios six times with three runs in parallel.

## Notes

- The `commit` window scenario failed once in over 30 runs during review, without details, and not since. If it fails again, keep the output.
- A commit on a detached HEAD can still be called failed if another program switches to a branch at the old commit and Git is then killed.
- Not checked: Windows, and typing with an input method such as Pinyin.
- Another program that stages a file in the instant between the check and the start of Git gets it into the commit. The view then names it.
- With `core.commentChar` set to something other than `#`, Git's comment lines appear in the prepared merge message.
- Not included: discard, amend, push, single hunks, continuing a rebase, submodules and nested repositories.
- Merged with the center views, graph labels and panning of `main` on the same day, after the verification above. The key moved from 4 to 5, and the short header starts at 1000 pixels instead of 900. All suites passed on the merged code, and a separate review of the merge found nothing major.
- On 2027-01-07 check whether commits are still made elsewhere. If so, remove the write actions and keep the diffs.
- A later review of state handling fixed six gaps, each with a window test in `overtaken`, `failing` or `close` that fails without its fix: a late diff replacing a newer one, search opening the wrong commit after the history shifted, silent refresh failures, a misleading question when the repository could not be read after staging, a queued commit lost on closing, and a locked window if the write thread cannot start.
- The flags that decide what may run when stay as they are, because none of these gaps came from them conflicting. Reconsider before adding discard, amend or push.

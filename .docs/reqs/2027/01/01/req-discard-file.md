# Discard one file in Commit

Story `discard-file` · 2027-01-01 · Requirements

## Problem and outcome

Someone reviewing agents' work in Commit finds a file whose changes they do not want. They can leave it out of the commit, but to remove the edits they have to leave GitPal. VS Code, the reference for this view, has a discard button there. The user confirmed on 2027-01-01 that they run into this.

Decided by the user the same day: single-file discard, with a confirmation. The safeguards were part of the proposal they accepted: unstaged files only, refuse if the file changed since it was shown, keep a recoverable copy first, and move new files to the system trash.

## Acceptance criteria

- [ ] In Commit, each file under Changes has a discard sign beside +. Group headings, staged files and conflicts have none. The other signs, rows and keys work as before.
- [ ] Pressing it always asks first and names the file and what will happen. Cancel changes nothing.
- [ ] Confirming on an edited file returns it to its staged version, or else its last committed one. Staged changes stay staged. The file leaves Changes, also with Git LFS or another filter. The edited file is in the system Trash (Recycle Bin on Windows) before anything replaces it.
- [ ] Confirming on a new file moves it to the Trash, including one marked with `git add -N`, which also leaves the list. Confirming on a deleted file brings it back.
- [ ] Only the named file is touched, including names with spaces, brackets and accents, and a symbolic link rather than its target.
- [ ] If the file or its staged version changed after the question appeared, or its open text or diff was out of date when the sign was pressed, nothing is discarded and the reason is given.
- [ ] No sequence loses content: if the Trash refuses the file, it stays as it was. If another program writes the file again meanwhile, that version is not overwritten. If Git cannot restore the file afterwards, the message says that the edits are in the Trash. The file is then listed as deleted so the restore can be repeated, unless another program changed its staged version meanwhile. In that case nothing is restored and the message names the version that should have come back.
- [ ] On Windows, a file on a drive without a Recycle Bin is refused, because Windows would delete it permanently.

## Constraints and scope

No new dependency or setting. Restoring runs the repository's own filters (Git LFS, line endings), as staging does.

Not included: discarding a group, everything, staged changes or single hunks; an undo inside GitPal; amend and stash. A user who has turned the Recycle Bin off in Windows, or a file larger than its limit, gets Windows' own behavior, which is permanent deletion.

Supersedes "Not included: discard" in [source-control](../../../2026/12/31/req-source-control.md) for single files. Changes CHANGELOG.md. No blocking questions.

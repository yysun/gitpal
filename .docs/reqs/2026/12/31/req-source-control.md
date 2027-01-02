# Source Control view

Story `source-control` · 2026-12-31 · Requirements

> **Where the view is has changed.** Since the same day it is **Commit**, in the last panel with Changes, and its diffs open in the center. [commit-panel](../../../../done/2026/12/31/commit-panel.md) replaces the first and third criteria under View, the full-window layout and key 5. Staging, Committing and Safety below still hold.

## Problem and outcome

Someone checking a repository in GitPal, often beside coding agents that change it, sees which files changed but not what changed in them, and has to leave for VS Code or a terminal to keep the work. They should be able to review uncommitted work, choose what belongs together and commit it here.

Decided by the user on 2026-12-31: grouped changes, diffs, stage, unstage and commit; "make sure it works like the git changes in VS Code"; "don't change existing changes view, create a new view". Within that scope VS Code is the reference for layout, wording and behavior. This ends the rule that GitPal never writes to a repository.

## Acceptance criteria

View
- [x] **5** or a header button opens Source Control over the window below the header. 0–4, the other view buttons, or Escape leave it with the panels as they were. Files, Viewer and Changes look and behave exactly as before. It is unavailable without an open repository.
- [x] On the left are a message box, a Commit button with the branch it commits to always visible, and Merge Changes, Staged Changes and Changes with counts. Empty groups are absent, groups fold, and a file with staged and unstaged edits is in both. A row shows name, dimmed folder, + or −, and a status letter (M, A, D, T, U for untracked, ! for a conflict).
- [x] Selecting a row by mouse or arrow keys shows its diff at the right: staged against HEAD, or unstaged against the index. A new file shows its text. The diff follows changes made anywhere and keeps its reading position.

Staging
- [x] One press stages or unstages a file, a group or a deletion, including names with spaces, brackets and accents, before the first commit, and with more files than fit on a command line. Only listed files are staged, never an ignored one or a nested repository. A double click never acts on a second file.
- [x] Staging files that still have conflict markers asks first.

Committing
- [x] Cmd/Ctrl+Enter anywhere in the view or the button commits what is staged, with the message as typed (several lines, accents, lines starting with `#`). Pressing it right after + includes that file.
- [x] If the branch, its latest commit, or the set or status of staged files differs from what the view showed when Commit was pressed, apart from files the user had just staged or unstaged there, nothing is staged or committed and the difference is named. That covers changes up to the moment Git starts. If another program stages files or switches branch while hooks run, Git commits them too, and the view then says what the commit contains beyond the list or which branch it is on.
- [x] With nothing staged, Commit offers to stage all changes and commit them. With no changes, conflicts, a rebase in progress, or a cherry-pick or revert that leaves nothing staged it explains and does nothing; a plain commit during a rebase would replace the author. With an empty message it puts the cursor in the box.
- [x] Git's message fills an empty box during a merge, cherry-pick or revert, and unedited text goes when that ends or is replaced. Completing a merge records a merge commit, also when nothing is staged because every conflict was resolved to our side, and without adding unrelated files.
- [x] While typing, keys reach only the box. A refresh, staging or reading a diff loses no typed key and changes neither text, cursor nor focus. A successful commit clears the message. Otherwise it survives a failure, leaving the view and switching repositories, until the window closes.

Safety
- [x] Staging honors clean filters and committing runs hooks, identity and signing, with hooks deciding as they would from a terminal. Launch, browsing, diffs and refreshes run none of them and do not write the index.
- [x] When Git refuses, its explanation is shown. A change that failed is never reported as done, nor one that happened as failed.
- [x] A static window still draws no frames, with the view open or closed.

## Constraints and scope

No new dependency or setting. Git is written to only from a press on a sign, Commit or a confirmation. Writing can run code configured in the repository, as VS Code and a terminal do; the user was told this before choosing the scope.

> Discarding one unstaged file is included since 2027-01-01, see [discard-file](../../../2027/01/01/req-discard-file.md).

Not included: discard, amend, push, pull, single hunks, stashes and branch operations. Known differences from VS Code: the diff is unified, a rename is a deletion and an addition, one file or group is staged at a time, a conflict where one side deleted the file stages what is on disk without asking which to keep, a rebase is not continued, and submodules and nested repositories are not listed in this view, so a staged one blocks the commit with an explanation.

Check after a week of use (2027-01-07): if commits are still made elsewhere, remove the write actions and keep the diffs.

Supersedes "No Git writes" in [live-repositories](req-live-repositories.md) and [graph-deck](req-graph-deck.md). Changes README.md. No blocking questions.

The key was 4 until the merge with [center-views](req-center-views.md), which uses 4 for the open file. The user moved Source Control to 5 on 2026-12-31.
